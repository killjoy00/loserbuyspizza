extends Control
## Plate 03: Player Select screen.
## Entire 12-character cast in two rows of six. Locked characters show READY! and cannot be duplicated.

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")

var _cards: Dictionary = {} # character_id -> {panel, tags_row, ready_lbl}
var _header_ready_lbl: Label
var _cursor_by_seat: Dictionary = {} # seat_index -> int (0..11)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	SessionManager.seats_changed.connect(_refresh_cards)

	if SessionManager.get_claimed_seats().is_empty():
		SessionManager.claim_seat_for_device(InputRouter.DEVICE_KB_1)

	var all_chars := Palette.get_all_characters()
	for seat in SessionManager.get_claimed_seats():
		var idx: int = int(seat["seat_index"])
		var char_id: String = str(seat["character_id"])
		var pos: int = 0
		for i in range(all_chars.size()):
			if all_chars[i].id == char_id:
				pos = i
				break
		_cursor_by_seat[idx] = pos

	# Top navy header bar matching Plate 03
	var header := PanelContainer.new()
	header.position = Vector2(56, 36)
	header.size = Vector2(1808, 96)
	header.add_theme_stylebox_override("panel", Palette.make_flat_box(Palette.NAVY, Palette.NAVY, 0, 4, 28, 12))
	add_child(header)

	var hrow := HBoxContainer.new()
	header.add_child(hrow)

	var title := Label.new()
	title.text = "PLAYER SELECT"
	Palette.style_label(title, 66, Palette.PAPER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(title)

	_header_ready_lbl = Label.new()
	Palette.style_label(_header_ready_lbl, 52, Palette.MUSTARD)
	hrow.add_child(_header_ready_lbl)

	# Two rows of six character cards
	var grid := GridContainer.new()
	grid.columns = 6
	grid.position = Vector2(56, 158)
	grid.size = Vector2(1808, 760)
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 22)
	add_child(grid)

	for i in range(all_chars.size()):
		var c := all_chars[i]
		var card := _build_character_card(c, i)
		grid.add_child(card)

	# Footer bar
	var footer := HBoxContainer.new()
	footer.position = Vector2(56, 956)
	footer.size = Vector2(1808, 84)
	footer.add_theme_constant_override("separation", 18)
	add_child(footer)

	var hint := Label.new()
	hint.text = "STICK / WASD: Move cursor   A / SPACE: Lock pick   B / Q: Unlock"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Palette.style_label(hint, 30, Palette.NAVY)
	footer.add_child(hint)

	var btn_join := Button.new()
	btn_join.text = "BACK TO PIZZA"
	Palette.style_button(btn_join, 32, false)
	btn_join.pressed.connect(func() -> void:
		SceneRouter.go_to("join", "peel")
	)
	footer.add_child(btn_join)

	var btn_go := Button.new()
	btn_go.text = "START MATCH"
	Palette.style_button(btn_go, 34, true)
	btn_go.pressed.connect(func() -> void:
		if SceneRouter.is_busy():
			return
		SessionManager.ensure_minimum_demo_players(4)
		for s in SessionManager.get_claimed_seats():
			SessionManager.set_seat_ready(int(s["seat_index"]), true)
			if not bool(s["ready"]): # pick already locked by someone else
				s["character_id"] = SessionManager.get_first_unused_character_id()
				SessionManager.set_seat_ready(int(s["seat_index"]), true)
		SessionManager.prepare_next_match_round()
		SceneRouter.go_to("gameplay", "stamp")
	)
	footer.add_child(btn_go)
	for b: Button in find_children("*", "Button", true, false):
		b.focus_mode = Control.FOCUS_NONE

	_refresh_cards()


func _exit_tree() -> void:
	if SessionManager.seats_changed.is_connected(_refresh_cards):
		SessionManager.seats_changed.disconnect(_refresh_cards)


func _build_character_card(c: CharacterData, index: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(282, 360)
	panel.add_theme_stylebox_override("panel", Palette.make_flat_box(Palette.PAPER, Palette.NAVY, 4, 12, 12, 10))

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)

	var tags_row := HBoxContainer.new()
	tags_row.custom_minimum_size = Vector2(0, 38)
	tags_row.add_theme_constant_override("separation", 6)
	box.add_child(tags_row)

	var rig_holder := Control.new()
	rig_holder.custom_minimum_size = Vector2(240, 195)
	rig_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(rig_holder)

	var rig := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
	rig_holder.add_child(rig)
	rig.position = Vector2(126, 108)
	rig.configure(c.id, -1, false, 1.15)

	var ready_lbl := Label.new()
	ready_lbl.text = "READY!"
	ready_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Palette.style_label(ready_lbl, 28, Palette.RED)
	ready_lbl.add_theme_stylebox_override("normal", Palette.make_flat_box(Palette.PAPER, Palette.RED, 3, 4, 10, 2))
	ready_lbl.visible = false
	box.add_child(ready_lbl)

	var name_btn := Button.new()
	name_btn.text = c.display_name.to_upper()
	Palette.style_button(name_btn, 34, false)
	name_btn.pressed.connect(func() -> void:
		# Mouse dev helper: assign to first unready claimed human seat
		for s in SessionManager.get_claimed_seats():
			if not bool(s["is_bot"]) and not bool(s["ready"]):
				var sidx: int = int(s["seat_index"])
				if SessionManager.set_seat_character(sidx, c.id):
					_cursor_by_seat[sidx] = index
					SessionManager.set_seat_ready(sidx, true)
					return
	)
	box.add_child(name_btn)

	_cards[c.id] = {"panel": panel, "tags_row": tags_row, "ready_lbl": ready_lbl}
	return panel


func _physics_process(_delta: float) -> void:
	var all_chars := Palette.get_all_characters()
	if all_chars.is_empty():
		return

	for seat in SessionManager.get_claimed_seats():
		if bool(seat["is_bot"]):
			continue
		var sidx: int = int(seat["seat_index"])
		var cur: int = int(_cursor_by_seat.get(sidx, 0))
		if not bool(seat["ready"]):
			var moved := false
			if InputRouter.is_dir_just_pressed(sidx, "right"):
				cur = (cur + 1) % all_chars.size()
				moved = true
			elif InputRouter.is_dir_just_pressed(sidx, "left"):
				cur = (cur - 1 + all_chars.size()) % all_chars.size()
				moved = true
			elif InputRouter.is_dir_just_pressed(sidx, "down"):
				cur = (cur + 6) % all_chars.size()
				moved = true
			elif InputRouter.is_dir_just_pressed(sidx, "up"):
				cur = (cur - 6 + all_chars.size()) % all_chars.size()
				moved = true
			if moved:
				_cursor_by_seat[sidx] = cur
				SessionManager.set_seat_character(sidx, all_chars[cur].id)
			if InputRouter.is_action_just_pressed(sidx):
				if SessionManager.set_seat_character(sidx, all_chars[cur].id):
					SessionManager.set_seat_ready(sidx, true)
		elif InputRouter.is_secondary_just_pressed(sidx):
			SessionManager.set_seat_ready(sidx, false)

	if SessionManager.are_all_claimed_ready():
		SceneRouter.go_to("join", "peel") # back to the pizza, which runs the countdown


func _refresh_cards() -> void:
	var claimed := SessionManager.get_claimed_seats()
	var ready_cnt: int = 0
	for s in claimed:
		if bool(s["ready"]):
			ready_cnt += 1
	_header_ready_lbl.text = "%d/%d READY" % [ready_cnt, claimed.size()]

	for char_id in _cards.keys():
		var entry: Dictionary = _cards[char_id]
		var tags_row: HBoxContainer = entry["tags_row"]
		for child in tags_row.get_children():
			child.queue_free()
		var locked: bool = false
		var has_live_cursor: bool = false

		for s in claimed:
			if str(s["character_id"]) == char_id:
				var cdata := Palette.get_character(char_id)
				var tag := Label.new()
				tag.text = "P%d" % (int(s["seat_index"]) + 1)
				Palette.style_label(tag, 26, cdata.get_contrast_color())
				tag.add_theme_stylebox_override("normal", Palette.make_flat_box(cdata.color, Palette.NAVY, 2, 4, 8, 2))
				tags_row.add_child(tag)
				if bool(s["ready"]):
					locked = true
				else:
					has_live_cursor = true

		var ready_lbl: Label = entry["ready_lbl"]
		ready_lbl.visible = locked
		var panel: PanelContainer = entry["panel"]
		var border_col := Palette.RED if has_live_cursor else Palette.NAVY
		var border_w := 6 if has_live_cursor else 4
		panel.add_theme_stylebox_override("panel", Palette.make_flat_box(Palette.PAPER, border_col, border_w, 12, 12, 10))
