extends Control
## Plate 05: Standings screen.
## One ranked list (first to last) on the left; last place highlighted in red.
## Cracked pizza slice, bill, and "STILL YOU." / "YOUR TURN." stamp on the right.

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")

const LOSER_AT := Vector2(1390, 400)

var _btn_next: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	SessionManager.seat_left.connect(_on_seat_left)
	var ranked := SessionManager.get_ranked_seats()
	if ranked.is_empty():
		SessionManager.ensure_minimum_demo_players(4)
		ranked = SessionManager.get_ranked_seats()

	var loser_seat: Dictionary = ranked[ranked.size() - 1]

	# Left column: STANDINGS banner + full ranked table
	var banner := ColorRect.new()
	banner.color = Palette.NAVY
	banner.position = Vector2(56, 40)
	banner.size = Vector2(980, 150)
	add_child(banner)
	var heading := Palette.make_headline("STANDINGS" if not SessionManager.is_single_minigame_mode else "ROUND RESULT", 124, Palette.PAPER)
	heading.position = Vector2(30, 0)
	banner.add_child(heading)

	var round_lbl := Label.new()
	if SessionManager.current_round_number > SessionManager.rounds_per_match:
		round_lbl.text = "TIEBREAKER"
	elif not SessionManager.is_single_minigame_mode:
		round_lbl.text = "ROUND %d/%d" % [SessionManager.current_round_number, SessionManager.rounds_per_match]
	round_lbl.size = Vector2(950, 150)
	round_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	round_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Palette.style_label(round_lbl, 56, Palette.MUSTARD)
	banner.add_child(round_lbl)

	var match_done := SessionManager.is_match_over()
	var table := VBoxContainer.new()
	table.position = Vector2(56, 190)
	table.add_theme_constant_override("separation", 0)
	add_child(table)
	var highlight_all_tied: bool = SessionManager.is_single_minigame_mode or match_done or SessionManager.tiebreaker_active
	var losers: Array = SessionManager.get_tied_last_place_seats() if highlight_all_tied else []
	var rows: Array[PanelContainer] = []
	for s in ranked:
		var better: int = ranked.filter(func(o: Dictionary) -> bool: return int(o["total_score"]) > int(s["total_score"])).size()
		var row := _build_rank_row(better + 1, s, s == loser_seat or losers.has(int(s["seat_index"])))
		table.add_child(row)
		rows.append(row)

	var btn_next := Button.new()
	_btn_next = btn_next
	btn_next.position = Vector2(56, 948)
	btn_next.custom_minimum_size = Vector2(980, 0)
	if match_done:
		btn_next.text = "SETTLE THE BILL"
	elif SessionManager.tiebreaker_active:
		btn_next.text = "SUDDEN-DEATH TIEBREAKER"
	else:
		btn_next.text = "NEXT ROUND"
	Palette.style_button(btn_next, 42, true)
	btn_next.pressed.connect(func() -> void:
		if SceneRouter.is_busy():
			return
		if match_done:
			SceneRouter.go_to("finale", "stamp")
		else:
			var choices := SessionManager.get_loser_choices()
			if not choices.is_empty():
				SessionManager.pending_loser_choices = choices
				SceneRouter.go_to("round_pick", "peel")
			else:
				SessionManager.prepare_next_match_round()
				SceneRouter.go_to("gameplay", "peel")
	)
	add_child(btn_next)
	btn_next.disabled = true # 1.5 s read before a masher can skip it
	create_tween().tween_callback(func() -> void:
		btn_next.disabled = false
		btn_next.grab_focus()
	).set_delay(1.5)

	# Right side: Loser reacting on the cracked slice + stamp
	add_child(Receipt.new(PackedVector2Array([
		LOSER_AT + Vector2(150, 40), Vector2(1610, 230), Vector2(1750, 180), Vector2(1810, 330),
		Vector2(1700, 480), Vector2(1660, 620), Vector2(1780, 740), Vector2(1700, 850),
	]), 104.0))
	var rig := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
	add_child(rig)
	rig.position = LOSER_AT
	rig.configure(str(loser_seat["character_id"]), int(loser_seat["seat_index"]), false, 2.7)
	rig.set_pose("loss")

	var stamp := Label.new()
	stamp.text = SessionManager.get_last_place_stamp_text()
	stamp.position = Vector2(1130, 910)
	stamp.custom_minimum_size = Vector2(560, 0)
	stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Palette.style_label(stamp, 96, Palette.RED)
	stamp.add_theme_stylebox_override("normal", Palette.make_flat_box(Palette.PAPER, Palette.RED, 8, 14, 24, 2))
	stamp.rotation_degrees = -4.0
	add_child(stamp)

	add_child(PadBanner.new(Vector2(1068, 40)))

	if not SessionManager.reduced_motion:
		_animate_standings_entrance(rows, rig, stamp)


func _animate_standings_entrance(rows: Array[PanelContainer], rig: CharacterRig, stamp: Label) -> void:
	for i in range(rows.size()):
		var row: PanelContainer = rows[i]
		row.modulate.a = 0.0
		var rt := create_tween()
		rt.tween_interval(0.05 * float(i))
		rt.tween_property(row, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var bill_changed: bool = SessionManager.previous_last_place_seat != -1 and SessionManager.current_last_place_seat != SessionManager.previous_last_place_seat
	if bill_changed:
		rig.trigger_squash(Vector2(1.24, 0.78))
	stamp.pivot_offset = Vector2(280.0, 56.0)
	stamp.scale = Vector2(1.38, 1.38) if bill_changed else Vector2(1.18, 1.18)
	var st := create_tween()
	st.tween_interval(0.18)
	st.tween_property(stamp, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _exit_tree() -> void:
	if SessionManager.seat_left.is_connected(_on_seat_left):
		SessionManager.seat_left.disconnect(_on_seat_left)


func _on_seat_left(_seat: int) -> void: # deal the table again without them
	SceneRouter.go_to("standings" if SessionManager.can_match_continue() else "title", "peel")


## The match can be paused or left from here too.
func _unhandled_input(event: InputEvent) -> void:
	var menu := PauseMenu.open_for(event, self)
	if menu:
		menu.tree_exited.connect(func() -> void:
			if is_inside_tree() and not _btn_next.disabled:
				_btn_next.grab_focus()
		)


func _build_rank_row(rank_num: int, seat: Dictionary, is_last: bool) -> PanelContainer:
	var cdata := Palette.get_character(str(seat["character_id"]))
	var row_panel := PanelContainer.new()
	row_panel.custom_minimum_size = Vector2(980, 90)
	var fg := Palette.PAPER if is_last else Palette.NAVY
	var box := Palette.make_flat_box(Palette.RED if is_last else Palette.PAPER, Palette.NAVY, 0, 0, 34, 0)
	box.border_width_bottom = 4
	row_panel.add_theme_stylebox_override("panel", box)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 24)
	row_panel.add_child(h)

	var rank_lbl := Label.new()
	rank_lbl.text = str(rank_num)
	rank_lbl.custom_minimum_size = Vector2(70, 0)
	Palette.style_label(rank_lbl, 62, fg)
	h.add_child(rank_lbl)

	var name_lbl := Label.new()
	name_lbl.text = "%s  (P%d)" % [cdata.display_name.to_upper(), int(seat["seat_index"]) + 1]
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Palette.style_label(name_lbl, 62, fg)
	h.add_child(name_lbl)

	var delta_val: int = int(seat["last_round_delta"])
	var delta_lbl := Label.new()
	delta_lbl.text = "+%d" % delta_val if delta_val > 0 else ""
	Palette.style_label(delta_lbl, 44, Palette.PAPER if is_last else Palette.DARK_TEAL)
	h.add_child(delta_lbl)

	var total_lbl := Label.new()
	total_lbl.text = str(int(seat["total_score"]))
	total_lbl.custom_minimum_size = Vector2(110, 0)
	total_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	Palette.style_label(total_lbl, 68, fg)
	h.add_child(total_lbl)

	return row_panel


func _draw() -> void:
	# Cracked pizza slice beneath the last-place character
	var left_half := PackedVector2Array([
		Vector2(1090, 640), Vector2(1380, 540), Vector2(1362, 610), Vector2(1400, 660), Vector2(1368, 730), Vector2(1385, 830)
	])
	var right_half := PackedVector2Array([
		Vector2(1420, 545), Vector2(1700, 650), Vector2(1430, 830), Vector2(1410, 735), Vector2(1444, 662), Vector2(1404, 612)
	])
	for half: PackedVector2Array in [left_half, right_half]:
		var side := half.duplicate()
		for i in side.size():
			side[i] += Vector2(0, 38)
		for layer: Array in [[side, Palette.MUSTARD], [half, Palette.MUSTARD.lerp(Palette.PAPER, 0.55)]]:
			var pts: PackedVector2Array = layer[0]
			draw_colored_polygon(pts, layer[1])
			pts.append(pts[0])
			draw_polyline(pts, Palette.NAVY, 6.0, true)
	for spot: Vector2 in [Vector2(1235, 655), Vector2(1545, 672)]:
		draw_set_transform(spot, 0.0, Vector2(1.0, 0.6))
		draw_circle(Vector2.ZERO, 48.0, Palette.NAVY)
		draw_circle(Vector2.ZERO, 43.0, Palette.RED)
	draw_set_transform(Vector2.ZERO)
	Palette.draw_shock_lines(self, LOSER_AT, 235.0, [-150.0, -135.0, -120.0, -60.0])
