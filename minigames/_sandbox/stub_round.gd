extends MinigameBase
## Playable fallback stub used when launching any of the 93 games whose scene is not built yet.
## Lets you test the full match loop (Title -> Join -> Select -> Gameplay -> Standings -> Finale),
## 10-foot TV sprite scaling (>= 12% viewport height), and controller routing immediately.

var _actors: Dictionary = {}
var _movers: Dictionary = {}
var _target_pos: Vector2 = Vector2.ZERO
var _rng := RandomNumberGenerator.new()


func _on_minigame_setup() -> void:
	_rng.randomize()
	var arena := ArenaController.playable_rect(get_viewport_rect().size)
	_target_pos = arena.get_center()
	var spawns := ArenaController.ring_spawns(arena.get_center(), minf(arena.size.x, arena.size.y) * 0.32, active_seats.size())
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var seat_idx: int = int(seat["seat_index"])
		_actors[seat_idx] = spawn_character_rig(seat, spawns[i])
		_movers[seat_idx] = TopdownMover.new()
	queue_redraw()


func _on_minigame_start() -> void:
	_pick_new_target()


func _on_minigame_tick(delta: float) -> void:
	for seat in active_seats:
		var seat_idx: int = int(seat["seat_index"])
		var rig: CharacterRig = _actors.get(seat_idx)
		var mover: TopdownMover = _movers.get(seat_idx)
		if rig == null or mover == null:
			continue

		var move_vec := get_seat_move_vector(seat_idx)
		if bool(seat.get("is_bot", false)):
			var to_target: Vector2 = (_target_pos - rig.position).normalized()
			move_vec = (to_target * 0.75 + move_vec * 0.25).normalized()

		rig.position += mover.step(move_vec, delta)
		rig.position = ArenaController.clamp_to_arena(rig.position, get_viewport_rect().size, 110.0)

		if rig.position.distance_to(_target_pos) < 74.0:
			add_seat_score(seat_idx, 1)
			rig.trigger_squash(Vector2(1.26, 0.78))
			_pick_new_target()
		elif is_seat_action_just_pressed(seat_idx):
			mover.apply_impulse(move_vec.normalized() * 480.0 if move_vec.length() > 0.1 else Vector2.ZERO)
			rig.trigger_squash(Vector2(0.84, 1.2))

	queue_redraw()


func _draw() -> void:
	var vp := get_viewport_rect().size
	var arena := ArenaController.playable_rect(vp, 92.0)

	# Flat screen-printed arena floor (paper top, dark teal border, crisp navy contour)
	draw_rect(arena.grow(14.0), Palette.DARK_TEAL, true)
	draw_rect(arena.grow(14.0), Palette.NAVY, false, 6.0)
	draw_rect(arena, Palette.PAPER, true)
	draw_rect(arena, Palette.NAVY, false, 5.0)

	# Subtle grid lines matching the Blast Grid reference feel
	var cols: int = 8
	var rows: int = 4
	var grid_color := Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.14)
	for c in range(1, cols):
		var x: float = arena.position.x + arena.size.x * float(c) / float(cols)
		draw_line(Vector2(x, arena.position.y), Vector2(x, arena.position.y + arena.size.y), grid_color, 2.0)
	for r in range(1, rows):
		var y: float = arena.position.y + arena.size.y * float(r) / float(rows)
		draw_line(Vector2(arena.position.x, y), Vector2(arena.position.x + arena.size.x, y), grid_color, 2.0)

	# Prototype target ring
	draw_circle(_target_pos, 46.0, Palette.RED)
	draw_circle(_target_pos, 30.0, Palette.MUSTARD)
	draw_circle(_target_pos, 14.0, Palette.PAPER)
	draw_arc(_target_pos, 46.0, 0.0, TAU, 32, Palette.NAVY, 5.0)

	# Watermark note showing which of the 93 games is being prototyped
	if meta:
		var font: Font = Palette.get_display_font()
		var badge: String = "STUB SANDBOX · #%d %s (%s · %s)" % [meta.catalog_idx, meta.title.to_upper(), meta.format, meta.genre]
		draw_string(font, Vector2(arena.position.x + 18.0, arena.position.y + 34.0), badge, HORIZONTAL_ALIGNMENT_LEFT, arena.size.x - 36.0, 24, Color(Palette.DARK_TEAL.r, Palette.DARK_TEAL.g, Palette.DARK_TEAL.b, 0.85))
		draw_string(font, Vector2(arena.position.x + 18.0, arena.position.y + arena.size.y - 16.0), "RULE: " + meta.rule, HORIZONTAL_ALIGNMENT_LEFT, arena.size.x - 36.0, 20, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.72))


func _pick_new_target() -> void:
	var arena := ArenaController.playable_rect(get_viewport_rect().size, 150.0)
	_target_pos = Vector2(
		_rng.randf_range(arena.position.x + 60.0, arena.position.x + arena.size.x - 60.0),
		_rng.randf_range(arena.position.y + 60.0, arena.position.y + arena.size.y - 60.0)
	)
	queue_redraw()
