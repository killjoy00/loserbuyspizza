class_name PizzaWheel
extends Control
## Top-down 8-slice pizza widget used on the Join screen (Plate 02).
## Empty slices show dashed outlines and "PRESS A".
## Joined slices show the player's character, a pale tint, a full-strength crust and READY / NOT READY / LOST PAD.

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")

var seats_snapshot: Array[Dictionary] = []
var countdown_number: int = 0 # 0 = hidden, 1..3 = show center badge

var _rigs: Dictionary = {} # seat -> CharacterRig


func refresh(p_seats: Array[Dictionary], p_countdown: int = 0) -> void:
	seats_snapshot.assign(p_seats.duplicate(true))
	countdown_number = p_countdown
	for seat in seats_snapshot:
		_refresh_rig(seat)
	queue_redraw()


func _refresh_rig(seat: Dictionary) -> void:
	var idx: int = int(seat["seat_index"])
	var rig: CharacterRig = _rigs.get(idx)
	if not bool(seat["claimed"]):
		if rig:
			rig.queue_free()
			_rigs.erase(idx)
		return
	if rig == null:
		rig = CHARACTER_RIG_SCENE.instantiate() as CharacterRig
		add_child(rig)
		rig.position = _slice_center(idx) - Vector2(0, 48)
		rig.trigger_squash(Vector2(1.35, 0.6))
		_rigs[idx] = rig
	if rig.character_id != str(seat["character_id"]) or rig.seat_index != idx:
		rig.configure(str(seat["character_id"]), idx, false, 0.95)
	var pose: String = "win" if bool(seat["ready"]) else "idle"
	if InputRouter.get_waiting_seats().has(idx):
		pose = "loss"
	if rig.pose != pose:
		rig.set_pose(pose)


func _outer_r() -> float:
	return minf(size.x, size.y) * 0.49


func _slice_center(idx: int) -> Vector2:
	return size * 0.5 + Vector2.from_angle(-PI + (float(idx) + 0.5) * TAU / 8.0) * _outer_r() * 0.61


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var outer_r: float = _outer_r()
	var inner_r: float = outer_r * 0.89
	var hub_r: float = outer_r * 0.2
	var font: Font = Palette.get_display_font()

	for seat in seats_snapshot:
		var idx: int = int(seat["seat_index"])
		var a0: float = -PI + float(idx) * TAU / 8.0
		var a1: float = a0 + TAU / 8.0
		var claimed: bool = bool(seat["claimed"])
		var mid: Vector2 = _slice_center(idx)
		if claimed:
			var ink: Color = Palette.get_character(str(seat["character_id"])).color
			_draw_ring_wedge(center, inner_r, outer_r, a0, a1, ink)
			_draw_ring_wedge(center, hub_r, inner_r, a0, a1, ink.lerp(Palette.PAPER, 0.72))
			draw_arc(center, inner_r, a0, a1, 18, Palette.NAVY, 4.0, true)
			var ready_flag: bool = bool(seat["ready"])
			_draw_centered(font, "P%d%s" % [idx + 1, " BOT" if bool(seat["is_bot"]) else ""], mid + Vector2(0, 62), 44, Palette.NAVY)
			var status: String = "READY" if ready_flag else "NOT READY"
			if InputRouter.get_waiting_seats().has(idx):
				ready_flag = false
				status = "LOST PAD"
			_draw_centered(font, status, mid + Vector2(0, 98), 32, Palette.DARK_TEAL if ready_flag else Palette.RED)
		else:
			_draw_ring_wedge(center, inner_r, outer_r, a0, a1, Palette.PAPER.lerp(Palette.MUSTARD, 0.18))
			for dash in 9:
				var from: float = a0 + (float(dash) + 0.2) * TAU / 72.0
				draw_arc(center, inner_r, from, from + TAU / 72.0 * 0.6, 4, Palette.NAVY, 4.0, true)
			_draw_centered(font, "PRESS A", mid + Vector2(0, 16), 44, Palette.NAVY)

	for i in 8:
		var dir := Vector2.from_angle(-PI + float(i) * TAU / 8.0)
		var solid: bool = _is_claimed(i) or _is_claimed((i + 7) % 8) # an edge belongs to both slices
		if solid:
			draw_line(center + dir * hub_r, center + dir * outer_r, Palette.NAVY, 5.0, true)
		else:
			draw_dashed_line(center + dir * hub_r, center + dir * inner_r, Palette.NAVY, 4.0, 18.0)
			draw_line(center + dir * inner_r, center + dir * outer_r, Palette.NAVY, 5.0, true)
	draw_arc(center, outer_r, 0.0, TAU, 96, Palette.NAVY, 6.0, true)

	draw_circle(center, hub_r, Palette.NAVY)
	if countdown_number > 0:
		_draw_centered(font, str(countdown_number), center + Vector2(0, 58), 164, Palette.PAPER)
	else:
		_draw_centered(font, "PIZZA", center + Vector2(0, 17), 48, Palette.MUSTARD)


func _is_claimed(idx: int) -> bool:
	return idx < seats_snapshot.size() and bool(seats_snapshot[idx]["claimed"])


func _draw_centered(font: Font, text: String, baseline: Vector2, font_size: int, ink: Color) -> void:
	draw_string(font, baseline - Vector2(150, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 300.0, font_size, ink)


func _draw_ring_wedge(center: Vector2, r_in: float, r_out: float, a0: float, a1: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var steps: int = 12
	for s in range(steps + 1):
		pts.append(center + Vector2.from_angle(lerpf(a0, a1, float(s) / float(steps))) * r_out)
	for s in range(steps, -1, -1):
		pts.append(center + Vector2.from_angle(lerpf(a0, a1, float(s) / float(steps))) * r_in)
	draw_colored_polygon(pts, col)
