extends Control
## Local match settings and Steam Deck / 8-controller live input monitor.

var _rounds_btn: Button
var _stubs_btn: Button
var _tie_btn: Button
var _pad_status_lbl: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var root := VBoxContainer.new()
	root.position = Vector2(96, 72)
	root.custom_minimum_size = Vector2(980, 920)
	root.add_theme_constant_override("separation", 24)
	add_child(root)

	var title := Label.new()
	title.text = "SETTINGS"
	Palette.style_label(title, 88, Palette.NAVY)
	root.add_child(title)

	_rounds_btn = Button.new()
	Palette.style_button(_rounds_btn, 36, false)
	_rounds_btn.pressed.connect(func() -> void:
		var choices := [3, 5, 7, 10]
		var idx := choices.find(SessionManager.rounds_per_match)
		SessionManager.rounds_per_match = choices[(idx + 1) % choices.size()]
		_refresh_labels()
	)
	root.add_child(_rounds_btn)

	_stubs_btn = Button.new()
	Palette.style_button(_stubs_btn, 36, false)
	_stubs_btn.pressed.connect(func() -> void:
		SessionManager.include_stubs = not SessionManager.include_stubs
		_refresh_labels()
	)
	root.add_child(_stubs_btn)

	_tie_btn = Button.new()
	Palette.style_button(_tie_btn, 36, false)
	_tie_btn.pressed.connect(func() -> void:
		SessionManager.sudden_death_tiebreaker = not SessionManager.sudden_death_tiebreaker
		_refresh_labels()
	)
	root.add_child(_tie_btn)

	var pad_header := Label.new()
	pad_header.text = "CONNECTED INPUT DEVICES (8-PAD CHECK)"
	Palette.style_label(pad_header, 36, Palette.RED)
	root.add_child(pad_header)

	_pad_status_lbl = Label.new()
	_pad_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Palette.style_label(_pad_status_lbl, 28, Palette.DARK_TEAL)
	root.add_child(_pad_status_lbl)

	var btn_back := Button.new()
	btn_back.text = "BACK TO TITLE"
	Palette.style_button(btn_back, 36, true)
	btn_back.pressed.connect(func() -> void:
		SceneRouter.go_to("title", "peel")
	)
	root.add_child(btn_back)
	btn_back.grab_focus()

	_refresh_labels()


func _process(_delta: float) -> void:
	var devices := InputRouter.get_all_active_device_ids()
	var lines: PackedStringArray = []
	for dev_id in devices:
		var seat_idx: int = InputRouter.get_seat_for_device(dev_id)
		var seat_txt: String = "P%d" % (seat_idx + 1) if seat_idx >= 0 else "Unassigned"
		lines.append("• %s  [%s]" % [InputRouter.get_device_label(dev_id), seat_txt])
	_pad_status_lbl.text = "\n".join(lines)


func _refresh_labels() -> void:
	_rounds_btn.text = "ROUNDS PER MATCH:  %d" % SessionManager.rounds_per_match
	_stubs_btn.text = "INCLUDE PLANNED STUBS IN PLAY:  %s" % ("ON" if SessionManager.include_stubs else "OFF")
	_tie_btn.text = "FINALE LAST-PLACE TIEBREAKER:  %s" % ("SUDDEN DEATH" if SessionManager.sudden_death_tiebreaker else "SHARE THE BILL")
