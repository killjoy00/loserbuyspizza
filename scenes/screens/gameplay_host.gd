extends Control
## Plate 04: Gameplay Host.
## Owns the red intro ribbon (waits for players per the INSTRUCTIONS setting, then peels away), centered top
## stopwatch, clear upper-right corner, and fixed-order bottom P1-P8 seat plates.

const SEAT_PLATE_SCENE: PackedScene = preload("res://scenes/components/seat_plate.tscn")
const INTRO_DURATION: float = 5.0 # long enough to read the goal and controls aloud, when nobody has to confirm
const READY_GRACE: float = 0.4 # an A meant for the last screen must not confirm this one
const PRACTICE_HOLD: float = 2.2 # time to read the placing before practice starts over
const FIND_YOURSELF_BEAT: float = 0.7 # the ribbon hides part of the arena, so wait once it is gone
const POST_ROUND_HOLD: float = 0.85

var _minigame_mount: Node2D
var _minigame: MinigameBase
var _hud_layer: CanvasLayer
var _stopwatch_lbl: Label
var _intro_ribbon: VBoxContainer
var _ready_prompt: PromptButton
var _plates_row: HBoxContainer
var _plates_by_seat: Dictionary = {}

var _intro_time: float = 0.0
var _in_intro: bool = true
var _finishing: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	_minigame_mount = Node2D.new()
	add_child(_minigame_mount)

	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 10
	add_child(_hud_layer)

	SessionManager.seat_left.connect(_on_seat_left)
	_build_hud()
	_mount_current_minigame()


func _exit_tree() -> void:
	if SessionManager.seat_left.is_connected(_on_seat_left):
		SessionManager.seat_left.disconnect(_on_seat_left)


func cancel_for_menu() -> void:
	_finishing = true
	if _minigame:
		_minigame.is_running = false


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
	_intro_ribbon = VBoxContainer.new()
	_intro_ribbon.position = Vector2(36, 22)
	_intro_ribbon.add_theme_constant_override("separation", 12)
	_hud_layer.add_child(_intro_ribbon)

	# Bottom bar: one plate per active seat, always in seat order
	_plates_row = HBoxContainer.new()
	_plates_row.position = Vector2(36, 972)
	_plates_row.size = Vector2(1848, 92)
	_plates_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_plates_row.add_theme_constant_override("separation", 14)
	_hud_layer.add_child(_plates_row)

	_hud_layer.add_child(PadBanner.new(Vector2(1110, 26)))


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
	_minigame.house_rule = SessionManager.current_rule
	_minigame.bot_level = SessionManager.bot_level
	_minigame.setup_round(meta, seats, round_seed)
	_fill_intro(meta)
	_update_stopwatch(float(meta.duration_sec))

	for seat in seats:
		var sidx: int = int(seat["seat_index"])
		var plate := SEAT_PLATE_SCENE.instantiate() as SeatPlate
		_plates_row.add_child(plate)
		plate.setup(sidx, str(seat["character_id"]), 0)
		_plates_by_seat[sidx] = plate


func _fill_intro(meta: MinigameMeta) -> void:
	var prefix: String = ""
	if SessionManager.is_practice:
		prefix = "PRACTICE · "
	elif SessionManager.tiebreaker_active:
		prefix = "TIEBREAKER · "
	var how_to := PanelContainer.new()
	how_to.add_theme_stylebox_override("panel", Palette.make_flat_box(Palette.RED, Palette.NAVY, 5, 4, 24, 16))
	how_to.add_child(HowToPlay.new(meta, prefix))
	_intro_ribbon.add_child(how_to)
	if not SessionManager.current_rule.is_empty():
		_intro_ribbon.add_child(HouseRules.make_tag(SessionManager.current_rule))

	if not _waits_for_players():
		return
	var ready_box := PanelContainer.new()
	ready_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ready_box.add_theme_stylebox_override("panel", Palette.make_flat_box(Palette.PAPER, Palette.NAVY, 5, 4, 20, 6))
	_ready_prompt = PromptButton.new("A", "", _peel_intro_and_start, 52) # a mouse click starts for everyone
	ready_box.add_child(_ready_prompt)
	_intro_ribbon.add_child(ready_box)


func _waits_for_players() -> bool:
	return SessionManager.instructions_wait != SessionManager.Wait.NOBODY and not _player_seats().is_empty()


## Seats somebody has to press A for. Bots are always ready.
func _player_seats() -> Array:
	return _minigame.active_seats.filter(func(s: Dictionary) -> bool: return not bool(s["is_bot"])).map(func(s: Dictionary) -> int: return int(s["seat_index"]))


func _physics_process(delta: float) -> void:
	if not _in_intro or _finishing or _minigame == null:
		return
	_intro_time += delta
	if not _waits_for_players():
		if _ready_prompt and is_instance_valid(_ready_prompt.get_parent()):
			(_ready_prompt.get_parent() as CanvasItem).visible = false
		if _intro_time >= INTRO_DURATION:
			_peel_intro_and_start()
		return

	# A seat whose pad is missing holds nobody up, unless every pad is gone.
	var here: Array = _player_seats().filter(InputRouter.is_seat_connected)
	for seat_index: int in here:
		if _intro_time >= READY_GRACE and InputRouter.is_action_just_pressed(seat_index):
			(_plates_by_seat[seat_index] as SeatPlate).is_ready = true
	var confirmed: int = here.filter(func(s: int) -> bool: return (_plates_by_seat[s] as SeatPlate).is_ready).size()
	var needed: int = 1 if SessionManager.instructions_wait == SessionManager.Wait.ONE_PLAYER else maxi(here.size(), 1)
	if _ready_prompt:
		_ready_prompt.text = "START" if needed == 1 else "READY  %d/%d" % [confirmed, needed]
	if confirmed >= needed:
		_peel_intro_and_start()


func _process(_delta: float) -> void:
	if not _in_intro and not _finishing and _minigame:
		_update_stopwatch(_minigame.time_remaining)


func _unhandled_input(event: InputEvent) -> void:
	if _finishing or PauseMenu.open_for(event, self, SessionManager.current_minigame):
		return
	if event is InputEventKey and event.is_pressed() and event.keycode == KEY_F9 and OS.is_debug_build() and _minigame:
		_minigame.finish_with_current_scores() # developer key: settle the round now


func _peel_intro_and_start() -> void:
	if not _in_intro:
		return
	_in_intro = false
	for plate: SeatPlate in _plates_by_seat.values():
		plate.is_ready = false
	var tween := create_tween()
	tween.tween_property(_intro_ribbon, "position:x", -900.0, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_callback(_intro_ribbon.hide)
	tween.tween_interval(FIND_YOURSELF_BEAT)
	tween.tween_callback(func() -> void:
		if _minigame and not _finishing:
			_minigame.start_round()
	)


func _on_score_changed(seat_index: int, new_score: int) -> void:
	if _plates_by_seat.has(seat_index):
		(_plates_by_seat[seat_index] as SeatPlate).set_score(new_score)


func _on_round_finished(result: RoundResult) -> void:
	if _finishing:
		return
	_finishing = true
	if SessionManager.is_practice:
		_show_practice_result(result)
		await get_tree().create_timer(PRACTICE_HOLD, false).timeout
		if is_inside_tree():
			SceneRouter.go_to("gameplay", "stamp")
		return
	SessionManager.record_round_result(result, _minigame.stats)
	# Hold the last action for a beat before stamping into Standings
	await get_tree().create_timer(POST_ROUND_HOLD, false).timeout
	if is_inside_tree():
		SceneRouter.go_to("standings", "stamp")


## Practice keeps no score, so this is the only word on how it went.
func _show_practice_result(result: RoundResult) -> void:
	var humans := _player_seats()
	if humans.is_empty():
		return
	var you: int = humans[0]
	var place: int = 1 + result.match_points.values().filter(func(pts: int) -> bool: return pts > int(result.match_points[you])).size()
	var stamp := Label.new()
	stamp.text = "YOU CAME %s OF %d" % [RoundResult.ordinal(place), result.match_points.size()]
	Palette.style_label(stamp, 110, Palette.RED)
	stamp.add_theme_stylebox_override("normal", Palette.make_flat_box(Palette.PAPER, Palette.RED, 8, 14, 40, 10))
	stamp.rotation_degrees = -4.0
	_hud_layer.add_child(stamp)
	stamp.reset_size()
	stamp.position = Vector2(960, 500) - stamp.size * 0.5


func _on_seat_left(seat_index: int) -> void:
	if not SessionManager.can_match_continue():
		_finishing = true
		SceneRouter.go_to("title", "peel")
		return
	if _plates_by_seat.has(seat_index):
		(_plates_by_seat[seat_index] as SeatPlate).queue_free()
		_plates_by_seat.erase(seat_index)
	if not _finishing and _minigame:
		_minigame.remove_seat(seat_index)


func _update_stopwatch(sec: float) -> void:
	if SessionManager.current_rule == "broken_clock":
		_stopwatch_lbl.text = "?:??"
		return
	var total: int = maxi(0, int(ceil(sec)))
	var mins: int = int(total / 60)
	var rem: int = total % 60
	_stopwatch_lbl.text = "%d:%02d" % [mins, rem]
