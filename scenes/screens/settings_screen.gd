extends Control
## Match and system settings, saved between launches, plus a live check of up to 8 controllers.

const PAD_SLOTS: int = 8

var _pads: Array[Label] = []
var _pad_state: Array[String] = []
var _pad_boxes: Dictionary = {} # "found:active" -> StyleBoxFlat
var _built_games: Array[MinigameMeta] = []
var _fullscreen_btn: Button
var _last_fullscreen: bool = false
var _stick_side: Dictionary = {} # pad -> -1, 0 or 1: where its stick is pushed
var _is_new_push: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_built_games = MinigameRegistry.filter_games(0, "", "", "", "", true)
	var muted := Palette.NAVY.lerp(Palette.PAPER, 0.6)
	_pad_boxes = {
		"0:0": Palette.make_flat_box(Palette.PAPER, muted, 4, 8, 12, 8),
		"1:0": Palette.make_flat_box(Palette.PAPER, Palette.NAVY, 4, 8, 12, 8),
		"1:1": Palette.make_flat_box(Palette.MUSTARD, Palette.NAVY, 4, 8, 12, 8),
	}

	var title := Palette.make_headline("SETTINGS", 150)
	title.position = Vector2(66, 10)
	add_child(title)

	var rows := VBoxContainer.new()
	rows.position = Vector2(72, 204)
	rows.custom_minimum_size = Vector2(960, 0)
	rows.add_theme_constant_override("separation", 5)
	add_child(rows)

	var on_off := [[true, "ON"], [false, "OFF"]]
	var first := _add_row(rows, "ROUNDS PER MATCH", SessionManager.ROUND_CHOICES.map(func(n: int) -> Array: return [n, str(n)]),
		func() -> int: return SessionManager.rounds_per_match,
		func(v: int) -> void: SessionManager.rounds_per_match = v)
	_add_row(rows, "TIED FOR LAST", [[true, "SUDDEN DEATH"], [false, "SHARE THE BILL"]],
		func() -> bool: return SessionManager.sudden_death_tiebreaker,
		func(v: bool) -> void: SessionManager.sudden_death_tiebreaker = v)
	_add_row(rows, "INSTRUCTIONS", [
		[SessionManager.Wait.EVERYONE, "WAIT FOR EVERYONE"], [SessionManager.Wait.ONE_PLAYER, "WAIT FOR ONE"], [SessionManager.Wait.NOBODY, "NEVER WAIT"]],
		func() -> int: return SessionManager.instructions_wait,
		func(v: int) -> void: SessionManager.instructions_wait = v as SessionManager.Wait)
	_add_row(rows, "NEXT GAME", [[true, "LOSER PICKS"], [false, "RANDOM"]],
		func() -> bool: return SessionManager.loser_picks,
		func(v: bool) -> void: SessionManager.loser_picks = v)
	var games := _add_button(rows, "GAMES IN THE MIX", SceneRouter.go_to.bind("game_pool"))
	games.draw.connect(func() -> void:
		var on: int = _built_games.filter(func(m: MinigameMeta) -> bool: return not SessionManager.excluded_games.has(m.catalog_idx)).size()
		_draw_value(games, "%d OF %d" % [on, _built_games.size()])
	)
	var rules: Array = [["", "NONE"]]
	for key: String in HouseRules.NAMES:
		rules.append([key, HouseRules.NAMES[key]])
	rules.append([HouseRules.SURPRISE, "SURPRISE US"])
	_add_row(rows, "HOUSE RULE", rules,
		func() -> String: return SessionManager.house_rule_setting,
		func(v: String) -> void: SessionManager.house_rule_setting = v)
	_add_row(rows, "BOTS", [["easy", "EASY"], ["normal", "NORMAL"], ["hard", "HARD"]],
		func() -> String: return SessionManager.bot_level,
		func(v: String) -> void: SessionManager.bot_level = v)
	_add_row(rows, "CONTROLLER RUMBLE", on_off,
		func() -> bool: return InputRouter.rumble_enabled,
		func(v: bool) -> void: InputRouter.rumble_enabled = v)
	# Browsers refuse fullscreen from a pad press
	_fullscreen_btn = _add_row(rows, "FULLSCREEN (CLICK OR KEY)" if OS.has_feature("web") else "FULLSCREEN", on_off, SessionManager.is_fullscreen, SessionManager.set_fullscreen)
	_last_fullscreen = SessionManager.is_fullscreen()
	_add_row(rows, "UNBUILT GAMES IN MATCHES", on_off,
		func() -> bool: return SessionManager.include_stubs,
		func(v: bool) -> void: SessionManager.include_stubs = v)
	_add_row(rows, "REDUCED MOTION", on_off,
		func() -> bool: return SessionManager.reduced_motion,
		func(v: bool) -> void: SessionManager.reduced_motion = v)
	_add_row(rows, "PATTERN MARKERS", on_off,
		func() -> bool: return SessionManager.pattern_markers,
		func(v: bool) -> void: SessionManager.pattern_markers = v)
	first.grab_focus()

	var pad_title := Label.new()
	pad_title.text = "CONTROLLERS"
	pad_title.position = Vector2(1130, 126)
	Palette.style_label(pad_title, 56, Palette.NAVY)
	add_child(pad_title)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.position = Vector2(1130, 230)
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	add_child(grid)
	for i in PAD_SLOTS:
		var tile := Label.new()
		tile.custom_minimum_size = Vector2(340, 140)
		tile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tile.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		Palette.style_label(tile, 32, muted)
		grid.add_child(tile)
		_pads.append(tile)
		_pad_state.append("")

	var pad_hint := Label.new()
	pad_hint.text = "PRESS ANY BUTTON TO TEST A PAD"
	pad_hint.position = Vector2(1130, 880)
	Palette.style_label(pad_hint, 32, Palette.DARK_TEAL)
	add_child(pad_hint)

	var back := PromptButton.new("B", "BACK", SceneRouter.go_back)
	back.position = Vector2(72, 962)
	add_child(back)


## One push of a stick arrives as many events, and only the first may change a setting.
func _input(event: InputEvent) -> void:
	if not event is InputEventJoypadMotion or event.axis != JOY_AXIS_LEFT_X:
		return
	var was: int = _stick_side.get(event.device, 0)
	var side: int = int(signf(event.axis_value)) if absf(event.axis_value) >= (0.5 if was == 0 else 0.35) else 0
	_stick_side[event.device] = side
	_is_new_push = side != 0 and side != was


## choices: [[value, "TEXT"], ...]. A or right steps forward, left steps back.
func _add_row(parent: Control, title: String, choices: Array, read: Callable, write: Callable) -> Button:
	var btn := _add_button(parent, title)
	var step := func(amount: int) -> void:
		var values: Array = choices.map(func(c: Array) -> Variant: return c[0])
		write.call(values[wrapi(values.find(read.call()) + amount, 0, values.size())])
		SessionManager.save_settings()
		btn.queue_redraw()
	btn.pressed.connect(step.bind(1))
	btn.gui_input.connect(func(event: InputEvent) -> void:
		for side: Array in [["ui_right", 1], ["ui_left", -1]]:
			if event.is_action_pressed(side[0]) and (_is_new_push or not event is InputEventJoypadMotion):
				step.call(side[1])
				btn.accept_event()
	)
	btn.draw.connect(func() -> void:
		for c: Array in choices:
			if c[0] == read.call():
				_draw_value(btn, c[1])
		var ink: Color = Palette.PAPER if btn.has_focus() else Palette.DARK_TEAL
		var mid: float = btn.size.y * 0.5
		btn.draw_colored_polygon(PackedVector2Array([Vector2(530, mid - 14), Vector2(507, mid), Vector2(530, mid + 14)]), ink)
		btn.draw_colored_polygon(PackedVector2Array([Vector2(916, mid - 14), Vector2(939, mid), Vector2(916, mid + 14)]), ink)
	)
	return btn


func _add_button(parent: Control, title: String, action: Callable = Callable()) -> Button:
	var btn := Button.new()
	btn.text = title
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(960, 56)
	Palette.style_button(btn, 34, false)
	btn.mouse_entered.connect(btn.grab_focus)
	if action.is_valid():
		btn.pressed.connect(action)
	parent.add_child(btn)
	return btn


func _draw_value(btn: Button, value: String) -> void:
	btn.draw_string(Palette.get_display_font(), Vector2(535, btn.size.y * 0.5 + 12), value, HORIZONTAL_ALIGNMENT_CENTER, 376, 34, Palette.PAPER if btn.has_focus() else Palette.DARK_TEAL)


func _process(_delta: float) -> void:
	var fs: bool = SessionManager.is_fullscreen()
	if fs != _last_fullscreen:
		_last_fullscreen = fs
		if _fullscreen_btn:
			_fullscreen_btn.queue_redraw()
	var ids := Input.get_connected_joypads()
	var muted := Palette.NAVY.lerp(Palette.PAPER, 0.6)
	for i in PAD_SLOTS:
		var tile: Label = _pads[i]
		var found: bool = i < ids.size()
		var active: bool = found and InputRouter.is_device_active(ids[i])
		var seat: int = InputRouter.get_seat_for_device(ids[i]) if found else -1
		var label_text: String = "NO PAD"
		if found:
			label_text = "%s\n%s" % ["P%d" % (seat + 1) if seat != -1 else "PAD %d" % (i + 1), Input.get_joy_name(ids[i])]
		var sig: String = "%d:%d:%s" % [int(found), int(active), label_text]
		if _pad_state[i] == sig:
			continue
		_pad_state[i] = sig
		tile.text = label_text
		tile.add_theme_color_override("font_color", Palette.NAVY if found else muted)
		var box_key: String = "%d:%d" % [int(found), int(active)]
		tile.add_theme_stylebox_override("normal", _pad_boxes[box_key])
