extends MinigameBase
class_name MinigameOffTheRail
## #85 Off the Rail!
## Spec: docs/games/085_off_the_rail.md
## Teams (2/4/6/8p) air hockey: strikers stay on their own half, slap-dash fast pucks
## past rivals, and handle a second Mustard puck during the final 15 seconds.

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 45.0
const MULTI_PUCK_SEC: float = 15.0
const SINGLE_PUCK_DURATION: float = ROUND_DURATION - MULTI_PUCK_SEC

const TABLE_INNER_WIDTH: float = 1520.0
const TABLE_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const GOAL_HEIGHT: float = 240.0

const STRIKER_RADIUS: float = 42.0
const PUCK_RADIUS: float = 24.0
const STRIKER_SPEED: float = 460.0
const SLAP_IMPULSE: float = 480.0
const SLAP_COOLDOWN: float = 0.8

const PUCK_START_SPEED: float = 360.0
const PUCK_HIT_BOOST: float = 520.0
const MAX_PUCK_SPEED: float = 1020.0
const MIN_PUCK_SPEED: float = 160.0
const PUCK_DRAG: float = 0.18
const WALL_BOUNCE: float = 0.95
const GOAL_POINTS: int = 1
const PUCK_RESPAWN_SEC: float = 0.75

var _table_rect: Rect2 = Rect2(200, 160, TABLE_INNER_WIDTH, TABLE_INNER_HEIGHT)
var _elapsed: float = 0.0
var _second_puck_spawned: bool = false
var _team_scores: Dictionary = {0: 0, 1: 0}

var _pucks: Array[Dictionary] = []
var _seat_order: Array[int] = []
var _players: Dictionary = {}
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x085A140
	_elapsed = 0.0
	_second_puck_spawned = false
	_team_scores = {0: 0, 1: 0}
	_pucks.clear()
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
		play.position.x + (play.size.x - TABLE_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - TABLE_INNER_HEIGHT) * 0.5
	)
	_table_rect = Rect2(origin, Vector2(TABLE_INNER_WIDTH, TABLE_INNER_HEIGHT))

	var team_counts := {0: 0, 1: 0}
	for seat in active_seats:
		var sidx: int = int(seat["seat_index"])
		var tid: int = int(seat_teams.get(sidx, 0)) % 2
		seat_teams[sidx] = tid
		team_counts[tid] = int(team_counts[tid]) + 1

	var team_placed := {0: 0, 1: 0}
	for seat in active_seats:
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var tid: int = int(seat_teams[sidx])
		var slot_i: int = int(team_placed[tid])
		team_placed[tid] = slot_i + 1
		var total_t: int = maxi(1, int(team_counts[tid]))

		var lane_frac: float = (float(slot_i) + 1.0) / float(total_t + 1)
		var sx: float = _table_rect.position.x + TABLE_INNER_WIDTH * (0.20 if tid == 0 else 0.80)
		var sy: float = _table_rect.position.y + TABLE_INNER_HEIGHT * lane_frac
		var spos := Vector2(sx, sy)

		var mover := TopdownMover.new()
		mover.move_speed = STRIKER_SPEED
		mover.accel = 2800.0
		mover.friction = 1700.0
		mover.knockback_decay = 8.0

		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96
		rig.z_index = ArenaController.character_z(spos.y)

		_players[sidx] = {
			"seat_index": sidx,
			"team": tid,
			"slot_in_team": slot_i,
			"team_count": total_t,
			"is_bot": bool(seat.get("is_bot", false)),
			"home_y": sy,
			"pos": spos,
			"mover": mover,
			"rig": rig,
			"slap_cd": 0.0,
		}
		scores[sidx] = 0
		set_seat_score(sidx, 0)

	_spawn_puck(Palette.NAVY)
	queue_redraw()


func _spawn_puck(col: Color) -> void:
	var dir_x: float = 1.0 if rng.randf() < 0.5 else -1.0
	var angle: float = rng.randf_range(-0.55, 0.55)
	var vel := Vector2(cos(angle) * dir_x, sin(angle)) * PUCK_START_SPEED
	_pucks.append({
		"pos": _table_rect.get_center(),
		"vel": vel,
		"color": col,
		"respawn": 0.0,
	})


func _on_minigame_start() -> void:
	_elapsed = 0.0
	_second_puck_spawned = false
	for sidx in _seat_order:
		if _players.has(sidx):
			(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))
	queue_redraw()


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_fx.step(delta)

	if not _second_puck_spawned and _elapsed >= SINGLE_PUCK_DURATION:
		_second_puck_spawned = true
		_spawn_puck(Palette.MUSTARD)
		_fx.ring(_table_rect.get_center(), 84.0, Palette.MUSTARD, 0.45)
		_fx.callout(_table_rect.get_center() + Vector2(0, -40), "DOUBLE PUCK!", Palette.MUSTARD, 1.3, true)
		_fx.shake(0.22, 8.0)

	var mid_x: float = _table_rect.get_center().x

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		p["slap_cd"] = maxf(0.0, float(p["slap_cd"]) - delta)
		var move_in := Vector2.ZERO
		var want_slap := false
		if bool(p["is_bot"]):
			var bot_out: Dictionary = _bot_decide(p)
			var filtered: Dictionary = bot_play(sidx, bot_out)
			move_in = filtered.get("move", Vector2.ZERO)
			want_slap = bool(filtered.get("slap", false))
		else:
			move_in = get_seat_move_vector(sidx)
			want_slap = is_seat_just_pressed(sidx, "confirm")

		var mover: TopdownMover = p["mover"]
		var rig: CharacterRig = p["rig"]
		if want_slap and float(p["slap_cd"]) <= 0.0:
			var sdir: Vector2 = move_in.normalized() if move_in.length() > 0.15 else (Vector2.RIGHT if int(p["team"]) == 0 else Vector2.LEFT)
			mover.apply_impulse(sdir * SLAP_IMPULSE)
			p["slap_cd"] = SLAP_COOLDOWN
			stats[sidx]["presses"] += 1
			rig.trigger_squash(Vector2(1.2, 0.84))

		var step_v: Vector2 = mover.step(move_in, delta)
		p["pos"] = _clamp_striker((p["pos"] as Vector2) + step_v, int(p["team"]), mid_x)

	# Soft separation between teammates.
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
			if int(pi["team"]) != int(pj["team"]):
				continue
			var diff: Vector2 = (pj["pos"] as Vector2) - (pi["pos"] as Vector2)
			var dist: float = diff.length()
			var min_d: float = STRIKER_RADIUS * 1.9
			if dist > 0.001 and dist < min_d:
				var push: Vector2 = (diff / dist) * (min_d - dist) * 0.5
				pi["pos"] = _clamp_striker((pi["pos"] as Vector2) - push, int(pi["team"]), mid_x)
				pj["pos"] = _clamp_striker((pj["pos"] as Vector2) + push, int(pj["team"]), mid_x)

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		var rig: CharacterRig = p["rig"]
		rig.position = (p["pos"] as Vector2) + _fx.shake_offset
		rig.z_index = ArenaController.character_z((p["pos"] as Vector2).y)

	var substeps: int = 2
	var sub_dt: float = delta / float(substeps)
	for _step in range(substeps):
		_step_pucks(sub_dt)

	queue_redraw()


func _on_minigame_time_up() -> void:
	finish_with_team_totals(_team_scores)


func _clamp_striker(pos: Vector2, tid: int, mid_x: float) -> Vector2:
	var min_x: float = _table_rect.position.x + STRIKER_RADIUS if tid == 0 else mid_x + STRIKER_RADIUS
	var max_x: float = mid_x - STRIKER_RADIUS if tid == 0 else _table_rect.end.x - STRIKER_RADIUS
	return Vector2(
		clampf(pos.x, min_x, max_x),
		clampf(pos.y, _table_rect.position.y + STRIKER_RADIUS, _table_rect.end.y - STRIKER_RADIUS)
	)


func _step_pucks(dt: float) -> void:
	var mid_y: float = _table_rect.get_center().y
	var goal_top: float = mid_y - GOAL_HEIGHT * 0.5
	var goal_bot: float = mid_y + GOAL_HEIGHT * 0.5

	for puck in _pucks:
		if float(puck["respawn"]) > 0.0:
			puck["respawn"] = maxf(0.0, float(puck["respawn"]) - dt)
			if float(puck["respawn"]) <= 0.0:
				var dir_x: float = 1.0 if rng.randf() < 0.5 else -1.0
				var ang: float = rng.randf_range(-0.55, 0.55)
				puck["pos"] = _table_rect.get_center()
				puck["vel"] = Vector2(cos(ang) * dir_x, sin(ang)) * PUCK_START_SPEED
			continue

		var vel: Vector2 = puck["vel"]
		vel *= maxf(0.0, 1.0 - PUCK_DRAG * dt)
		var spd: float = vel.length()
		if spd < MIN_PUCK_SPEED:
			var nudge: Vector2 = vel.normalized() if spd > 5.0 else (_table_rect.get_center() - (puck["pos"] as Vector2)).normalized()
			if nudge.length_squared() < 0.2:
				nudge = Vector2(1.0, 0.25).normalized()
			vel = nudge * MIN_PUCK_SPEED
		elif spd > MAX_PUCK_SPEED:
			vel = vel.normalized() * MAX_PUCK_SPEED

		var pos: Vector2 = (puck["pos"] as Vector2) + vel * dt

		if pos.y - PUCK_RADIUS < _table_rect.position.y:
			pos.y = _table_rect.position.y + PUCK_RADIUS
			vel.y = absf(vel.y) * WALL_BOUNCE
		elif pos.y + PUCK_RADIUS > _table_rect.end.y:
			pos.y = _table_rect.end.y - PUCK_RADIUS
			vel.y = -absf(vel.y) * WALL_BOUNCE

		var in_mouth: bool = pos.y >= goal_top + PUCK_RADIUS * 0.35 and pos.y <= goal_bot - PUCK_RADIUS * 0.35
		if pos.x - PUCK_RADIUS < _table_rect.position.x:
			if in_mouth:
				_score_goal(1, pos, puck)
				continue
			pos.x = _table_rect.position.x + PUCK_RADIUS
			vel.x = absf(vel.x) * WALL_BOUNCE
		elif pos.x + PUCK_RADIUS > _table_rect.end.x:
			if in_mouth:
				_score_goal(0, pos, puck)
				continue
			pos.x = _table_rect.end.x - PUCK_RADIUS
			vel.x = -absf(vel.x) * WALL_BOUNCE

		for sidx in _seat_order:
			if not _players.has(sidx):
				continue
			var p: Dictionary = _players[sidx]
			var spos: Vector2 = p["pos"]
			var diff: Vector2 = pos - spos
			var dist: float = diff.length()
			var min_d: float = STRIKER_RADIUS + PUCK_RADIUS
			if dist < min_d:
				var normal: Vector2 = diff / dist if dist > 0.001 else (Vector2.RIGHT if int(p["team"]) == 0 else Vector2.LEFT)
				pos = spos + normal * (min_d + 2.0)
				pos.x = clampf(pos.x, _table_rect.position.x + PUCK_RADIUS, _table_rect.end.x - PUCK_RADIUS)
				pos.y = clampf(pos.y, _table_rect.position.y + PUCK_RADIUS, _table_rect.end.y - PUCK_RADIUS)
				var mover: TopdownMover = p["mover"]
				var sv: Vector2 = mover.velocity + mover.knockback
				var rel_v: Vector2 = vel - sv
				var vn: float = rel_v.dot(normal)
				if vn < 0.0:
					vel -= 1.85 * vn * normal
				vel += sv * 0.65
				if vel.length() < PUCK_HIT_BOOST:
					vel = normal * PUCK_HIT_BOOST
				elif vel.length() > MAX_PUCK_SPEED:
					vel = vel.normalized() * MAX_PUCK_SPEED
				_fx.ring(spos + normal * STRIKER_RADIUS, 34.0, Palette.MUSTARD, 0.22)

		puck["pos"] = pos
		puck["vel"] = vel

	if _pucks.size() >= 2 and float(_pucks[0]["respawn"]) <= 0.0 and float(_pucks[1]["respawn"]) <= 0.0:
		var a: Dictionary = _pucks[0]
		var b: Dictionary = _pucks[1]
		var diff: Vector2 = (b["pos"] as Vector2) - (a["pos"] as Vector2)
		var dist: float = diff.length()
		var min_d: float = PUCK_RADIUS * 2.0
		if dist > 0.001 and dist < min_d:
			var n: Vector2 = diff / dist
			var overlap: float = (min_d - dist) * 0.5
			a["pos"] = (a["pos"] as Vector2) - n * overlap
			b["pos"] = (b["pos"] as Vector2) + n * overlap
			var va: Vector2 = a["vel"]
			var vb: Vector2 = b["vel"]
			var vn: float = (vb - va).dot(n)
			if vn < 0.0:
				a["vel"] = va + n * vn
				b["vel"] = vb - n * vn


func _score_goal(scoring_team: int, pos: Vector2, puck: Dictionary) -> void:
	_team_scores[scoring_team] = int(_team_scores.get(scoring_team, 0)) + GOAL_POINTS
	for sidx in _seat_order:
		if int(seat_teams.get(sidx, 0)) == scoring_team:
			scores[sidx] = int(_team_scores[scoring_team])
			set_seat_score(sidx, int(_team_scores[scoring_team]))
	puck["respawn"] = PUCK_RESPAWN_SEC
	puck["vel"] = Vector2.ZERO
	puck["pos"] = _table_rect.get_center()
	var gcol: Color = Palette.RED if scoring_team == 0 else Palette.DARK_TEAL
	_fx.ring(pos, 78.0, gcol, 0.42)
	_fx.callout(Vector2(clampf(pos.x, _table_rect.position.x + 140.0, _table_rect.end.x - 140.0), pos.y - 24.0), "GOAL!", gcol, 0.95, true)
	_fx.shake(0.24, 10.0)


func _bot_decide(p: Dictionary) -> Dictionary:
	var tid: int = int(p["team"])
	var pos: Vector2 = p["pos"]
	var mid_x: float = _table_rect.get_center().x
	var skill: float = float(BOT_SKILL.get(bot_level, 0.8))

	var best_puck: Dictionary = {}
	var best_priority: float = -INF
	for puck in _pucks:
		if float(puck["respawn"]) > 0.0:
			continue
		var ppos: Vector2 = puck["pos"]
		var pvel: Vector2 = puck["vel"]
		var on_my_half: bool = (ppos.x <= mid_x) if tid == 0 else (ppos.x >= mid_x)
		var coming_to_me: bool = (pvel.x < -30.0) if tid == 0 else (pvel.x > 30.0)
		var prio: float = (500.0 if on_my_half else 0.0) + (250.0 if coming_to_me else 0.0) - pos.distance_to(ppos)
		if prio > best_priority:
			best_priority = prio
			best_puck = puck

	var own_goal_x: float = _table_rect.position.x + 120.0 if tid == 0 else _table_rect.end.x - 120.0
	var target := Vector2(own_goal_x, float(p["home_y"]))
	var want_slap := false

	if not best_puck.is_empty():
		var bp: Vector2 = best_puck["pos"]
		var on_my_half: bool = (bp.x <= mid_x + 40.0) if tid == 0 else (bp.x >= mid_x - 40.0)
		if on_my_half:
			var attack_offset: float = -34.0 if tid == 0 else 34.0
			target = Vector2(bp.x + attack_offset, bp.y)
			if pos.distance_to(bp) < 135.0 and float(p["slap_cd"]) <= 0.0 and rng.randf() < (0.08 + 0.1 * skill):
				want_slap = true
		else:
			target = Vector2(own_goal_x + (110.0 if tid == 0 else -110.0), lerpf(float(p["home_y"]), bp.y, 0.72))

	var diff: Vector2 = target - pos
	var move_v: Vector2 = diff.normalized() if diff.length() > 14.0 else Vector2.ZERO
	return {"move": move_v, "slap": want_slap}


func _on_seat_leaving(_seat_index: int) -> void:
	pass


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var table := Rect2(_table_rect.position + _fx.shake_offset, _table_rect.size)
	var outer := table.grow(WALL_PAD)
	draw_rect(outer, Palette.NAVY)
	draw_rect(table, Palette.PAPER)

	var mid_x: float = table.get_center().x
	var mid_y: float = table.get_center().y
	var goal_top: float = mid_y - GOAL_HEIGHT * 0.5

	draw_rect(Rect2(table.position.x, table.position.y, TABLE_INNER_WIDTH * 0.5, TABLE_INNER_HEIGHT), Color(Palette.RED, 0.06))
	draw_rect(Rect2(mid_x, table.position.y, TABLE_INNER_WIDTH * 0.5, TABLE_INNER_HEIGHT), Color(Palette.DARK_TEAL, 0.06))
	draw_line(Vector2(mid_x, table.position.y), Vector2(mid_x, table.end.y), Palette.NAVY, 4.0)
	draw_arc(Vector2(mid_x, mid_y), 110.0, 0.0, TAU, 48, Color(Palette.NAVY, 0.45), 4.0)
	draw_arc(Vector2(table.position.x, mid_y), GOAL_HEIGHT * 0.58, -PI * 0.5, PI * 0.5, 32, Color(Palette.RED, 0.55), 4.0)
	draw_arc(Vector2(table.end.x, mid_y), GOAL_HEIGHT * 0.58, PI * 0.5, PI * 1.5, 32, Color(Palette.DARK_TEAL, 0.55), 4.0)

	draw_rect(Rect2(outer.position.x, goal_top, WALL_PAD + 4.0, GOAL_HEIGHT), Palette.RED)
	draw_rect(Rect2(table.end.x - 4.0, goal_top, WALL_PAD + 4.0, GOAL_HEIGHT), Palette.DARK_TEAL)

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
		var tcol: Color = Palette.RED if int(p["team"]) == 0 else Palette.DARK_TEAL
		draw_circle(pos, STRIKER_RADIUS, Color(tcol, 0.25))
		draw_arc(pos, STRIKER_RADIUS, 0.0, TAU, 36, tcol, 6.0)
		draw_arc(pos, STRIKER_RADIUS - 7.0, 0.0, TAU, 28, Palette.NAVY, 2.5)
		if SessionManager.pattern_markers:
			if int(p["team"]) == 0:
				var dpts := PackedVector2Array([
					pos + Vector2(0, STRIKER_RADIUS - 14),
					pos + Vector2(10, STRIKER_RADIUS - 4),
					pos + Vector2(0, STRIKER_RADIUS + 6),
					pos + Vector2(-10, STRIKER_RADIUS - 4),
				])
				draw_colored_polygon(dpts, tcol)
			else:
				draw_circle(pos + Vector2(0, STRIKER_RADIUS - 4), 8.0, tcol)


func _draw_fx() -> void:
	for puck in _pucks:
		if float(puck["respawn"]) > 0.0:
			continue
		var ppos: Vector2 = (puck["pos"] as Vector2) + _fx.shake_offset
		var pcol: Color = puck["color"]
		_fx.draw_circle(ppos + Vector2(3, 5), PUCK_RADIUS, Color(Palette.NAVY, 0.25))
		_fx.draw_circle(ppos, PUCK_RADIUS, pcol)
		_fx.draw_arc(ppos, PUCK_RADIUS - 6.0, 0.0, TAU, 24, Palette.PAPER, 4.0)
		_fx.draw_arc(ppos, PUCK_RADIUS, 0.0, TAU, 28, Palette.NAVY, 3.0)

	var font: Font = Palette.get_display_font()
	var cx: float = _table_rect.get_center().x + _fx.shake_offset.x
	var badge := Rect2(cx - 190.0, _table_rect.position.y + _fx.shake_offset.y - 54.0, 380.0, 40.0)
	_fx.draw_rect(badge, Palette.PAPER)
	_fx.draw_rect(badge, Palette.NAVY, false, 3.0)
	_fx.draw_string(font, Vector2(badge.position.x + 22.0, badge.position.y + 29.0), "RED %d" % int(_team_scores[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Palette.RED)
	_fx.draw_string(font, Vector2(cx - 14.0, badge.position.y + 29.0), "vs", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Palette.NAVY)
	_fx.draw_string(font, Vector2(badge.end.x - 122.0, badge.position.y + 29.0), "TEAL %d" % int(_team_scores[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Palette.DARK_TEAL)
