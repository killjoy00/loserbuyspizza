extends Control
## Plate 02: Join screen.
## Top-down 8-slice pizza; every controller claims a slice with A.
## Counts down in the center once >= 2 joined seats are all ready.

const PIZZA_WHEEL_SCENE: PackedScene = preload("res://scenes/components/pizza_wheel.tscn")

var _pizza: PizzaWheel
var _ready_stamp: Label
var _countdown_timer: float = 0.0
var _counting_down: bool = false
var _claimed_tick: Dictionary = {} # seat -> physics tick it joined on


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	InputRouter.device_join_requested.connect(_on_device_join_requested)
	SessionManager.seats_changed.connect(_refresh_ui)

	var heading := Palette.make_headline("JOIN\nIN!", 270)
	heading.position = Vector2(70, 0)
	add_child(heading)

	_ready_stamp = Label.new()
	_ready_stamp.position = Vector2(76, 570)
	_ready_stamp.rotation_degrees = -3.0
	Palette.style_label(_ready_stamp, 76, Palette.RED)
	_ready_stamp.add_theme_stylebox_override("normal", Palette.make_flat_box(Palette.PAPER, Palette.RED, 7, 12, 30, 6))
	add_child(_ready_stamp)

	# These name the pad buttons handled in _physics_process, and work as buttons for a mouse.
	var prompts := GridContainer.new()
	prompts.columns = 2
	prompts.position = Vector2(76, 760)
	prompts.add_theme_constant_override("h_separation", 44)
	prompts.add_theme_constant_override("v_separation", 14)
	add_child(prompts)
	prompts.add_child(PromptButton.new("X", "ADD BOT", SessionManager.add_bot_seat))
	prompts.add_child(PromptButton.new("Y", "REMOVE BOT", SessionManager.remove_last_bot))
	prompts.add_child(PromptButton.new("B", "BACK", SceneRouter.go_to.bind("title")))
	prompts.add_child(PromptButton.new("START", "CHARACTERS", _open_character_select))

	var keys := Label.new()
	keys.text = "ON A KEYBOARD, PRESS SPACE OR ENTER TO JOIN"
	keys.position = Vector2(76, 930)
	Palette.style_label(keys, 32, Palette.DARK_TEAL)
	add_child(keys)

	_pizza = PIZZA_WHEEL_SCENE.instantiate() as PizzaWheel
	_pizza.position = Vector2(850, 20)
	_pizza.size = Vector2(1040, 1040)
	add_child(_pizza)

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
