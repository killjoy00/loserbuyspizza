extends Control
## Plate 05: Standings screen.
## One ranked list (first to last) on the left; last place highlighted in red.
## Cracked pizza slice, bill, and "STILL YOU." / "YOUR TURN." stamp on the right.

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")

var _loser_character_id: String = "gus"


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var ranked := SessionManager.get_ranked_seats()
	if ranked.is_empty():
		SessionManager.ensure_minimum_demo_players(4)
		ranked = SessionManager.get_ranked_seats()

	var loser_seat: Dictionary = ranked[ranked.size() - 1]
	_loser_character_id = str(loser_seat["character_id"])

	# Left column: STANDINGS banner + full ranked table
	var left := VBoxContainer.new()
	left.position = Vector2(64, 52)
	left.custom_minimum_size = Vector2(920, 960)
	left.add_theme_constant_override("separation", 10)
	add_child(left)

	var banner := PanelContainer.new()
	banner.custom_minimum_size = Vector2(920, 108)
	banner.add_theme_stylebox_override("panel", Palette.make_flat_box(Palette.NAVY, Palette.NAVY, 0, 6, 24, 12))
	left.add_child(banner)

	var banner_lbl := Label.new()
	banner_lbl.text = "STANDINGS · ROUND %d/%d" % [SessionManager.current_round_number, SessionManager.rounds_per_match]
	if SessionManager.is_single_minigame_mode:
		banner_lbl.text = "ROUND RESULT"
	elif SessionManager.current_round_number > SessionManager.rounds_per_match:
		banner_lbl.text = "STANDINGS · TIEBREAKER"
	banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Palette.style_label(banner_lbl, 68, Palette.PAPER)
	banner.add_child(banner_lbl)

	for i in range(ranked.size()):
		var s: Dictionary = ranked[i]
		var is_last: bool = (i == ranked.size() - 1)
		left.add_child(_build_rank_row(i + 1, s, is_last))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(spacer)

	var match_done := SessionManager.is_match_over()
	var btn_next := Button.new()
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
			SessionManager.prepare_next_match_round()
			SceneRouter.go_to("gameplay", "peel")
	)
	left.add_child(btn_next)
	btn_next.disabled = true # 1.5 s read before a masher can skip it
	create_tween().tween_callback(func() -> void:
		btn_next.disabled = false
		btn_next.grab_focus()
	).set_delay(1.5)

	# Right side: Loser reacting on the cracked slice + stamp
	var rig := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
	add_child(rig)
	rig.position = Vector2(1420, 465)
	rig.configure(_loser_character_id, int(loser_seat["seat_index"]), false, 2.0)
	rig.set_pose("loss")

	var stamp := Label.new()
	stamp.text = SessionManager.get_last_place_stamp_text()
	stamp.position = Vector2(1170, 815)
	stamp.custom_minimum_size = Vector2(520, 110)
	stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Palette.style_label(stamp, 76, Palette.RED)
	stamp.add_theme_stylebox_override("normal", Palette.make_flat_box(Palette.PAPER, Palette.RED, 6, 10, 20, 8))
	stamp.rotation_degrees = -4.0
	add_child(stamp)


func _build_rank_row(rank_num: int, seat: Dictionary, is_last: bool) -> PanelContainer:
	var cdata := Palette.get_character(str(seat["character_id"]))
	var row_panel := PanelContainer.new()
	row_panel.custom_minimum_size = Vector2(920, 74)
	var bg := Palette.RED if is_last else Palette.PAPER
	var fg := Palette.PAPER if is_last else Palette.NAVY
	row_panel.add_theme_stylebox_override("panel", Palette.make_flat_box(bg, Palette.NAVY, 3, 4, 22, 8))

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 24)
	row_panel.add_child(h)

	var rank_lbl := Label.new()
	rank_lbl.text = str(rank_num)
	rank_lbl.custom_minimum_size = Vector2(56, 0)
	Palette.style_label(rank_lbl, 46, fg)
	h.add_child(rank_lbl)

	var name_lbl := Label.new()
	name_lbl.text = "%s  (P%d)" % [cdata.display_name.to_upper(), int(seat["seat_index"]) + 1]
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Palette.style_label(name_lbl, 46, fg)
	h.add_child(name_lbl)

	var delta_val: int = int(seat["last_round_delta"])
	var delta_lbl := Label.new()
	delta_lbl.text = "+%d" % delta_val if delta_val > 0 else ""
	Palette.style_label(delta_lbl, 34, Palette.MUSTARD if is_last else Palette.DARK_TEAL)
	h.add_child(delta_lbl)

	var total_lbl := Label.new()
	total_lbl.text = str(int(seat["total_score"]))
	total_lbl.custom_minimum_size = Vector2(110, 0)
	total_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	Palette.style_label(total_lbl, 52, fg)
	h.add_child(total_lbl)

	return row_panel


func _draw() -> void:
	# Cracked pizza slice beneath the last-place character
	var left_slice := PackedVector2Array([
		Vector2(1150, 620), Vector2(1410, 560), Vector2(1400, 635), Vector2(1425, 680), Vector2(1385, 760)
	])
	var right_slice := PackedVector2Array([
		Vector2(1430, 565), Vector2(1690, 625), Vector2(1460, 765), Vector2(1445, 680), Vector2(1422, 635)
	])
	draw_colored_polygon(left_slice, Palette.MUSTARD.lerp(Palette.PAPER, 0.55))
	draw_colored_polygon(right_slice, Palette.MUSTARD.lerp(Palette.PAPER, 0.55))
	left_slice.append(left_slice[0])
	right_slice.append(right_slice[0])
	draw_polyline(left_slice, Palette.NAVY, 6.0, true)
	draw_polyline(right_slice, Palette.NAVY, 6.0, true)

	# Paper receipt curling off to the right
	var receipt := Rect2(1615, 220, 145, 420)
	draw_rect(receipt, Palette.PAPER, true)
	draw_rect(receipt, Palette.NAVY, false, 5.0)
	for i in range(10):
		var y: float = receipt.position.y + 32.0 + float(i) * 36.0
		draw_line(Vector2(receipt.position.x + 22.0, y), Vector2(receipt.position.x + 122.0, y), Palette.NAVY, 4.0)
