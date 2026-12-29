class_name PizzaWheel
extends Control
## Top-down 8-slice pizza widget used on the Join screen (Plate 02).
## Empty slices show dashed outlines and "PRESS A".
## Joined slices show pale character tint, full-strength crust, and READY / NOT READY.

var seats_snapshot: Array[Dictionary] = []
var countdown_number: int = 0 # 0 = hidden, 1..3 = show center badge


func _ready() -> void:
	custom_minimum_size = Vector2(760, 760)


func refresh(p_seats: Array[Dictionary], p_countdown: int = 0) -> void:
	seats_snapshot.assign(p_seats.duplicate(true))
	countdown_number = p_countdown
	queue_redraw()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var outer_r: float = minf(size.x, size.y) * 0.45
	var inner_r: float = outer_r * 0.86
	var hub_r: float = outer_r * 0.20
	var font: Font = Palette.get_display_font()

	for i in range(8):
		var a0: float = -PI + float(i) * (TAU / 8.0)
		var a1: float = a0 + (TAU / 8.0)
		var mid_a: float = (a0 + a1) * 0.5

		var seat: Dictionary = seats_snapshot[i] if i < seats_snapshot.size() else {}
		var claimed: bool = bool(seat.get("claimed", false))
		var ready_flag: bool = bool(seat.get("ready", false))
		var is_bot: bool = bool(seat.get("is_bot", false))

		var fill_col: Color = Palette.PAPER
		var crust_col: Color = Color(Palette.PAPER.r * 0.94, Palette.PAPER.g * 0.92, Palette.PAPER.b * 0.86, 1.0)
		if claimed:
			var cdata := Palette.get_character(str(seat.get("character_id", "bolt")))
			crust_col = cdata.color
			fill_col = cdata.color.lerp(Palette.PAPER, 0.72)

		_draw_ring_wedge(center, inner_r, outer_r, a0, a1, crust_col)
		_draw_ring_wedge(center, hub_r, inner_r, a0, a1, fill_col)

		# Slice borders (solid for claimed, dashed-feel lighter ink for empty)
		var line_col := Palette.NAVY if claimed else Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.55)
		draw_arc(center, outer_r, a0, a1, 18, line_col, 5.0, true)
		draw_arc(center, inner_r, a0, a1, 18, line_col, 3.5, true)
		draw_line(center + Vector2(cos(a0), sin(a0)) * hub_r, center + Vector2(cos(a0), sin(a0)) * outer_r, line_col, 4.0)

		var label_pos: Vector2 = center + Vector2(cos(mid_a), sin(mid_a)) * (outer_r * 0.54)
		if claimed:
			var cdata := Palette.get_character(str(seat.get("character_id", "bolt")))
			var tag: String = "P%d%s" % [i + 1, " BOT" if is_bot else ""]
			var status: String = "READY" if ready_flag else "NOT READY"
			draw_string(font, label_pos + Vector2(-70, -14), tag + " · " + cdata.display_name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 140.0, 26, Palette.NAVY)
			draw_string(font, label_pos + Vector2(-70, 18), status, HORIZONTAL_ALIGNMENT_CENTER, 140.0, 24, Palette.DARK_TEAL if ready_flag else Palette.RED)
		else:
			draw_string(font, label_pos + Vector2(-60, 8), "PRESS A", HORIZONTAL_ALIGNMENT_CENTER, 120.0, 26, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.65))

	# Center hub
	draw_circle(center, hub_r, Palette.NAVY)
	draw_arc(center, hub_r, 0.0, TAU, 32, Palette.PAPER, 4.0, true)
	if countdown_number > 0:
		draw_string(font, center + Vector2(-50, 28), str(countdown_number), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 76, Palette.PAPER)
	else:
		draw_string(font, center + Vector2(-60, 10), "PIZZA", HORIZONTAL_ALIGNMENT_CENTER, 120.0, 28, Palette.MUSTARD)


func _draw_ring_wedge(center: Vector2, r_in: float, r_out: float, a0: float, a1: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var steps: int = 12
	for s in range(steps + 1):
		var a := lerpf(a0, a1, float(s) / float(steps))
		pts.append(center + Vector2(cos(a), sin(a)) * r_out)
	for s in range(steps, -1, -1):
		var a := lerpf(a0, a1, float(s) / float(steps))
		pts.append(center + Vector2(cos(a), sin(a)) * r_in)
	draw_colored_polygon(pts, col)
