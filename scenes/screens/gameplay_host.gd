extends Control
## Plate 04: Gameplay Host.
## Owns the red intro ribbon (peels away before play starts), centered top stopwatch,
## clear upper-right corner, and fixed-order bottom P1-P8 seat plates.

const SEAT_PLATE_SCENE: PackedScene = preload("res://scenes/components/seat_plate.tscn")
const INTRO_DURATION: float = 2.6
const POST_ROUND_HOLD: float = 0.85

var _minigame_mount: Node2D
var _minigame: MinigameBase
var _hud_layer: CanvasLayer
var _stopwatch_lbl: Label
var _intro_ribbon: PanelContainer
var _intro_title: Label
var _intro_rule: Label
var _plates_row: HBoxContainer
var _pad_banner: Label
var _plates_by_seat: Dictionary = {}

var _intro_timer: float = INTRO_DURATION
var _in_intro: bool = true
var _finishing: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	_minigame_mount = Node2D.new()
	add_child(_minigame_mount)

	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 10
	add_child(_hud_layer)

	_build_hud()
	_mount_current_minigame()


func _build_hud() -> void:
	# Centered top stopwatch (keep upper right clear per design guide)
	var watch_panel := PanelContainer.new()
	watch_panel.position = Vector2(835, 16)
	watch_panel.custom_minimum_size = Vector2(250, 74)
	watch_panel.add_theme_stylebox_override("panel", Palette.make_flat_box(Palette.MUSTARD, Palette.NAVY, 5, 14, 18, 6))
	_hud_layer.add_child(watch_panel)

	_stopwatch_lbl = Label.new()
	_stopwatch_lbl.text = "0:45"
	_stopwatch_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Palette.style_label(_stopwatch_lbl, 52, Palette.NAVY)
	watch_panel.add_child(_stopwatch_lbl)

	# Upper-left red intro ribbon (peels away before the first live hazard)
	_intro_ribbon = PanelContainer.new()
	_intro_ribbon.position = Vector2(36, 22)
	_intro_ribbon.custom_minimum_size = Vector2(720, 150)
	_intro_ribbon.add_theme_stylebox_override("panel", Palette.make_flat_box(Palette.RED, Palette.NAVY, 5, 4, 24, 14))
	_hud_layer.add_child(_intro_ribbon)

	var intro_box := VBoxContainer.new()
	intro_box.add_theme_constant_override("separation", 6)
	_intro_ribbon.add_child(intro_box)

	_intro_title = Label.new()
	Palette.style_label(_intro_title, 54, Palette.PAPER)
	intro_box.add_child(_intro_title)

	_intro_rule = Label.new()
	_intro_rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Palette.style_label(_intro_rule, 24, Palette.PAPER)
	intro_box.add_child(_intro_rule)

	# Bottom bar: one plate per active seat, always in seat order
	_plates_row = HBoxContainer.new()
	_plates_row.position = Vector2(36, 972)
	_plates_row.size = Vector2(1848, 92)
	_plates_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_plates_row.add_theme_constant_override("separation", 14)
	_hud_layer.add_child(_plates_row)


	_pad_banner = Label.new()
	_pad_banner.position = Vector2(1110, 26)
	_pad_banner.visible = false
	_pad_banner.add_theme_stylebox_override("normal", Palette.make_flat_box(Palette.RED, Palette.NAVY, 5, 4, 24, 8))
	Palette.style_label(_pad_banner, 34, Palette.PAPER)
	_hud_layer.add_child(_pad_banner)
	InputRouter.seat_connection_changed.connect(_on_seat_connection_changed)
	_on_seat_connection_changed(-1, true) # a pad may already be out when the round loads


func _on_seat_connection_changed(_seat_index: int, _connected: bool) -> void:
	var waiting: Array = InputRouter.get_waiting_seats()
	waiting.sort()
	_pad_banner.visible = not waiting.is_empty()
	if _pad_banner.visible:
		_pad_banner.text = "P%d LOST A PAD: PRESS A TO REJOIN" % (int(waiting[0]) + 1)


func _mount_current_minigame() -> void:
	var meta := SessionManager.current_minigame
	if meta == null:
		meta = SessionManager.prepare_next_match_round()
	var seats := SessionManager.get_active_round_seats()
	if seats.is_empty():
		SessionManager.ensure_minimum_demo_players(4)
		seats = SessionManager.get_active_round_seats()

	var scene_path := MinigameRegistry.resolve_scene_path(meta)
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("Could not load minigame scene: %s" % scene_path)
		return

	_minigame = packed.instantiate() as MinigameBase
	_minigame_mount.add_child(_minigame)
	_minigame.score_changed.connect(_on_score_changed)
	_minigame.round_finished.connect(_on_round_finished)
	var round_seed: int = randi()
	print("round_seed=%d game=#%d seats=%d" % [round_seed, meta.catalog_idx, seats.size()]) # replay key
	_minigame.setup_round(meta, seats, round_seed)

	var prefix := "TIEBREAKER · " if SessionManager.tiebreaker_active else ""
	_intro_title.text = prefix + meta.title.to_upper()
	var objective: String = meta.intro_objective if not meta.intro_objective.is_empty() else meta.rule
	_intro_rule.text = "%s\n%s" % [objective, meta.controls_hint]
	_update_stopwatch(float(meta.duration_sec))

	for seat in seats:
		var sidx: int = int(seat["seat_index"])
		var plate := SEAT_PLATE_SCENE.instantiate() as SeatPlate
		_plates_row.add_child(plate)
		plate.setup(sidx, str(seat["character_id"]), 0)
		_plates_by_seat[sidx] = plate


func _process(delta: float) -> void:
	if _finishing or _minigame == null:
		return

	if _in_intro:
		_intro_timer -= delta
		if _intro_timer <= 0.0:
			_peel_intro_and_start()
	else:
		_update_stopwatch(_minigame.time_remaining)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or _finishing:
		return
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START:
		var seat: int = InputRouter.get_seat_for_device(event.device)
		if seat != -1:
			_pause(seat)
	elif event is InputEventKey and event.keycode == KEY_ESCAPE:
		_pause(PauseMenu.KEYBOARD)
	elif event is InputEventKey and event.keycode == KEY_F9 and OS.is_debug_build() and _minigame:
		_minigame.finish_with_current_scores() # developer key: settle the round now


func _pause(owner_seat: int) -> void:
	if not SceneRouter.is_busy(): # pausing mid-transition would freeze it over the screen
		add_child(PauseMenu.new(owner_seat))


func _peel_intro_and_start() -> void:
	_in_intro = false
	var tween := create_tween()
	tween.tween_property(_intro_ribbon, "position:x", -820.0, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		_intro_ribbon.visible = false
		if _minigame:
			_minigame.start_round()
	)


func _on_score_changed(seat_index: int, new_score: int) -> void:
	if _plates_by_seat.has(seat_index):
		(_plates_by_seat[seat_index] as SeatPlate).set_score(new_score)


func _on_round_finished(result: RoundResult) -> void:
	if _finishing:
		return
	_finishing = true
	SessionManager.record_round_result(result)
	# Hold the last action for a beat before stamping into Standings
	await get_tree().create_timer(POST_ROUND_HOLD).timeout
	SceneRouter.go_to("standings", "stamp")


func _update_stopwatch(sec: float) -> void:
	var total: int = maxi(0, int(ceil(sec)))
	var mins: int = int(total / 60)
	var rem: int = total % 60
	_stopwatch_lbl.text = "%d:%02d" % [mins, rem]
