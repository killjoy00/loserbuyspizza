class_name ArenaController
extends RefCounted
## Shared arena layout helpers and canonical non-overlapping z_index bands
## (see docs/games/_SHARED_RULES.md).

const HUD_TOP_MARGIN: float = 110.0
const HUD_BOTTOM_MARGIN: float = 150.0

const Z_FLOOR: int = 0
const Z_FALLEN: int = 10
const Z_CHARACTER_MIN: int = 100
const Z_CHARACTER_MAX: int = 299
const Z_FOREGROUND: int = 300
const Z_AIRBORNE: int = 400
const Z_EFFECTS: int = 500


static func character_z(world_y: float) -> int:
	return clampi(Z_CHARACTER_MIN + int(world_y * 0.18), Z_CHARACTER_MIN, Z_CHARACTER_MAX)


static func playable_rect(viewport_size: Vector2, side_margin: float = 96.0) -> Rect2:
	var pos := Vector2(side_margin, HUD_TOP_MARGIN)
	var sz := Vector2(
		maxf(320.0, viewport_size.x - side_margin * 2.0),
		maxf(240.0, viewport_size.y - HUD_TOP_MARGIN - HUD_BOTTOM_MARGIN)
	)
	return Rect2(pos, sz)


static func ring_spawns(center: Vector2, radius: float, count: int) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	if count <= 0:
		return pts
	for i in range(count):
		var angle: float = -PI * 0.5 + (TAU * float(i) / float(count))
		pts.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return pts


static func grid_spawns(bounds: Rect2, count: int) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	if count <= 0:
		return pts
	var cols: int = mini(4, count)
	var rows: int = int(ceil(float(count) / float(cols)))
	for i in range(count):
		var c: int = i % cols
		var r: int = int(i / cols)
		var x: float = bounds.position.x + bounds.size.x * (float(c) + 0.5) / float(cols)
		var y: float = bounds.position.y + bounds.size.y * (float(r) + 0.5) / float(rows)
		pts.append(Vector2(x, y))
	return pts


static func clamp_to_arena(pos: Vector2, viewport_size: Vector2, pad: float = 70.0) -> Vector2:
	var r := playable_rect(viewport_size, 0.0).grow(-pad)
	return Vector2(
		clampf(pos.x, r.position.x, r.position.x + r.size.x),
		clampf(pos.y, r.position.y, r.position.y + r.size.y)
	)
