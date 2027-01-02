extends MinigameBase
class_name MinigameOpenSeason
## #92 Open Season!
## Spec: docs/games/092_open_season.md
## One vs. the rest (3-8p) rotating Juggernaut chase: the oversized Hunter charges fast
## with wide turning inertia to tag Runners, while Runners flank behind cover pillars
## to ambush the Hunter's rear arc and steal the role.

const MIN_PLAYERS: int = 3
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 75.0
const FRENZY_SEC: float = 15.0
const MAIN_HUNT_DURATION: float = ROUND_DURATION - FRENZY_SEC

const ARENA_INNER_WIDTH: float = 1520.0
const ARENA_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const PILLAR_SIZE: float = 112.0
const SPAWN_RING_RADIUS: float = 300.0

const HUNTER_RADIUS: float = 44.0
const RUNNER_RADIUS: float = 34.0
const HUNTER_SCALE: float = 1.14
const HUNTER_SPEED: float = 435.0
const HUNTER_TURN_RATE: float = 3.2
const RUNNER_SPEED: float = 360.0
const FRENZY_SPEED_MULT: float = 1.10

const HUNTER_LUNGE_IMPULSE: float = 420.0
const HUNTER_LUNGE_CD: float = 1.5
const RUNNER_DASH_IMPULSE: float = 460.0
const RUNNER_DASH_CD: float = 1.15

const AMBUSH_DOT_MAX: float = -0.35
const HANDOFF_SHIELD_SEC: float = 1.6
const RUNNER_SHIELD_SEC: float = 1.5
const STUN_DURATION: float = 1.0

const TAG_POINTS: int = 1
const FINAL_TAG_POINTS: int = 2
const AMBUSH_POINTS: int = 1

var _arena_rect: Rect2 = Rect2(200, 160, ARENA_INNER_WIDTH, ARENA_INNER_HEIGHT)
var _pillars: Array[Rect2] = []
var _elapsed: float = 0.0
var _frenzy_announced: bool = false
var _started: bool = false

var _hunter_seat: int = -1
var _handoff_shield: float = 0.0

var _seat_order: Array[int] = []
var _players: Dictionary = {}
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x0924097
	_elapsed = 0.0
	_frenzy_announced = false
	_started = false
	_hunter_seat = -1
	_handoff_shield = HANDOFF_SHIELD_SEC
	_pillars.clear()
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
	var offsets: Array[Vector2] = [
		Vector2(-360.0, -175.0),
		Vector2(360.0, -175.0),
		Vector2(-360.0, 175.0),
		Vector2(360.0, 175.0),
	]
	for off in offsets:
		_pillars.append(Rect2(center + off - Vector2(PILLAR_SIZE * 0.5, PILLAR_SIZE * 0.5), Vector2(PILLAR_SIZE, PILLAR_SIZE)))

	for seat in active_seats:
		_seat_order.append(int(seat["seat_index"]))
	if not _seat_order.is_empty():
		_hunter_seat = _seat_order[rng.randi_range(0, _seat_order.size() - 1)]

	var runner_count: int = maxi(1, _seat_order.size() - 1)
	var runner_idx: int = 0
	for seat in active_seats:
		var sidx: int = int(seat["seat_index"])
		var is_hunter: bool = (sidx == _hunter_seat)
		var spos: Vector2 = center
		if not is_hunter:
			var ang: float = TAU * float(runner_idx) / float(runner_count)
			runner_idx += 1
			spos = center + Vector2(cos(ang) * SPAWN_RING_RADIUS * 1.45, sin(ang) * SPAWN_RING_RADIUS * 0.88)
			spos = _resolve_obstacles(spos, RUNNER_RADIUS)

		var mover := TopdownMover.new()
		mover.move_speed = RUNNER_SPEED
		mover.accel = 2400.0
		mover.friction = 1600.0
		mover.knockback_decay = 7.5

		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = HUNTER_SCALE if is_hunter else 0.96
		rig.z_index = ArenaController.character_z(spos.y)

		_players[sidx] = {
			"seat_index": sidx,
			"is_bot": bool(seat.get("is_bot", false)),
			"pos": spos,
			"heading": Vector2.RIGHT,
			"mover": mover,
			"rig": rig,
			"dash_cd": 0.0,
			"shield": 0.0 if is_hunter else RUNNER_SHIELD_SEC,
			"stun": 0.0,
		}
		scores[sidx] = 0
		set_seat_score(sidx, 0)

	queue_redraw()


func _on_minigame_start() -> void:
	_elapsed = 0.0
	_started = true
	_frenzy_announced = false
	for sidx in _seat_order:
		if _players.has(sidx):
			(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))
	queue_redraw()


func _is_frenzy() -> bool:
	return _elapsed >= MAIN_HUNT_DURATION


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_handoff_shield = maxf(0.0, _handoff_shield - delta)
	_fx.step(delta)

	if _is_frenzy() and not _frenzy_announced:
		_frenzy_announced = true
		_fx.callout(_arena_rect.get_center(), "FRENZY! x2 TAGS", Palette.RED, 1.3, true)

	if not _players.has(_hunter_seat) and not _seat_order.is_empty():
		_assign_hunter(_seat_order[0], false)

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		p["dash_cd"] = maxf(0.0, float(p["dash_cd"]) - delta)
		p["shield"] = maxf(0.0, float(p["shield"]) - delta)
		p["stun"] = maxf(0.0, float(p["stun"]) - delta)

		var is_hunter: bool = (sidx == _hunter_seat)
		var mover: TopdownMover = p["mover"]
		var rig: CharacterRig = p["rig"]

		var move_in := Vector2.ZERO
		var want_action := false
		if float(p["stun"]) <= 0.0:
			if bool(p["is_bot"]):
				var bot_out: Dictionary = _bot_decide(p, is_hunter)
				var filtered: Dictionary = bot_play(sidx, bot_out)
				move_in = filtered.get("move", Vector2.ZERO)
				want_action = bool(filtered.get("action", false))
			else:
				move_in = get_seat_move_vector(sidx)
				want_action = is_seat_just_pressed(sidx, "confirm")

		if is_hunter:
			var heading: Vector2 = p["heading"]
			if move_in.length() > 0.15:
				var cur_ang: float = heading.angle()
				var target_ang: float = move_in.angle()
				var diff_ang: float = wrapf(target_ang - cur_ang, -PI, PI)
				var step_ang: float = clampf(diff_ang, -HUNTER_TURN_RATE * delta, HUNTER_TURN_RATE * delta)
				heading = Vector2.from_angle(cur_ang + step_ang)
				p["heading"] = heading

			var hspeed: float = HUNTER_SPEED * (FRENZY_SPEED_MULT if _is_frenzy() else 1.0)
			mover.move_speed = hspeed
			var steer_vec: Vector2 = heading * clampf(move_in.length(), 0.25, 1.0) if float(p["stun"]) <= 0.0 else Vector2.ZERO
			if want_action and float(p["dash_cd"]) <= 0.0:
				mover.apply_impulse(heading * HUNTER_LUNGE_IMPULSE)
				p["dash_cd"] = HUNTER_LUNGE_CD
				stats[sidx]["presses"] += 1
				rig.trigger_squash(Vector2(1.24, 0.8))
			var step_h: Vector2 = mover.step(steer_vec, delta)
			p["pos"] = _resolve_obstacles((p["pos"] as Vector2) + step_h, HUNTER_RADIUS)
		else:
			mover.move_speed = RUNNER_SPEED
			if move_in.length() > 0.15:
				p["heading"] = move_in.normalized()
			if want_action and float(p["dash_cd"]) <= 0.0:
				var ddir: Vector2 = move_in.normalized() if move_in.length() > 0.15 else (p["heading"] as Vector2)
				mover.apply_impulse(ddir * RUNNER_DASH_IMPULSE)
				p["dash_cd"] = RUNNER_DASH_CD
				stats[sidx]["presses"] += 1
				rig.trigger_squash(Vector2(1.18, 0.84))
			var step_r: Vector2 = mover.step(move_in if float(p["stun"]) <= 0.0 else Vector2.ZERO, delta)
			p["pos"] = _resolve_obstacles((p["pos"] as Vector2) + step_r, RUNNER_RADIUS)

	# Soft separation among Runners.
	for i in range(_seat_order.size()):
		var si: int = _seat_order[i]
		if si == _hunter_seat or not _players.has(si):
			continue
		for j in range(i + 1, _seat_order.size()):
			var sj: int = _seat_order[j]
			if sj == _hunter_seat or not _players.has(sj):
				continue
			var pi: Dictionary = _players[si]
			var pj: Dictionary = _players[sj]
			var diff: Vector2 = (pj["pos"] as Vector2) - (pi["pos"] as Vector2)
			var dist: float = diff.length()
			var min_d: float = RUNNER_RADIUS * 1.9
			if dist > 0.001 and dist < min_d:
				var push: Vector2 = (diff / dist) * (min_d - dist) * 0.5
				pi["pos"] = _resolve_obstacles((pi["pos"] as Vector2) - push, RUNNER_RADIUS)
				pj["pos"] = _resolve_obstacles((pj["pos"] as Vector2) + push, RUNNER_RADIUS)

	# Check Hunter vs Runner collisions (rear ambush vs front/side tag).
	if _players.has(_hunter_seat):
		var hunter: Dictionary = _players[_hunter_seat]
		var hpos: Vector2 = hunter["pos"]
		var hhead: Vector2 = hunter["heading"]
		var ambush_candidates: Array[Dictionary] = []

		for sidx in _seat_order:
			if sidx == _hunter_seat or not _players.has(sidx):
				continue
			var runner: Dictionary = _players[sidx]
			var rpos: Vector2 = runner["pos"]
			var diff: Vector2 = rpos - hpos
			var dist: float = diff.length()
			if dist > HUNTER_RADIUS + RUNNER_RADIUS:
				continue
			var to_r: Vector2 = diff / maxf(dist, 0.001)
			var dot: float = hhead.dot(to_r)

			if dot <= AMBUSH_DOT_MAX and _handoff_shield <= 0.0 and float(runner["stun"]) <= 0.0:
				ambush_candidates.append({"seat": sidx, "dot": dot})
			elif float(runner["shield"]) <= 0.0:
				var pts: int = FINAL_TAG_POINTS if _is_frenzy() else TAG_POINTS
				scores[_hunter_seat] = int(scores.get(_hunter_seat, 0)) + pts
				set_seat_score(_hunter_seat, int(scores[_hunter_seat]))
				runner["shield"] = RUNNER_SHIELD_SEC
				var rmover: TopdownMover = runner["mover"]
				rmover.apply_impulse(to_r * 460.0)
				var rrig: CharacterRig = runner["rig"]
				rrig.trigger_squash(Vector2(1.26, 0.76))
				_fx.ring(rpos, 58.0, Palette.RED, 0.35)
				_fx.callout(rpos + Vector2(0, -34), "TAG! +%d" % pts, Palette.RED, 0.85, true)
				_fx.shake(0.18, 7.0)

		if not ambush_candidates.is_empty():
			var best_seat: int = int(ambush_candidates[0]["seat"])
			var best_dot: float = float(ambush_candidates[0]["dot"])
			for cand in ambush_candidates:
				var cd: float = float(cand["dot"])
				if cd < best_dot - 0.02 or (absf(cd - best_dot) <= 0.02 and rng.randf() < 0.5):
					best_dot = cd
					best_seat = int(cand["seat"])

			var old_hunter: int = _hunter_seat
			scores[best_seat] = int(scores.get(best_seat, 0)) + AMBUSH_POINTS
			set_seat_score(best_seat, int(scores[best_seat]))
			_assign_hunter(best_seat, true)
			if _players.has(old_hunter):
				var oh: Dictionary = _players[old_hunter]
				oh["stun"] = STUN_DURATION
				oh["shield"] = RUNNER_SHIELD_SEC
				var omover: TopdownMover = oh["mover"]
				omover.apply_impulse(hhead * 360.0)
				var orig: CharacterRig = oh["rig"]
				orig.trigger_squash(Vector2(1.3, 0.7))

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		var rig: CharacterRig = p["rig"]
		rig.position = (p["pos"] as Vector2) + _fx.shake_offset
		rig.z_index = ArenaController.character_z((p["pos"] as Vector2).y)
		if float(p["stun"]) > 0.0:
			rig.modulate = Color(1.0, 0.72, 0.72, 0.85)
		elif sidx != _hunter_seat and float(p["shield"]) > 0.0:
			rig.modulate = Color(1.0, 1.0, 1.0, 0.65 if int(floor(_elapsed * 10.0)) % 2 == 0 else 1.0)
		else:
			rig.modulate = Color.WHITE

	queue_redraw()


func _on_minigame_time_up() -> void:
	finish_with_current_scores()


func _assign_hunter(new_seat: int, announce: bool) -> void:
	if _players.has(_hunter_seat):
		var old_rig: CharacterRig = _players[_hunter_seat]["rig"]
		old_rig.visual_scale = 0.96
	_hunter_seat = new_seat
	_handoff_shield = HANDOFF_SHIELD_SEC
	if _players.has(new_seat):
		var nh: Dictionary = _players[new_seat]
		nh["shield"] = 0.0
		nh["stun"] = 0.0
		var nrig: CharacterRig = nh["rig"]
		nrig.visual_scale = HUNTER_SCALE
		nrig.trigger_squash(Vector2(0.84, 1.24))
		if announce:
			_fx.ring(nh["pos"], 76.0, Palette.MUSTARD, 0.42)
			_fx.callout((nh["pos"] as Vector2) + Vector2(0, -48), "AMBUSH!", Palette.MUSTARD, 1.0, true)
			_fx.shake(0.24, 9.0)


func _resolve_obstacles(pos: Vector2, radius: float) -> Vector2:
	var out := Vector2(
		clampf(pos.x, _arena_rect.position.x + radius, _arena_rect.end.x - radius),
		clampf(pos.y, _arena_rect.position.y + radius, _arena_rect.end.y - radius)
	)
	for pil in _pillars:
		var closest := Vector2(
			clampf(out.x, pil.position.x, pil.end.x),
			clampf(out.y, pil.position.y, pil.end.y)
		)
		var diff: Vector2 = out - closest
		var d2: float = diff.length_squared()
		if d2 < radius * radius:
			var d: float = sqrt(d2)
			if d > 0.001:
				out = closest + (diff / d) * radius
			else:
				var pcenter: Vector2 = pil.get_center()
				var away: Vector2 = (out - pcenter).normalized()
				if away.length_squared() < 0.2:
					away = Vector2.RIGHT
				out = pcenter + away * (PILLAR_SIZE * 0.5 + radius)
	out.x = clampf(out.x, _arena_rect.position.x + radius, _arena_rect.end.x - radius)
	out.y = clampf(out.y, _arena_rect.position.y + radius, _arena_rect.end.y - radius)
	return out


func _bot_decide(p: Dictionary, is_hunter: bool) -> Dictionary:
	var pos: Vector2 = p["pos"]
	var skill: float = float(BOT_SKILL.get(bot_level, 0.8))

	if is_hunter:
		var best_pos: Vector2 = _arena_rect.get_center()
		var best_d: float = INF
		for other in _seat_order:
			if other == _hunter_seat or not _players.has(other):
				continue
			var r: Dictionary = _players[other]
			var penalty: float = 320.0 if float(r["shield"]) > 0.0 else 0.0
			var d: float = pos.distance_to(r["pos"]) + penalty
			if d < best_d:
				best_d = d
				best_pos = r["pos"]
		var to_t: Vector2 = (best_pos - pos).normalized()
		var hhead: Vector2 = p["heading"]
		var lunge: bool = float(p["dash_cd"]) <= 0.0 and pos.distance_to(best_pos) < 260.0 and hhead.dot(to_t) > 0.78 and rng.randf() < (0.06 + 0.08 * skill)
		return {"move": to_t, "action": lunge}

	if not _players.has(_hunter_seat):
		return {"move": Vector2.ZERO, "action": false}
	var h: Dictionary = _players[_hunter_seat]
	var hpos: Vector2 = h["pos"]
	var hhead: Vector2 = h["heading"]
	var dist_h: float = pos.distance_to(hpos)
	var from_h: Vector2 = (pos - hpos).normalized() if dist_h > 1.0 else Vector2.RIGHT
	var front_dot: float = hhead.dot(from_h)

	if _handoff_shield <= 0.0 and (front_dot < 0.15 or dist_h > 220.0):
		var back_target: Vector2 = hpos - hhead * 72.0
		var move_v: Vector2 = (back_target - pos).normalized()
		var dash: bool = float(p["dash_cd"]) <= 0.0 and dist_h < 220.0 and front_dot < -0.15 and rng.randf() < (0.06 + 0.08 * skill)
		return {"move": move_v, "action": dash}

	var side := Vector2(-hhead.y, hhead.x)
	if side.dot(from_h) < 0.0:
		side = -side
	var evade: Vector2 = (from_h * 0.7 + side * 0.65).normalized()
	var dash_evade: bool = float(p["dash_cd"]) <= 0.0 and dist_h < 180.0 and front_dot > 0.5 and rng.randf() < (0.06 + 0.06 * skill)
	return {"move": evade, "action": dash_evade}


func _on_seat_leaving(seat_index: int) -> void:
	if seat_index == _hunter_seat:
		var next_hunter: int = -1
		for sidx in _seat_order:
			if sidx != seat_index and _players.has(sidx):
				next_hunter = sidx
				break
		_hunter_seat = -1
		if next_hunter >= 0:
			_assign_hunter(next_hunter, _started)


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var arena := Rect2(_arena_rect.position + _fx.shake_offset, _arena_rect.size)
	draw_rect(arena.grow(WALL_PAD), Palette.NAVY)
	draw_rect(arena, Palette.PAPER)

	var center: Vector2 = arena.get_center()
	draw_arc(center, 180.0, 0.0, TAU, 48, Color(Palette.NAVY, 0.12), 3.0)
	draw_line(center + Vector2(-210, 0), center + Vector2(210, 0), Color(Palette.NAVY, 0.10), 2.0)
	draw_line(center + Vector2(0, -210), center + Vector2(0, 210), Color(Palette.NAVY, 0.10), 2.0)

	for pil in _pillars:
		var pr := Rect2(pil.position + _fx.shake_offset, pil.size)
		draw_rect(Rect2(pr.position + Vector2(6, 8), pr.size), Color(Palette.NAVY, 0.22))
		draw_rect(pr, Palette.DARK_TEAL)
		draw_rect(pr, Palette.NAVY, false, 4.0)
		draw_rect(pr.grow(-14.0), Color(Palette.PAPER, 0.18), false, 2.0)

	if _players.has(_hunter_seat):
		var h: Dictionary = _players[_hunter_seat]
		var hpos: Vector2 = (h["pos"] as Vector2) + _fx.shake_offset
		var hhead: Vector2 = h["heading"]
		var hang: float = hhead.angle()
		var fwd_pts := PackedVector2Array([hpos])
		for i in range(13):
			var a: float = hang - 0.65 + (1.3 * float(i) / 12.0)
			fwd_pts.append(hpos + Vector2.from_angle(a) * 110.0)
		draw_colored_polygon(fwd_pts, Color(Palette.RED, 0.20))
		draw_arc(hpos, 110.0, hang - 0.65, hang + 0.65, 20, Palette.RED, 4.0)

		var rear_ang: float = hang + PI
		var rear_alpha: float = 0.14 if _handoff_shield > 0.0 else 0.36
		var rear_pts := PackedVector2Array([hpos])
		for i in range(13):
			var a: float = rear_ang - 0.95 + (1.9 * float(i) / 12.0)
			rear_pts.append(hpos + Vector2.from_angle(a) * 86.0)
		draw_colored_polygon(rear_pts, Color(Palette.MUSTARD, rear_alpha))
		draw_arc(hpos, 86.0, rear_ang - 0.95, rear_ang + 0.95, 20, Palette.MUSTARD, 5.0 if _handoff_shield <= 0.0 else 2.5)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	if _players.has(_hunter_seat):
		var h: Dictionary = _players[_hunter_seat]
		var hrig: CharacterRig = h["rig"]
		var top_y: float = hrig.position.y + hrig.get_tag_top() - 10.0
		var bpos := Vector2(hrig.position.x, top_y)
		var pill := Rect2(bpos.x - 62.0, bpos.y - 28.0, 124.0, 30.0)
		_fx.draw_rect(pill, Palette.RED)
		_fx.draw_rect(pill, Palette.NAVY, false, 2.5)
		_fx.draw_string(font, Vector2(pill.position.x, pill.position.y + 23.0), "HUNTER", HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 22, Palette.PAPER)
