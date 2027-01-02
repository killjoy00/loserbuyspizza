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

	# Navy bars top and bottom, matching Plate 03
	for bar: Rect2 in [Rect2(56, 30, 1808, 130), Rect2(56, 976, 1808, 78)]:
		var strip := ColorRect.new()
		strip.color = Palette.NAVY
		strip.position = bar.position
		strip.size = bar.size
		add_child(strip)

	var title := Palette.make_headline("PLAYER SELECT", 104, Palette.PAPER)
	title.position = Vector2(88, 30)
	add_child(title)

	_header_ready_lbl = Label.new()
	_header_ready_lbl.position = Vector2(1330, 46)
	_header_ready_lbl.size = Vector2(500, 96)
	_header_ready_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	Palette.style_label(_header_ready_lbl, 80, Palette.PAPER)
	add_child(_header_ready_lbl)

	add_child(PadBanner.new(Vector2(800, 66), true))

	# Two rows of six character cards
	for i in range(all_chars.size()):
		var card := _build_character_card(all_chars[i], i)
		card.position = Vector2(56 + (i % 6) * 305, 184 + int(i / 6) * 394)
		add_child(card)

	var footer := HBoxContainer.new()
	footer.position = Vector2(88, 984)
	footer.add_theme_constant_override("separation", 40)
	add_child(footer)
	var ready_prompt := PromptButton.new("A", "READY", func() -> void: pass, 40, Palette.PAPER)
	ready_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE # a mouse picks by clicking a card
	footer.add_child(ready_prompt)
	footer.add_child(PromptButton.new("B", "BACK", SceneRouter.go_to.bind("join"), 40, Palette.PAPER))
	var keys := Label.new()
	keys.text = "KEYBOARD:  WASD + SPACE / Q   OR   ARROWS + ENTER / BACKSPACE"
	Palette.style_label(keys, 30, Palette.MUSTARD)
	footer.add_child(keys)

	var btn_go := Button.new()
	btn_go.text = "START MATCH"
	btn_go.position = Vector2(1580, 983)
	btn_go.focus_mode = Control.FOCUS_NONE
	Palette.style_button(btn_go, 38, true)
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
	add_child(btn_go)

	_refresh_cards()


func _exit_tree() -> void:
	if SessionManager.seats_changed.is_connected(_refresh_cards):
		SessionManager.seats_changed.disconnect(_refresh_cards)


func _build_character_card(c: CharacterData, index: int) -> Panel:
	var panel := Panel.new()
	panel.size = Vector2(283, 370)
	panel.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_pick_with_mouse(c.id, index)
	)

	panel.draw.connect(func() -> void:
		if panel.get_meta(&"cursor", false):
			var gap := Palette.make_flat_box(Palette.PAPER, Palette.PAPER, 4, 13)
			gap.draw_center = false
			panel.draw_style_box(gap, Rect2(Vector2(-1, -1), panel.size + Vector2(2, 2)))
	)

	var rig := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
	panel.add_child(rig)
	rig.position = Vector2(141, 176)
	rig.configure(c.id, -1, false, 1.45)

	var name_lbl := Label.new()
	name_lbl.text = c.display_name.to_upper()
	name_lbl.position = Vector2(0, 296)
	name_lbl.size = Vector2(283, 64)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Palette.style_label(name_lbl, 52, Palette.NAVY)
	panel.add_child(name_lbl)

	var tags_row := HBoxContainer.new()
	tags_row.add_theme_constant_override("separation", 4)
	panel.add_child(tags_row)

	var ready_lbl := Label.new()
	ready_lbl.text = "READY!"
	ready_lbl.position = Vector2(140, 250)
	ready_lbl.rotation_degrees = -7.0
	Palette.style_label(ready_lbl, 38, Palette.RED)
	ready_lbl.add_theme_stylebox_override("normal", Palette.make_flat_box(Palette.PAPER, Palette.RED, 4, 6, 12, 0))
	panel.add_child(ready_lbl)

	_cards[c.id] = {"panel": panel, "tags_row": tags_row, "ready_lbl": ready_lbl, "rig": rig}
	return panel


## A click picks for the first player who has not locked in yet.
func _pick_with_mouse(char_id: String, index: int) -> void:
	for s in SessionManager.get_claimed_seats():
		var sidx: int = int(s["seat_index"])
		if not bool(s["is_bot"]) and not bool(s["ready"]) and SessionManager.set_seat_character(sidx, char_id):
			_cursor_by_seat[sidx] = index
			SessionManager.set_seat_ready(sidx, true)
			return


func _physics_process(_delta: float) -> void:
	var all_chars := Palette.get_all_characters()
	if all_chars.is_empty():
		return

	for seat in SessionManager.get_claimed_seats():
		if bool(seat["is_bot"]):
			continue
		var sidx: int = int(seat["seat_index"])
		var cur: int = int(_cursor_by_seat.get(sidx, 0))
		if InputRouter.is_just_pressed(sidx, "y"):
			SessionManager.release_lost_seat()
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
				if not SessionManager.set_seat_character(sidx, all_chars[cur].id):
					_refresh_cards()
			if InputRouter.is_action_just_pressed(sidx):
				if SessionManager.set_seat_character(sidx, all_chars[cur].id):
					SessionManager.set_seat_ready(sidx, true)
			elif InputRouter.is_secondary_just_pressed(sidx):
				SceneRouter.go_to("join", "peel")
				return
		elif InputRouter.is_secondary_just_pressed(sidx):
			SessionManager.set_seat_ready(sidx, false)

	if not SceneRouter.is_busy() and SessionManager.are_all_claimed_ready():
		SceneRouter.go_to("join", "peel") # back to the pizza, which runs the countdown


## Escape, or B on a pad that has not joined. A joined pad's B unlocks its pick first.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not (event is InputEventJoypadButton and InputRouter.get_seat_for_device(event.device) != -1):
		SceneRouter.go_to("join", "peel")


func _refresh_cards() -> void:
	var all_chars := Palette.get_all_characters()
	var claimed := SessionManager.get_claimed_seats()
	var waiting := InputRouter.get_waiting_seats()
	var ready_cnt: int = 0
	for s in claimed:
		if bool(s["ready"]) and not waiting.has(int(s["seat_index"])):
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
			var sidx: int = int(s["seat_index"])
			var is_ready: bool = bool(s["ready"])
			var shown_id: String = str(s["character_id"])
			if not is_ready and not bool(s["is_bot"]) and _cursor_by_seat.has(sidx) and not all_chars.is_empty():
				shown_id = all_chars[int(_cursor_by_seat[sidx]) % all_chars.size()].id
			if shown_id == char_id:
				var cdata := Palette.get_character(char_id)
				var tag := Label.new()
				tag.text = "P%d" % (sidx + 1)
				Palette.style_label(tag, 40, cdata.get_contrast_color())
				tag.add_theme_stylebox_override("normal", Palette.make_flat_box(cdata.color, Palette.NAVY, 4, 8, 14, 0))
				tags_row.add_child(tag)
				if is_ready:
					locked = true
				else:
					has_live_cursor = true

		var ready_lbl: Label = entry["ready_lbl"]
		if locked and not ready_lbl.visible:
			(entry["rig"] as CharacterRig).trigger_squash(Vector2(1.3, 0.7))
		ready_lbl.visible = locked
		(entry["rig"] as CharacterRig).set_pose("win" if locked else "idle")
		var panel: Panel = entry["panel"]
		var box := Palette.make_flat_box(Palette.PAPER, Palette.NAVY, 5, 14)
		if has_live_cursor: # red double outline
			box.border_color = Palette.RED
			box.set_border_width_all(13)
			box.set_expand_margin_all(6.0)
		panel.set_meta(&"cursor", has_live_cursor)
		panel.queue_redraw()
		panel.add_theme_stylebox_override("panel", box)
