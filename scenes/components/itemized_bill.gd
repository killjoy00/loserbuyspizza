class_name ItemizedBill
extends Node2D
## The loser's receipt: every round, what it earned them, and the total due. Unrolls downward.

const WIDTH: float = 500.0
const PAD: float = 30.0
const MAX_HEIGHT: float = 1010.0

var progress: float = 1.0: # 0 = rolled up, 1 = fully unrolled
	set(value):
		progress = value
		queue_redraw()

var _lines: Array[Array] = [] # [left, right, font size, ink]; an empty line is a dashed rule
var _line_scale: float = 1.0


func _init(seat: Dictionary, history: Array[Dictionary], stats: Dictionary) -> void:
	var seat_index: int = int(seat["seat_index"])
	_lines.append(["THE BILL", "P%d" % (seat_index + 1), 74, Palette.NAVY])
	_lines.append([])
	var number: int = 0
	var bills: int = 0
	var any_picked: bool = false
	for h: Dictionary in history:
		number += int(not h["tiebreaker"])
		bills += int(int(h["loser"]) == seat_index)
		if not h["points"].has(seat_index):
			continue
		var name: String = "%s %s" % ["T" if h["tiebreaker"] else str(number), str(h["title"]).trim_suffix("!").to_upper()]
		if h["picked"] and _held_before(history, h) == seat_index:
			name += " *"
			any_picked = true
		_lines.append([name, RoundResult.ordinal(Awards.place(h["points"], seat_index)), 36, Palette.NAVY])
	_lines.append([])
	_lines.append(["POINTS", str(int(seat["total_score"])), 36, Palette.NAVY])
	_lines.append(["BUTTONS PRESSED", str(int(stats.get(seat_index, {}).get("presses", 0))), 36, Palette.NAVY])
	if history.size() > 1:
		_lines.append(["ROUNDS HOLDING THIS", str(bills), 36, Palette.NAVY])
	_lines.append([])
	_lines.append(["TOTAL DUE", "1 PIZZA", 60, Palette.RED])
	if any_picked:
		_lines.append(["* YOU PICKED THIS ONE", "", 30, Palette.DARK_TEAL])
	_line_scale = minf(1.0, (MAX_HEIGHT - PAD * 2.0) / _full_height())


## Who held the bill going into a round, and so got to pick it.
func _held_before(history: Array[Dictionary], round_record: Dictionary) -> int:
	var at: int = history.find(round_record)
	return int(history[at - 1]["loser"]) if at > 0 else -1


func _line_height(line: Array) -> float:
	return (30.0 if line.is_empty() else float(line[2]) * 1.28) * _line_scale


func _full_height() -> float:
	return _lines.map(_line_height).reduce(func(a: float, b: float) -> float: return a + b)


func _draw() -> void:
	var paper: float = (_full_height() + PAD * 2.0) * progress
	if paper < 12.0:
		return
	var outline := PackedVector2Array([Vector2.ZERO, Vector2(WIDTH, 0.0), Vector2(WIDTH, paper)])
	for i in range(1, 20): # torn edge
		outline.append(Vector2(WIDTH * (1.0 - i / 20.0), paper + (16.0 if i % 2 == 1 else 0.0)))
	outline.append(Vector2(0.0, paper))
	draw_colored_polygon(outline, Palette.PAPER)
	outline.append(outline[0])
	draw_polyline(outline, Palette.NAVY, 6.0, true)

	var font := Palette.get_display_font()
	var y: float = PAD
	for line in _lines:
		var h: float = _line_height(line)
		if y + h > paper:
			return
		if line.is_empty():
			draw_dashed_line(Vector2(PAD, y + h * 0.5), Vector2(WIDTH - PAD, y + h * 0.5), Palette.NAVY, 4.0, 12.0)
		else:
			var fs: int = int(float(line[2]) * _line_scale)
			var baseline: float = y + h * 0.78
			var right_w: float = font.get_string_size(line[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(font, Vector2(PAD, baseline), line[0], HORIZONTAL_ALIGNMENT_LEFT, WIDTH - PAD * 2.0 - right_w - 12.0, fs, line[3])
			draw_string(font, Vector2(WIDTH - PAD - right_w, baseline), line[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, line[3])
		y += h
