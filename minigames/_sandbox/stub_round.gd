extends MinigameBase
## Playable fallback stub used when launching any game whose scene is not built yet.
## Lets you test the full match loop (Title -> Join -> Select -> Gameplay -> Standings -> Finale),
## 10-foot TV sprite scaling (>= 12% viewport height), and controller routing immediately.

var _rigs: Dictionary = {}
var _movers: Dictionary = {}
var _target_pos: Vector2 = Vector2.ZERO
var _arena_rect: Rect2 = Rect2(92, 92, 1736, 896)


func _on_minigame_setup() -> void:
	z_index = ArenaController.Z_FLOOR
	_rigs.clear()
	_movers.clear()
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	_arena_rect = ArenaController.playable_rect(vp, 92.0)
	_target_pos = _arena_rect.get_center()
	var spawns := ArenaController.ring_spawns(_arena_rect.get_center(), minf(_arena_rect.size.x, _arena_rect.size.y) * 0.32, active_seats.size())
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var seat_idx: int = int(seat["seat_index"])
		var rig: CharacterRig = spawn_character_rig(seat, spawns[i])
		rig.z_index = ArenaController.character_z(rig.position.y)
		_rigs[seat_idx] = rig
		_movers[seat_idx] = TopdownMover.new()
	queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	_movers.erase(seat_index)


func _on_minigame_start() -> void:
	_pick_new_target()


func _on_minigame_tick(delta: float) -> void:
	var pad: float = 36.0
	for seat in active_seats:
		var seat_idx: int = int(seat["seat_index"])
		var rig: CharacterRig = _rigs.get(seat_idx)
		var mover: TopdownMover = _movers.get(seat_idx)
		if rig == null or mover == null:
			continue

		var move_vec: Vector2
		var want_action: bool
		if bool(seat.get("is_bot", false)):
			var to_target: Vector2 = _target_pos - rig.position
			var bot_move: Vector2 = to_target.normalized() if to_target.length() > 10.0 else Vector2.ZERO
			var bot_inp: Dictionary = bot_play(seat_idx, {"move": bot_move, "action": to_target.length() > 180.0 and to_target.length() < 320.0})
			move_vec = bot_inp["move"]
			want_action = bool(bot_inp["action"])
		else:
			move_vec = get_seat_move_vector(seat_idx)
			want_action = is_seat_action_just_pressed(seat_idx)

		rig.position += mover.step(move_vec, delta)
		rig.position = Vector2(
			clampf(rig.position.x, _arena_rect.position.x + pad, _arena_rect.end.x - pad),
			clampf(rig.position.y, _arena_rect.position.y + pad, _arena_rect.end.y - pad)
		)
		rig.z_index = ArenaController.character_z(rig.position.y)

		if rig.position.distance_to(_target_pos) < 74.0:
			add_seat_score(seat_idx, 1)
			rig.trigger_squash(Vector2(1.26, 0.78))
			_pick_new_target()
		elif want_action:
			mover.apply_impulse(move_vec.normalized() * 480.0 if move_vec.length() > 0.1 else Vector2.ZERO)
			rig.trigger_squash(Vector2(0.84, 1.2))

	queue_redraw()


func _draw() -> void:
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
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

	# Watermark note showing which game is being prototyped
	if meta:
		var font: Font = Palette.get_display_font()
		var badge: String = "STUB SANDBOX · #%d %s (%s · %s)" % [meta.catalog_idx, meta.title.to_upper(), meta.format, meta.genre]
		draw_string(font, Vector2(arena.position.x + 18.0, arena.position.y + 34.0), badge, HORIZONTAL_ALIGNMENT_LEFT, arena.size.x - 36.0, 24, Color(Palette.DARK_TEAL.r, Palette.DARK_TEAL.g, Palette.DARK_TEAL.b, 0.85))
		draw_string(font, Vector2(arena.position.x + 18.0, arena.position.y + arena.size.y - 16.0), "RULE: " + meta.rule, HORIZONTAL_ALIGNMENT_LEFT, arena.size.x - 36.0, 20, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.72))


func _pick_new_target() -> void:
	var pad: float = 80.0
	_target_pos = Vector2(
		rng.randf_range(_arena_rect.position.x + pad, _arena_rect.end.x - pad),
		rng.randf_range(_arena_rect.position.y + pad, _arena_rect.end.y - pad)
	)
	queue_redraw()
