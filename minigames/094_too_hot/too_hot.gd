extends MinigameBase
class_name MinigameTooHot
## #94 Too Hot!
## Spec: docs/games/094_too_hot.md
## Free-for-all (2-8p) Hot Potato chase: bump rivals to pass a sizzling potato whose
## fuse carries across every handoff. Each burst scores +1 for every non-holder so
## fewer scorch marks strictly yields a higher SeatPlate score and rank.

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 45.0
const BURST_COUNT: int = 5
const FUSE_MIN_SEC: float = 5.8
const FUSE_MAX_SEC: float = 8.2
const BURST_HOLD_SEC: float = 1.1

const ARENA_INNER_WIDTH: float = 1520.0
const ARENA_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const COUNTER_WIDTH: float = 210.0
const COUNTER_HEIGHT: float = 110.0
const SPAWN_RING_RADIUS: float = 270.0

const PLAYER_RADIUS: float = 36.0
const PASS_RADIUS: float = 84.0
const RUNNER_SPEED: float = 365.0
const HOLDER_SPEED_MULT: float = 1.14
const DASH_IMPULSE: float = 450.0
const DASH_COOLDOWN: float = 1.05
const PASS_BACK_LOCK_SEC: float = 1.0
const SAFE_BURST_POINTS: int = 1
const FUSE_PULSE_HZ: float = 1.8
const FUSE_WARN_HZ: float = 2.8

var _arena_rect: Rect2 = Rect2(200, 160, ARENA_INNER_WIDTH, ARENA_INNER_HEIGHT)
var _counters: Array[Rect2] = []
var _elapsed: float = 0.0

var _burst_index: int = 0
var _fuse_left: float = 6.5
var _fuse_total: float = 6.5
var _burst_pause: float = 0.0
var _potato_holder: int = -1
var _last_holder: int = -1
var _last_scorched: int = -1
var _pass_back_lock: float = 0.0

var _seat_order: Array[int] = []
var _players: Dictionary = {}
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x0944070
	_elapsed = 0.0
	_burst_index = 0
	_burst_pause = 0.0
	_potato_holder = -1
	_last_holder = -1
	_last_scorched = -1
	_pass_back_lock = 0.0
	_counters.clear()
	_seat_order.clear()
	_players.clear()

	for child in get_children():
		child.queue_free()

	z_index = ArenaController.Z_FLOOR
	_fx = GameFx.new(fx_rng)
	_fx.draw.connect(_draw_fx)
	add_child(_fx)

	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var play: Rect2 = ArenaController.playable_rect(vp, 64.0)
	var origin := Vector2(
		play.position.x + (play.size.x - ARENA_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - ARENA_INNER_HEIGHT) * 0.5
	)
	_arena_rect = Rect2(origin, Vector2(ARENA_INNER_WIDTH, ARENA_INNER_HEIGHT))

	var center: Vector2 = _arena_rect.get_center()
	_counters.append(Rect2(center + Vector2(-280.0 - COUNTER_WIDTH * 0.5, -COUNTER_HEIGHT * 0.5), Vector2(COUNTER_WIDTH, COUNTER_HEIGHT)))
	_counters.append(Rect2(center + Vector2(280.0 - COUNTER_WIDTH * 0.5, -COUNTER_HEIGHT * 0.5), Vector2(COUNTER_WIDTH, COUNTER_HEIGHT)))

	var count: int = maxi(1, active_seats.size())
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var ang: float = TAU * float(i) / float(count) - PI * 0.5
		var spos := center + Vector2(cos(ang) * SPAWN_RING_RADIUS * 1.45, sin(ang) * SPAWN_RING_RADIUS * 0.92)
		spos = _resolve_obstacles(spos)

		var mover := TopdownMover.new()
		mover.move_speed = RUNNER_SPEED
		mover.accel = 2400.0
		mover.friction = 1600.0
		mover.knockback_decay = 8.0

		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96
		rig.z_index = ArenaController.character_z(spos.y)

		_players[sidx] = {
			"seat_index": sidx,
			"is_bot": bool(seat.get("is_bot", false)),
			"pos": spos,
			"facing": Vector2.RIGHT,
			"mover": mover,
			"rig": rig,
			"dash_cd": 0.0,
			"scorches": 0,
		}
		scores[sidx] = 0
		set_seat_score(sidx, 0)

	_start_next_burst()
	queue_redraw()


func _start_next_burst() -> void:
	_burst_index += 1
	_last_holder = -1
	_pass_back_lock = 0.0
	var remaining_bursts: int = maxi(1, BURST_COUNT - _burst_index + 1)
	var time_budget: float = maxf(3.0, (ROUND_DURATION - _elapsed - float(remaining_bursts) * BURST_HOLD_SEC - 0.5) / float(remaining_bursts))
	var raw_fuse: float = rng.randf_range(FUSE_MIN_SEC, FUSE_MAX_SEC)
	_fuse_total = clampf(raw_fuse, 3.5, minf(FUSE_MAX_SEC, maxf(4.2, time_budget)))
	_fuse_left = _fuse_total

	if _seat_order.is_empty():
		_potato_holder = -1
		return
	var pool: Array[int] = []
	for sidx in _seat_order:
		if sidx != _last_scorched:
			pool.append(sidx)
	if pool.is_empty():
		pool = _seat_order.duplicate()
	_potato_holder = pool[rng.randi_range(0, pool.size() - 1)]


func _on_minigame_start() -> void:
	_elapsed = 0.0
	for sidx in _seat_order:
		if _players.has(sidx):
			(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))
	queue_redraw()


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_pass_back_lock = maxf(0.0, _pass_back_lock - delta)
	_fx.step(delta)

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		p["dash_cd"] = maxf(0.0, float(p["dash_cd"]) - delta)
		var is_holder: bool = (_burst_pause <= 0.0 and sidx == _potato_holder)

		var move_in := Vector2.ZERO
		var want_dash := false
		if bool(p["is_bot"]):
			var bot_out: Dictionary = _bot_decide(p, is_holder)
			var filtered: Dictionary = bot_play(sidx, bot_out)
			move_in = filtered.get("move", Vector2.ZERO)
			want_dash = bool(filtered.get("dash", false))
		else:
			move_in = get_seat_move_vector(sidx)
			want_dash = is_seat_just_pressed(sidx, "confirm")

		if move_in.length() > 0.15:
			p["facing"] = move_in.normalized()

		var mover: TopdownMover = p["mover"]
		var rig: CharacterRig = p["rig"]
		mover.move_speed = RUNNER_SPEED * (HOLDER_SPEED_MULT if is_holder else 1.0)
		if want_dash and _burst_pause <= 0.0 and float(p["dash_cd"]) <= 0.0:
			var ddir: Vector2 = move_in.normalized() if move_in.length() > 0.15 else (p["facing"] as Vector2)
			mover.apply_impulse(ddir * DASH_IMPULSE)
			p["dash_cd"] = DASH_COOLDOWN
			stats[sidx]["presses"] += 1
			rig.trigger_squash(Vector2(1.2, 0.84))

		var step_v: Vector2 = mover.step(move_in, delta)
		p["pos"] = _resolve_obstacles((p["pos"] as Vector2) + step_v)

	# Soft player-player separation.
	for i in range(_seat_order.size()):
		var si: int = _seat_order[i]
		if not _players.has(si):
			continue
		for j in range(i + 1, _seat_order.size()):
			var sj: int = _seat_order[j]
			if not _players.has(sj):
				continue
			var pi: Dictionary = _players[si]
			var pj: Dictionary = _players[sj]
			var diff: Vector2 = (pj["pos"] as Vector2) - (pi["pos"] as Vector2)
			var dist: float = diff.length()
			var min_d: float = PLAYER_RADIUS * 1.85
			if dist > 0.001 and dist < min_d:
				var push: Vector2 = (diff / dist) * (min_d - dist) * 0.5
				pi["pos"] = _resolve_obstacles((pi["pos"] as Vector2) - push)
				pj["pos"] = _resolve_obstacles((pj["pos"] as Vector2) + push)

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		var rig: CharacterRig = p["rig"]
		rig.position = (p["pos"] as Vector2) + _fx.shake_offset
		rig.z_index = ArenaController.character_z((p["pos"] as Vector2).y)

	if _burst_pause > 0.0:
		_burst_pause = maxf(0.0, _burst_pause - delta)
		if _burst_pause <= 0.0:
			if _burst_index >= BURST_COUNT:
				finish_with_current_scores()
				return
			_start_next_burst()
	else:
		if _players.has(_potato_holder):
			var holder: Dictionary = _players[_potato_holder]
			var hpos: Vector2 = holder["pos"]
			var best_target: int = -1
			var best_d: float = PASS_RADIUS
			for sidx in _seat_order:
				if sidx == _potato_holder or not _players.has(sidx):
					continue
				if sidx == _last_holder and _pass_back_lock > 0.0:
					continue
				var d: float = hpos.distance_to(_players[sidx]["pos"])
				if d <= best_d:
					best_d = d
					best_target = sidx
			if best_target >= 0:
				var old_h: int = _potato_holder
				_potato_holder = best_target
				_last_holder = old_h
				_pass_back_lock = PASS_BACK_LOCK_SEC
				var target: Dictionary = _players[best_target]
				var away: Vector2 = ((target["pos"] as Vector2) - hpos).normalized()
				if away.length_squared() < 0.2:
					away = Vector2.RIGHT
				var hm: TopdownMover = holder["mover"]
				var tm: TopdownMover = target["mover"]
				hm.apply_impulse(-away * 260.0)
				tm.apply_impulse(away * 260.0)
				var trig: CharacterRig = target["rig"]
				trig.trigger_squash(Vector2(1.24, 0.78))
				_fx.ring(target["pos"], 52.0, Palette.MUSTARD, 0.3)
				_fx.callout((target["pos"] as Vector2) + Vector2(0, -40), "HOT!", Palette.RED, 0.65, true)

		_fuse_left -= delta
		if _fuse_left <= 0.0:
			_trigger_burst()

	queue_redraw()


func _on_minigame_time_up() -> void:
	finish_with_current_scores()


func _trigger_burst() -> void:
	_burst_pause = BURST_HOLD_SEC
	_last_scorched = _potato_holder
	if _players.has(_potato_holder):
		var h: Dictionary = _players[_potato_holder]
		h["scorches"] = int(h["scorches"]) + 1
		var hrig: CharacterRig = h["rig"]
		hrig.trigger_squash(Vector2(1.36, 0.66))
		_fx.ring(h["pos"], 98.0, Palette.RED, 0.5)
		_fx.ring(h["pos"], 68.0, Palette.MUSTARD, 0.42)
		_fx.callout((h["pos"] as Vector2) + Vector2(0, -48), "POP! SCORCHED!", Palette.RED, 1.0, true)
		_fx.shake(0.28, 11.0)

	for sidx in _seat_order:
		if sidx == _potato_holder:
			continue
		scores[sidx] = int(scores.get(sidx, 0)) + SAFE_BURST_POINTS
		set_seat_score(sidx, int(scores[sidx]))


func _resolve_obstacles(pos: Vector2) -> Vector2:
	var out := Vector2(
		clampf(pos.x, _arena_rect.position.x + PLAYER_RADIUS, _arena_rect.end.x - PLAYER_RADIUS),
		clampf(pos.y, _arena_rect.position.y + PLAYER_RADIUS, _arena_rect.end.y - PLAYER_RADIUS)
	)
	for rect in _counters:
		var closest := Vector2(
			clampf(out.x, rect.position.x, rect.end.x),
			clampf(out.y, rect.position.y, rect.end.y)
		)
		var diff: Vector2 = out - closest
		var d2: float = diff.length_squared()
		if d2 < PLAYER_RADIUS * PLAYER_RADIUS:
			var d: float = sqrt(d2)
			if d > 0.001:
				out = closest + (diff / d) * PLAYER_RADIUS
			else:
				out.y = rect.position.y - PLAYER_RADIUS
	out.x = clampf(out.x, _arena_rect.position.x + PLAYER_RADIUS, _arena_rect.end.x - PLAYER_RADIUS)
	out.y = clampf(out.y, _arena_rect.position.y + PLAYER_RADIUS, _arena_rect.end.y - PLAYER_RADIUS)
	return out


func _bot_decide(p: Dictionary, is_holder: bool) -> Dictionary:
	var pos: Vector2 = p["pos"]
	var skill: float = float(BOT_SKILL.get(bot_level, 0.8))

	if is_holder:
		var best_pos: Vector2 = _arena_rect.get_center()
		var best_d: float = INF
		for other in _seat_order:
			if other == int(p["seat_index"]) or not _players.has(other):
				continue
			if other == _last_holder and _pass_back_lock > 0.0:
				continue
			var d: float = pos.distance_to(_players[other]["pos"])
			if d < best_d:
				best_d = d
				best_pos = _players[other]["pos"]
		var to_t: Vector2 = (best_pos - pos).normalized() if best_d < INF else Vector2.ZERO
		var dash: bool = float(p["dash_cd"]) <= 0.0 and best_d < 210.0 and rng.randf() < (0.06 + 0.09 * skill)
		return {"move": to_t, "dash": dash}

	if not _players.has(_potato_holder):
		return {"move": Vector2.ZERO, "dash": false}
	var hpos: Vector2 = _players[_potato_holder]["pos"]
	var away: Vector2 = pos - hpos
	var dist_h: float = away.length()
	var dir: Vector2 = away / maxf(dist_h, 1.0)
	var to_center: Vector2 = (_arena_rect.get_center() - pos).normalized()
	if pos.x < _arena_rect.position.x + 120.0 or pos.x > _arena_rect.end.x - 120.0 or pos.y < _arena_rect.position.y + 110.0 or pos.y > _arena_rect.end.y - 110.0:
		dir = (dir + to_center * 0.75).normalized()
	var dash_away: bool = float(p["dash_cd"]) <= 0.0 and dist_h < 185.0 and rng.randf() < (0.06 + 0.08 * skill)
	return {"move": dir, "dash": dash_away}


func _on_seat_leaving(seat_index: int) -> void:
	var old_pos: Vector2 = (_players[seat_index]["pos"] as Vector2) if _players.has(seat_index) else _arena_rect.get_center()
	if seat_index == _last_holder:
		_last_holder = -1
		_pass_back_lock = 0.0
	if seat_index == _potato_holder:
		var best_s: int = -1
		var best_d: float = INF
		for sidx in _seat_order:
			if sidx == seat_index or not _players.has(sidx):
				continue
			var d: float = old_pos.distance_to(_players[sidx]["pos"])
			if d < best_d:
				best_d = d
				best_s = sidx
		_potato_holder = best_s
		_last_holder = -1
		_pass_back_lock = 0.0


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var arena := Rect2(_arena_rect.position + _fx.shake_offset, _arena_rect.size)
	draw_rect(arena.grow(WALL_PAD), Palette.NAVY)
	draw_rect(arena, Palette.PAPER)

	var tile: float = 80.0
	var cols: int = int(ceil(ARENA_INNER_WIDTH / tile))
	var rows: int = int(ceil(ARENA_INNER_HEIGHT / tile))
	for r in range(rows):
		for c in range(cols):
			if (r + c) % 2 == 0:
				continue
			var trect := Rect2(arena.position.x + float(c) * tile, arena.position.y + float(r) * tile, tile, tile).intersection(arena)
			draw_rect(trect, Color(Palette.NAVY, 0.05))

	for rect in _counters:
		var cr := Rect2(rect.position + _fx.shake_offset, rect.size)
		draw_rect(Rect2(cr.position + Vector2(6, 8), cr.size), Color(Palette.NAVY, 0.22))
		draw_rect(cr, Palette.DARK_TEAL)
		draw_rect(cr, Palette.NAVY, false, 4.0)
		draw_rect(cr.grow(-14.0), Color(Palette.PAPER, 0.22), false, 2.0)

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
		var sc: int = int(p["scorches"])
		for k in range(sc):
			var px: float = pos.x - float(sc - 1) * 9.0 + float(k) * 18.0
			draw_circle(Vector2(px, pos.y + 34.0), 6.0, Palette.NAVY)
			draw_circle(Vector2(px, pos.y + 34.0), 3.0, Palette.RED)

	if _burst_pause <= 0.0 and _players.has(_potato_holder):
		var hpos: Vector2 = (_players[_potato_holder]["pos"] as Vector2) + _fx.shake_offset
		var warn: bool = _fuse_left <= 2.2
		var hz: float = flash_hz(FUSE_WARN_HZ) if warn else flash_hz(FUSE_PULSE_HZ)
		var pulse: float = 0.5 + 0.5 * sin(_elapsed * TAU * hz)
		var r: float = lerpf(PLAYER_RADIUS + 8.0, PLAYER_RADIUS + 22.0, pulse)
		draw_circle(hpos, r, Color(Palette.RED, lerpf(0.16, 0.34, pulse)))
		draw_arc(hpos, r, 0.0, TAU, 36, Palette.RED if warn else Palette.MUSTARD, 5.0)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	var badge := Rect2(_arena_rect.position.x + _fx.shake_offset.x + 18.0, _arena_rect.position.y + _fx.shake_offset.y - 52.0, 210.0, 38.0)
	_fx.draw_rect(badge, Palette.PAPER)
	_fx.draw_rect(badge, Palette.NAVY, false, 3.0)
	_fx.draw_string(font, Vector2(badge.position.x + 18.0, badge.position.y + 28.0), "BURST %d / %d" % [mini(_burst_index, BURST_COUNT), BURST_COUNT], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.RED)

	if _burst_pause <= 0.0 and _players.has(_potato_holder):
		var h: Dictionary = _players[_potato_holder]
		var hrig: CharacterRig = h["rig"]
		var warn: bool = _fuse_left <= 2.2
		var hz: float = flash_hz(FUSE_WARN_HZ) if warn else flash_hz(FUSE_PULSE_HZ)
		var pulse: float = 0.5 + 0.5 * sin(_elapsed * TAU * hz)
		var pcenter := Vector2(hrig.position.x, hrig.position.y + hrig.get_tag_top() - 28.0)
		var pr: float = lerpf(18.0, 23.0, pulse)
		_fx.draw_circle(pcenter, pr, Palette.RED if warn else Palette.MUSTARD)
		_fx.draw_arc(pcenter, pr, 0.0, TAU, 24, Palette.NAVY, 3.0)
		_fx.draw_line(pcenter + Vector2(6, -pr + 2), pcenter + Vector2(14, -pr - 10), Palette.NAVY, 3.0)
		_fx.draw_circle(pcenter + Vector2(15, -pr - 11), lerpf(4.0, 7.0, pulse), Palette.MUSTARD if warn else Palette.RED)
