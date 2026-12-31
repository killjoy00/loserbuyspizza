class_name CharacterRig
extends Node2D
## Procedural single-model renderer for all 12 cast members.
## Enforces the visual design guide:
## - One cast, every screen (menus, arenas, standings, finale)
## - Thick navy contour with thin cream edge outside it
## - Default neutral height >= 130 px at 1080p (>= 12% viewport height)

const NEUTRAL_HEIGHT: float = 136.0 # core silhouette to feet at visual_scale 1.0; still >= 130 px at 0.96
const FEET_Y: float = 62.0
# Measured core height of each drawn shape, contour included, accessory excluded.
const DRAWN_HEIGHT: Dictionary = {
	"cube": 113.0, "sphere": 120.0, "pyramid": 129.0, "diamond": 131.0, "star": 135.0, "hexagon": 118.0,
	"half_dome": 119.0, "octagon": 109.0, "open_ring": 118.0, "cylinder": 121.0, "plus": 117.0, "crescent": 119.0,
}
const TAG_TIP_Y: float = -66.0
const TAG_TEXT_SIZE: int = 22
const MIN_TAG_SCALE: float = 0.91 # a small character keeps a tag that can be read on a Steam Deck

@export var character_id: String = "bolt"
@export var seat_index: int = -1
@export var show_seat_tag: bool = true
@export var visual_scale: float = 1.0
@export var pose: String = "idle" # idle | win | loss

var holds_slice: bool = false # finale winners eat

var _data: CharacterData
var _time: float = 0.0
var _squash: Vector2 = Vector2.ONE


func _ready() -> void:
	_data = Palette.get_character(character_id)
	queue_redraw()


func configure(p_character_id: String, p_seat_index: int = -1, p_show_tag: bool = true, p_scale: float = 1.0) -> void:
	character_id = p_character_id
	seat_index = p_seat_index
	show_seat_tag = p_show_tag
	visual_scale = p_scale
	_data = Palette.get_character(character_id)
	queue_redraw()


func set_pose(p_pose: String) -> void:
	pose = p_pose
	queue_redraw()


func trigger_squash(amount: Vector2) -> void:
	_squash = amount


func get_tag_scale() -> float:
	return maxf(visual_scale * NEUTRAL_HEIGHT / float(DRAWN_HEIGHT.get(_data.shape, 120.0)), MIN_TAG_SCALE)


## Local y of the seat tag's top edge, for anything that sits on it. It differs per character.
func get_tag_top() -> float:
	var s: float = visual_scale * NEUTRAL_HEIGHT / float(DRAWN_HEIGHT.get(_data.shape, 120.0))
	return FEET_Y * (visual_scale - s) + TAG_TIP_Y * s - 41.0 * get_tag_scale()


func _process(delta: float) -> void:
	_time += delta
	_squash = _squash.lerp(Vector2.ONE, clampf(12.0 * delta, 0.0, 1.0))
	queue_redraw()


func _draw() -> void:
	if _data == null:
		_data = Palette.get_character(character_id)

	var bob: float = sin(_time * 4.5 + float(maxi(0, seat_index))) * 2.5
	if pose == "win":
		bob = -absf(sin(_time * 7.0)) * 10.0
	elif pose == "loss":
		bob = sin(_time * 18.0) * 1.5

	var s: float = visual_scale * NEUTRAL_HEIGHT / float(DRAWN_HEIGHT.get(_data.shape, 120.0))
	var ground: float = FEET_Y * (visual_scale - s) # every character's feet land on the same line
	var sx: float = _squash.x * s
	var sy: float = _squash.y * s
	draw_set_transform(Vector2(0.0, bob * s + ground), 0.0, Vector2(sx, sy))

	var body_col: Color = _data.color
	var face_col: Color = Palette.PAPER if _data.shape == "crescent" else Palette.NAVY
	var poly: PackedVector2Array = _build_body_polygon(_data.shape)

	# Ground shadow dot
	draw_ellipse_approx(Vector2(0.0, 62.0), Vector2(36.0, 10.0), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.22))

	# Limbs (drawn behind torso in body color with navy contour)
	_draw_limbs(body_col)

	# Accessory behind body (e.g. Diva's short cape)
	if _data.accessory == "short_cape":
		var cape := PackedVector2Array([Vector2(-16, -6), Vector2(-56, 36), Vector2(-24, 46), Vector2(6, 18)])
		_draw_outlined_poly(cape, Palette.RED)

	# Core geometric body: thin cream outer keyline -> navy contour -> flat body fill
	if _data.shape == "sphere":
		_draw_outlined_circle(Vector2(0, -4), 46.0, body_col)
	elif _data.shape == "open_ring":
		_draw_open_ring(body_col)
	else:
		_draw_outlined_poly(poly, body_col)

	# Facial expression
	_draw_face(face_col)

	# Front accessory
	_draw_accessory(_data.accessory)
	if holds_slice:
		_draw_held_slice(Vector2(50.0, -8.0))

	# Seat pointer tag (P1-P8) drawn un-squashed above head. get_tag_top() relies on this transform.
	var tag_scale: float = get_tag_scale()
	draw_set_transform(Vector2(0.0, ground + TAG_TIP_Y * (s - tag_scale)), 0.0, Vector2(tag_scale, tag_scale))
	if show_seat_tag and seat_index >= 0:
		_draw_seat_tag(body_col, _data.get_contrast_color())


func _draw_limbs(body_col: Color) -> void:
	var stride: float = sin(_time * 6.0) * 4.0 if pose != "loss" else 0.0
	# Legs
	_draw_limb_line(Vector2(-18, 34), Vector2(-24, 58 + stride), body_col)
	_draw_limb_line(Vector2(18, 34), Vector2(24, 58 - stride), body_col)
	# Arms
	var arm_y: float = -8.0 if pose == "win" else 6.0
	if pose == "loss":
		arm_y = 18.0
	_draw_limb_line(Vector2(-38, 4), Vector2(-54, arm_y), body_col)
	_draw_limb_line(Vector2(38, 4), Vector2(54, arm_y), body_col)


func _draw_held_slice(hand: Vector2) -> void:
	_draw_outlined_poly(PackedVector2Array([hand + Vector2(-24, 8), hand + Vector2(20, -26), hand + Vector2(28, 14)]), Palette.MUSTARD.lerp(Palette.PAPER, 0.45))
	draw_line(hand + Vector2(20, -26), hand + Vector2(28, 14), Palette.NAVY, 13.0, true)
	draw_line(hand + Vector2(20, -25), hand + Vector2(28, 13), Palette.MUSTARD, 7.0, true)
	draw_circle(hand + Vector2(10, -2), 5.5, Palette.RED)


func _draw_limb_line(a: Vector2, b: Vector2, col: Color) -> void:
	draw_line(a, b, Palette.PAPER, 15.0, true)
	draw_line(a, b, Palette.NAVY, 11.0, true)
	draw_line(a, b, col, 5.5, true)
	draw_circle(b, 7.0, Palette.NAVY)
	draw_circle(b, 4.0, col)


func _draw_outlined_poly(pts: PackedVector2Array, fill_col: Color) -> void:
	if pts.size() < 3:
		return
	var closed := pts.duplicate()
	closed.append(pts[0])
	# Cream outer halo keeps Vex legible on navy and characters legible over blasts
	draw_polyline(closed, Palette.PAPER, 11.0, true)
	draw_colored_polygon(pts, fill_col)
	draw_polyline(closed, Palette.NAVY, 6.0, true)


func _draw_outlined_circle(center: Vector2, radius: float, fill_col: Color) -> void:
	draw_circle(center, radius + 5.0, Palette.PAPER)
	draw_circle(center, radius + 2.5, Palette.NAVY)
	draw_circle(center, radius - 1.5, fill_col)


func _draw_open_ring(fill_col: Color) -> void:
	var c := Vector2(0, -4)
	draw_arc(c, 34.0, 0.0, TAU, 40, Palette.PAPER, 29.0, true)
	draw_arc(c, 34.0, 0.0, TAU, 40, Palette.NAVY, 24.0, true)
	draw_arc(c, 34.0, 0.0, TAU, 40, fill_col, 16.0, true)


func _draw_face(face_col: Color) -> void:
	if _data.shape == "open_ring":
		# Loop: eyes on top band, mouth below open hole
		draw_circle(Vector2(-10, -37), 3.2, face_col)
		draw_circle(Vector2(10, -37), 3.2, face_col)
		draw_arc(Vector2(0, 26), 8.0, 0.15, PI - 0.15, 12, face_col, 3.0)
		return

	var eye_y: float = -10.0
	if _data.shape == "pyramid":
		eye_y = 2.0
	elif _data.shape == "half_dome":
		eye_y = 0.0
	elif _data.shape == "cylinder":
		eye_y = -6.0

	draw_circle(Vector2(-12, eye_y), 4.0, face_col)
	draw_circle(Vector2(12, eye_y), 4.0, face_col)

	if pose == "loss" or _data.id == "gus":
		# Panicked / open frown mouth
		draw_arc(Vector2(0, eye_y + 22), 11.0, PI + 0.2, TAU - 0.2, 14, face_col, 3.5)
	elif _data.id == "spike":
		# Angry brows + shouting mouth
		draw_line(Vector2(-18, eye_y - 10), Vector2(-6, eye_y - 5), face_col, 3.5)
		draw_line(Vector2(18, eye_y - 10), Vector2(6, eye_y - 5), face_col, 3.5)
		draw_arc(Vector2(0, eye_y + 20), 9.0, PI + 0.2, TAU - 0.2, 12, face_col, 3.5)
	else:
		draw_arc(Vector2(0, eye_y + 10), 10.0, 0.2, PI - 0.2, 14, face_col, 3.5)


func _draw_accessory(acc: String) -> void:
	match acc:
		"red_antenna":
			draw_line(Vector2(0, -44), Vector2(0, -64), Palette.NAVY, 4.5)
			draw_circle(Vector2(0, -66), 8.0, Palette.NAVY)
			draw_circle(Vector2(0, -66), 5.0, Palette.RED)
		"black_sunglasses":
			draw_rect(Rect2(-26, -19, 22, 13), Palette.NAVY, true)
			draw_rect(Rect2(4, -19, 22, 13), Palette.NAVY, true)
			draw_line(Vector2(-4, -14), Vector2(4, -14), Palette.NAVY, 4.0)
		"white_headband":
			draw_rect(Rect2(-25, -18, 50, 10), Palette.PAPER, true)
			draw_rect(Rect2(-25, -18, 50, 10), Palette.NAVY, false, 3.5)
			draw_line(Vector2(-25, -13), Vector2(-46, -18), Palette.NAVY, 7.0)
			draw_line(Vector2(-25, -13), Vector2(-44, -18), Palette.PAPER, 3.5)
		"aviator_goggles":
			draw_circle(Vector2(-12, -16), 11.0, Palette.NAVY)
			draw_circle(Vector2(12, -16), 11.0, Palette.NAVY)
			draw_circle(Vector2(-12, -16), 7.0, Palette.MUSTARD)
			draw_circle(Vector2(12, -16), 7.0, Palette.MUSTARD)
		"backwards_cap":
			var cap := PackedVector2Array([Vector2(-24, -40), Vector2(24, -40), Vector2(42, -32), Vector2(24, -28), Vector2(-24, -28)])
			_draw_outlined_poly(cap, Palette.PAPER)
		"round_glasses":
			draw_arc(Vector2(-12, 0), 11.0, 0.0, TAU, 20, Palette.NAVY, 3.5)
			draw_arc(Vector2(12, 0), 11.0, 0.0, TAU, 20, Palette.NAVY, 3.5)
			draw_line(Vector2(-1, 0), Vector2(1, 0), Palette.NAVY, 3.0)
		"crooked_necktie":
			var tie := PackedVector2Array([Vector2(-4, 18), Vector2(5, 18), Vector2(11, 46), Vector2(2, 52), Vector2(-5, 44)])
			_draw_outlined_poly(tie, Palette.NAVY)
		"headphones":
			draw_arc(Vector2(0, -10), 46.0, PI + 0.2, TAU - 0.2, 24, Palette.NAVY, 6.0)
			draw_rect(Rect2(-52, -22, 12, 24), Palette.NAVY, true)
			draw_rect(Rect2(40, -22, 12, 24), Palette.NAVY, true)
		"floppy_nightcap":
			var hat := PackedVector2Array([Vector2(-26, -48), Vector2(26, -48), Vector2(46, -24), Vector2(28, -24), Vector2(18, -36)])
			_draw_outlined_poly(hat, Color("#F2C4C4"))
			draw_circle(Vector2(48, -20), 7.5, Palette.NAVY)
			draw_circle(Vector2(48, -20), 4.5, Palette.PAPER)
		"whistle":
			draw_line(Vector2(-14, 10), Vector2(0, 28), Palette.NAVY, 3.0)
			draw_line(Vector2(14, 10), Vector2(0, 28), Palette.NAVY, 3.0)
			draw_rect(Rect2(-7, 25, 14, 10), Palette.PAPER, true)
			draw_rect(Rect2(-7, 25, 14, 10), Palette.NAVY, false, 3.0)
		"tiny_top_hat":
			draw_rect(Rect2(-24, -52, 34, 7), Palette.NAVY, true)
			draw_rect(Rect2(-18, -72, 22, 22), Palette.NAVY, true)
			draw_rect(Rect2(-18, -72, 22, 22), Palette.PAPER, false, 2.0)


func _draw_seat_tag(bg_col: Color, txt_col: Color) -> void:
	var tag_rect := Rect2(-26, -104, 52, 28)
	draw_rect(tag_rect.grow(3.0), Palette.PAPER, true)
	draw_rect(tag_rect, bg_col, true)
	draw_rect(tag_rect, Palette.NAVY, false, 3.0)
	var pointer := PackedVector2Array([Vector2(-7, -76), Vector2(7, -76), Vector2(0, TAG_TIP_Y)])
	draw_colored_polygon(pointer, bg_col)
	draw_polyline(PackedVector2Array([Vector2(-7, -76), Vector2(0, TAG_TIP_Y), Vector2(7, -76)]), Palette.NAVY, 3.0)
	var font := Palette.get_display_font()
	var label := "P%d" % (seat_index + 1)
	draw_string(font, Vector2(-26, -82), label, HORIZONTAL_ALIGNMENT_CENTER, 52.0, TAG_TEXT_SIZE, txt_col)


func draw_ellipse_approx(center: Vector2, radii: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(20):
		var a := TAU * float(i) / 20.0
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	draw_colored_polygon(pts, col)


func _build_body_polygon(shape_name: String) -> PackedVector2Array:
	match shape_name:
		"cube":
			return PackedVector2Array([Vector2(-40, -42), Vector2(40, -42), Vector2(40, 38), Vector2(-40, 38)])
		"pyramid":
			return PackedVector2Array([Vector2(0, -52), Vector2(48, 38), Vector2(-48, 38)])
		"diamond":
			return PackedVector2Array([Vector2(0, -56), Vector2(36, -6), Vector2(0, 44), Vector2(-36, -6)])
		"star":
			var pts := PackedVector2Array()
			for i in range(10):
				var angle: float = -PI * 0.5 + float(i) * PI / 5.0
				var r: float = 52.0 if i % 2 == 0 else 24.0
				pts.append(Vector2(cos(angle) * r, sin(angle) * r - 4.0))
			return pts
		"hexagon":
			var pts := PackedVector2Array()
			for i in range(6):
				var angle: float = -PI * 0.5 + float(i) * TAU / 6.0
				pts.append(Vector2(cos(angle) * 46.0, sin(angle) * 44.0 - 2.0))
			return pts
		"half_dome":
			var pts := PackedVector2Array()
			for i in range(15):
				var angle: float = PI + float(i) * PI / 14.0
				pts.append(Vector2(cos(angle) * 54.0, sin(angle) * 82.0 + 34.0))
			return pts
		"octagon":
			# Wide squat octagon so Gus reads distinctly from Chip's hexagon
			return PackedVector2Array([
				Vector2(-26, -38), Vector2(26, -38),
				Vector2(50, -16), Vector2(50, 14),
				Vector2(26, 36), Vector2(-26, 36),
				Vector2(-50, 14), Vector2(-50, -16),
			])
		"cylinder":
			return PackedVector2Array([Vector2(-26, -50), Vector2(26, -50), Vector2(26, 44), Vector2(-26, 44)])
		"plus":
			return PackedVector2Array([
				Vector2(-18, -46), Vector2(18, -46), Vector2(18, -18),
				Vector2(46, -18), Vector2(46, 18), Vector2(18, 18),
				Vector2(18, 42), Vector2(-18, 42), Vector2(-18, 18),
				Vector2(-46, 18), Vector2(-46, -18), Vector2(-18, -18),
			])
		"crescent":
			var pts := PackedVector2Array()
			var a_top: float = -0.92
			var a_bot: float = -TAU + 0.92
			for i in range(17):
				var a: float = lerpf(a_top, a_bot, float(i) / 16.0)
				pts.append(Vector2(cos(a) * 46.0, sin(a) * 46.0 - 2.0))
			var tip_x: float = cos(a_top) * 46.0
			var half_h: float = absf(sin(a_top) * 46.0)
			for i in range(1, 10):
				var t: float = lerpf(1.0, -1.0, float(i) / 10.0)
				var x: float = tip_x - (1.0 - t * t) * 28.0
				var y: float = -2.0 + t * half_h
				pts.append(Vector2(x, y))
			return pts
		_:
			return PackedVector2Array([Vector2(-40, -40), Vector2(40, -40), Vector2(40, 40), Vector2(-40, 40)])
