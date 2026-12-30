extends Control
## Match and system settings, saved between launches, plus a live check of up to 8 controllers.

const PAD_SLOTS: int = 8

var _pads: Array[Label] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var title := Palette.make_headline("SETTINGS", 150)
	title.position = Vector2(66, 10)
	add_child(title)

	var rows := VBoxContainer.new()
	rows.position = Vector2(72, 230)
	rows.custom_minimum_size = Vector2(960, 0)
	rows.add_theme_constant_override("separation", 18)
	add_child(rows)

	var on_off := [[true, "ON"], [false, "OFF"]]
	var first := _add_row(rows, "ROUNDS PER MATCH", SessionManager.ROUND_CHOICES.map(func(n: int) -> Array: return [n, str(n)]),
		func() -> int: return SessionManager.rounds_per_match,
		func(v: int) -> void: SessionManager.rounds_per_match = v)
	_add_row(rows, "TIED FOR LAST", [[true, "SUDDEN DEATH"], [false, "SHARE THE BILL"]],
		func() -> bool: return SessionManager.sudden_death_tiebreaker,
		func(v: bool) -> void: SessionManager.sudden_death_tiebreaker = v)
	_add_row(rows, "CONTROLLER RUMBLE", on_off,
		func() -> bool: return InputRouter.rumble_enabled,
		func(v: bool) -> void: InputRouter.rumble_enabled = v)
	# Browsers refuse fullscreen from a pad press
	_add_row(rows, "FULLSCREEN (CLICK OR KEY)" if OS.has_feature("web") else "FULLSCREEN", on_off, SessionManager.is_fullscreen, SessionManager.set_fullscreen)
	_add_row(rows, "UNBUILT GAMES IN MATCHES", on_off,
		func() -> bool: return SessionManager.include_stubs,
		func(v: bool) -> void: SessionManager.include_stubs = v)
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
		grid.add_child(tile)
		_pads.append(tile)

	var pad_hint := Label.new()
	pad_hint.text = "PRESS ANY BUTTON TO TEST A PAD"
	pad_hint.position = Vector2(1130, 880)
	Palette.style_label(pad_hint, 32, Palette.DARK_TEAL)
	add_child(pad_hint)

	var back := PromptButton.new("B", "BACK", SceneRouter.go_to.bind("title"))
	back.position = Vector2(72, 950)
	add_child(back)


## choices: [[value, "TEXT"], ...]. A or right steps forward, left steps back.
func _add_row(parent: Control, title: String, choices: Array, read: Callable, write: Callable) -> Button:
	var btn := Button.new()
	btn.text = title
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(960, 92)
	Palette.style_button(btn, 44, false)
	var step := func(amount: int) -> void:
		var values: Array = choices.map(func(c: Array) -> Variant: return c[0])
		write.call(values[wrapi(values.find(read.call()) + amount, 0, values.size())])
		SessionManager.save_settings()
	btn.pressed.connect(step.bind(1))
	btn.mouse_entered.connect(btn.grab_focus)
	btn.gui_input.connect(func(event: InputEvent) -> void:
		for side: Array in [["ui_right", 1], ["ui_left", -1]]:
			if event.is_action_pressed(side[0]):
				step.call(side[1])
				btn.accept_event()
	)
	btn.draw.connect(func() -> void:
		var ink: Color = Palette.PAPER if btn.has_focus() else Palette.DARK_TEAL
		var value: String = ""
		for c: Array in choices:
			if c[0] == read.call():
				value = c[1]
		var mid: float = btn.size.y * 0.5
		btn.draw_string(Palette.get_display_font(), Vector2(550, mid + 16), value, HORIZONTAL_ALIGNMENT_CENTER, 320, 44, ink)
		btn.draw_colored_polygon(PackedVector2Array([Vector2(544, mid - 17), Vector2(518, mid), Vector2(544, mid + 17)]), ink)
		btn.draw_colored_polygon(PackedVector2Array([Vector2(876, mid - 17), Vector2(902, mid), Vector2(876, mid + 17)]), ink)
	)
	parent.add_child(btn)
	return btn


func _process(_delta: float) -> void:
	for btn: Button in find_children("*", "Button", true, false):
		btn.queue_redraw() # fullscreen can also change from outside this screen
	var ids := Input.get_connected_joypads()
	for i in PAD_SLOTS:
		var tile: Label = _pads[i]
		var found: bool = i < ids.size()
		var active: bool = found and InputRouter.is_device_active(ids[i])
		var seat: int = InputRouter.get_seat_for_device(ids[i]) if found else -1
		tile.text = "NO PAD"
		if found:
			tile.text = "%s\n%s" % ["P%d" % (seat + 1) if seat != -1 else "PAD %d" % (i + 1), Input.get_joy_name(ids[i])]
		Palette.style_label(tile, 32, Palette.NAVY if found else Palette.NAVY.lerp(Palette.PAPER, 0.6))
		var fill: Color = Palette.MUSTARD if active else Palette.PAPER
		tile.add_theme_stylebox_override("normal", Palette.make_flat_box(fill, Palette.NAVY if found else Palette.NAVY.lerp(Palette.PAPER, 0.6), 4, 8, 12, 8))
