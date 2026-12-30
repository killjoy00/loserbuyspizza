extends Control
## Plate 02: Join screen.
## Top-down 8-slice pizza; every controller claims a slice with A.
## Counts down in the center once >= 2 joined seats are all ready.

const PIZZA_WHEEL_SCENE: PackedScene = preload("res://scenes/components/pizza_wheel.tscn")

var _pizza: PizzaWheel
var _ready_stamp: Label
var _hint_label: Label
var _countdown_timer: float = 0.0
var _counting_down: bool = false
var _claimed_tick: Dictionary = {} # seat -> physics tick it joined on


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	InputRouter.device_join_requested.connect(_on_device_join_requested)
	SessionManager.seats_changed.connect(_refresh_ui)

	var left := VBoxContainer.new()
	left.position = Vector2(88, 96)
	left.custom_minimum_size = Vector2(560, 880)
	left.add_theme_constant_override("separation", 24)
	add_child(left)

	var heading := Label.new()
	heading.text = "JOIN\nIN!"
	Palette.style_label(heading, 132, Palette.NAVY)
	left.add_child(heading)

	_ready_stamp = Label.new()
	_ready_stamp.text = "0/0 READY"
	Palette.style_label(_ready_stamp, 44, Palette.RED)
	_ready_stamp.add_theme_stylebox_override("normal", Palette.make_flat_box(Palette.PAPER, Palette.RED, 4, 6, 18, 8))
	left.add_child(_ready_stamp)

	_hint_label = Label.new()
	_hint_label.text = "A: Join, then READY   B: Leave / Back\nX / Y: Add / remove bot   START: Pick characters\nKeyboard 1: Space   Keyboard 2: Enter"
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Palette.style_label(_hint_label, 28, Palette.DARK_TEAL)
	left.add_child(_hint_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	left.add_child(btn_row)

	var btn_add_bot := Button.new()
	btn_add_bot.text = "+ ADD BOT"
	Palette.style_button(btn_add_bot, 28, false)
	btn_add_bot.pressed.connect(func() -> void:
		SessionManager.add_bot_seat()
	)
	btn_row.add_child(btn_add_bot)

	var btn_rm_bot := Button.new()
	btn_rm_bot.text = "- BOT"
	Palette.style_button(btn_rm_bot, 28, false)
	btn_rm_bot.pressed.connect(func() -> void:
		SessionManager.remove_last_bot()
	)
	btn_row.add_child(btn_rm_bot)

	var btn_cast := Button.new()
	btn_cast.text = "CHARACTER SELECT"
	Palette.style_button(btn_cast, 34, true)
	btn_cast.pressed.connect(_open_character_select)
	left.add_child(btn_cast)

	var btn_back := Button.new()
	btn_back.text = "BACK TO TITLE"
	Palette.style_button(btn_back, 30, false)
	btn_back.pressed.connect(func() -> void:
		SceneRouter.go_to("title", "peel")
	)
	left.add_child(btn_back)

	_pizza = PIZZA_WHEEL_SCENE.instantiate() as PizzaWheel
	_pizza.position = Vector2(820, 120)
	_pizza.size = Vector2(840, 840)
	add_child(_pizza)

	# A/Space belongs to seats here; a focused button would also fire on every press.
	for b: Button in left.find_children("*", "Button", true, false):
		b.focus_mode = Control.FOCUS_NONE

	_refresh_ui()


func _exit_tree() -> void:
	if InputRouter.device_join_requested.is_connected(_on_device_join_requested):
		InputRouter.device_join_requested.disconnect(_on_device_join_requested)
	if SessionManager.seats_changed.is_connected(_refresh_ui):
		SessionManager.seats_changed.disconnect(_refresh_ui)


func _physics_process(delta: float) -> void:
	# Allow already-claimed human seats to toggle READY (A) or leave (B)
	for seat in SessionManager.get_claimed_seats():
		if bool(seat["is_bot"]):
			continue
		var idx: int = int(seat["seat_index"])
		if _claimed_tick.get(idx, -1) == Engine.get_physics_frames():
			continue # the A press that claimed the slice must not also ready it
		if InputRouter.is_just_pressed(idx, "start"):
			_open_character_select()
			return
		if InputRouter.is_just_pressed(idx, "x"):
			SessionManager.add_bot_seat()
		elif InputRouter.is_just_pressed(idx, "y"):
			SessionManager.remove_last_bot()
		if InputRouter.is_action_just_pressed(idx):
			SessionManager.set_seat_ready(idx, not bool(seat["ready"]))
		elif InputRouter.is_secondary_just_pressed(idx):
			if bool(seat["ready"]):
				SessionManager.set_seat_ready(idx, false)
			else:
				SessionManager.release_seat(idx)

	if SessionManager.are_all_claimed_ready():
		if not _counting_down:
			_counting_down = true
			_countdown_timer = 3.0
		_countdown_timer -= delta
		var num: int = maxi(1, int(ceil(_countdown_timer)))
		_pizza.refresh(SessionManager.seats, num)
		if _countdown_timer <= 0.0:
			_counting_down = false
			SessionManager.prepare_next_match_round()
			SceneRouter.go_to("gameplay", "stamp")
	else:
		if _counting_down:
			_counting_down = false
			_pizza.refresh(SessionManager.seats, 0)


## B from a pad without a seat (or Escape) backs out. A seated pad's B leaves its slice instead.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if event is InputEventJoypadButton and InputRouter.get_seat_for_device(event.device) != -1:
		return
	SceneRouter.go_to("title", "peel")


func _open_character_select() -> void:
	for s in SessionManager.get_claimed_seats():
		if not bool(s["is_bot"]):
			SessionManager.set_seat_ready(int(s["seat_index"]), false)
	SceneRouter.go_to("player_select", "peel")


func _on_device_join_requested(device_id: int) -> void:
	var seat_idx: int = SessionManager.claim_seat_for_device(device_id)
	if seat_idx != -1:
		_claimed_tick[seat_idx] = Engine.get_physics_frames()
		_counting_down = false
		_refresh_ui()


func _refresh_ui() -> void:
	var claimed := SessionManager.get_claimed_seats()
	var ready_count: int = 0
	for s in claimed:
		if bool(s["ready"]):
			ready_count += 1
	_ready_stamp.text = "%d/%d READY" % [ready_count, claimed.size()]
	_pizza.refresh(SessionManager.seats, maxi(1, int(ceil(_countdown_timer))) if _counting_down else 0)
