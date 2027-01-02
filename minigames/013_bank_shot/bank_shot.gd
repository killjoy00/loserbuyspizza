extends MinigameBase
class_name MinigameBankShot
## #13 Bank Shot!
## Spec: docs/games/013_bank_shot.md
## Teams (2/4/6/8p) hockey arena: dash, steal, and shoot one oversized puck.
## Goals off the lit moving bonus rail count double.

enum SkaterState {
	SKATING,
	CARRYING,
	STUNNED,
}

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 60.0
const FINAL_BUZZER_SEC: float = 15.0
const MAIN_PLAY_DURATION: float = ROUND_DURATION - FINAL_BUZZER_SEC

const RINK_INNER_WIDTH: float = 1520.0
const RINK_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const GOAL_HEIGHT: float = 230.0
const GOAL_DEPTH: float = 38.0
const BONUS_RAIL_WIDTH: float = 460.0
const BONUS_RAIL_PULSE_HZ: float = 2.0

const PLAYER_RADIUS: float = 36.0
const PUCK_RADIUS: float = 24.0
const SKATE_SPEED: float = 390.0
const CARRY_SPEED_MULT: float = 0.86
const DASH_IMPULSE: float = 460.0
const DASH_COOLDOWN: float = 0.95
const STEAL_RADIUS: float = 84.0
const STUN_DURATION: float = 0.65
const SHOT_SPEED: float = 880.0
const FINAL_SHOT_MULT: float = 1.15
const PUCK_DRAG: float = 0.42
const WALL_BOUNCE: float = 0.92
const GOAL_POINTS: int = 1
const BANK_GOAL_POINTS: int = 2
const GOAL_RESET_SEC: float = 1.1

var _rink_rect: Rect2 = Rect2(200, 160, RINK_INNER_WIDTH, RINK_INNER_HEIGHT)
var _elapsed: float = 0.0
var _goal_reset_timer: float = 0.0
var _bonus_rail_idx: int = 0 # 0=top-left, 1=top-right, 2=bot-left, 3=bot-right
var _team_scores: Dictionary = {0: 0, 1: 0}

var _puck_pos: Vector2 = Vector2.ZERO
var _puck_vel: Vector2 = Vector2.ZERO
var _puck_carrier: int = -1
var _puck_banked: bool = false

var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x013BA9C
	_elapsed = 0.0
	_goal_reset_timer = 0.0
	_team_scores = {0: 0, 1: 0}
	_bonus_rail_idx = rng.randi_range(0, 3)
	_puck_carrier = -1
	_puck_banked = false
	_puck_vel = Vector2.ZERO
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
		play.position.x + (play.size.x - RINK_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - RINK_INNER_HEIGHT) * 0.5
	)
	_rink_rect = Rect2(origin, Vector2(RINK_INNER_WIDTH, RINK_INNER_HEIGHT))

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
		var spos: Vector2 = _kickoff_pos(tid, slot_i, total_t)

		var mover := TopdownMover.new()
		mover.move_speed = SKATE_SPEED
		mover.accel = 2200.0
		mover.friction = 1400.0
		mover.knockback_decay = 7.0

		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96

		_players[sidx] = {
			"seat_index": sidx,
			"team": tid,
			"slot_in_team": slot_i,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"mover": mover,
			"state": SkaterState.SKATING,
			"pos": spos,
			"facing": Vector2.RIGHT if tid == 0 else Vector2.LEFT,
			"dash_cd": 0.0,
			"dash_active": 0.0,
			"stun_timer": 0.0,
			"pickup_cd": 0.0,
		}

	_reset_faceoff()
	_sync_rigs()
	_sync_scores()
	queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	if _puck_carrier == seat_index:
		_puck_carrier = -1
		if _players.has(seat_index):
			_puck_pos = _players[seat_index]["pos"]
		_puck_vel = Vector2.ZERO


func _on_minigame_start() -> void:
	for sidx in _seat_order:
		(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_fx.step(delta)

	if _goal_reset_timer > 0.0:
		_goal_reset_timer -= delta
		if _goal_reset_timer <= 0.0:
			_reset_faceoff()
		_sync_rigs()
		queue_redraw()
		return

	var in_final: bool = _elapsed >= MAIN_PLAY_DURATION
	_step_players(delta, in_final)
	_separate_players()
	_step_puck(delta)
	_sync_rigs()
	queue_redraw()


func _on_minigame_time_up() -> void:
	finish_with_team_totals(_team_scores)


func _kickoff_pos(tid: int, slot_i: int, total_t: int) -> Vector2:
	var x_off: float = 280.0 + float(slot_i % 2) * 110.0
	var sx: float = _rink_rect.get_center().x - x_off if tid == 0 else _rink_rect.get_center().x + x_off
	var sy: float = _rink_rect.position.y + 110.0 + (_rink_rect.size.y - 220.0) * (float(slot_i) + 0.5) / float(maxi(1, total_t))
	return Vector2(sx, sy)


func _reset_faceoff() -> void:
	_puck_pos = _rink_rect.get_center()
	_puck_vel = Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-60.0, 60.0))
	_puck_carrier = -1
	_puck_banked = false

	var team_counts := {0: 0, 1: 0}
	for sidx in _seat_order:
		var tid: int = int(_players[sidx]["team"])
		team_counts[tid] = int(team_counts[tid]) + 1
	var team_idx := {0: 0, 1: 0}
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var tid: int = int(p["team"])
		var si: int = int(team_idx[tid])
		team_idx[tid] = si + 1
		p["pos"] = _kickoff_pos(tid, si, int(team_counts[tid]))
		p["state"] = SkaterState.SKATING
		p["facing"] = Vector2.RIGHT if tid == 0 else Vector2.LEFT
		p["stun_timer"] = 0.0
		p["pickup_cd"] = 0.2
		p["dash_active"] = 0.0
		(p["mover"] as TopdownMover).velocity = Vector2.ZERO
		(p["mover"] as TopdownMover).knockback = Vector2.ZERO
		(p["rig"] as CharacterRig).set_pose("idle")


func _step_players(delta: float, in_final: bool) -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		p["dash_cd"] = maxf(0.0, float(p["dash_cd"]) - delta)
		p["dash_active"] = maxf(0.0, float(p["dash_active"]) - delta)
		p["pickup_cd"] = maxf(0.0, float(p["pickup_cd"]) - delta)
		var mover: TopdownMover = p["mover"]

		if int(p["state"]) == SkaterState.STUNNED:
			p["stun_timer"] = float(p["stun_timer"]) - delta
			var step_s: Vector2 = mover.step(Vector2.ZERO, delta)
			p["pos"] = _clamp_player((p["pos"] as Vector2) + step_s)
			if float(p["stun_timer"]) <= 0.0:
				p["state"] = SkaterState.SKATING
				(p["rig"] as CharacterRig).set_pose("idle")
			continue

		var inp: Dictionary = _read_player_input(p)
		var mv: Vector2 = inp["move"]
		var act: bool = bool(inp["action"])
		if mv.length() > 0.12:
			p["facing"] = mv.normalized()

		mover.move_speed = SKATE_SPEED * (CARRY_SPEED_MULT if _puck_carrier == sidx else 1.0)
		if act:
			if _puck_carrier == sidx:
				var shoot_dir: Vector2 = mv.normalized() if mv.length() > 0.18 else (p["facing"] as Vector2)
				var spd: float = SHOT_SPEED * (FINAL_SHOT_MULT if in_final else 1.0)
				_puck_carrier = -1
				_puck_pos = (p["pos"] as Vector2) + shoot_dir * (PLAYER_RADIUS + PUCK_RADIUS + 4.0)
				_puck_vel = shoot_dir * spd
				p["state"] = SkaterState.SKATING
				p["pickup_cd"] = 0.34
				(p["rig"] as CharacterRig).trigger_squash(Vector2(1.26, 0.76))
				_fx.ring(_puck_pos, 32.0, Palette.MUSTARD, 0.22)
			elif float(p["dash_cd"]) <= 0.0:
				var ddir: Vector2 = mv.normalized() if mv.length() > 0.15 else (p["facing"] as Vector2)
				mover.apply_impulse(ddir * DASH_IMPULSE)
				p["dash_cd"] = DASH_COOLDOWN
				p["dash_active"] = 0.24
				(p["rig"] as CharacterRig).trigger_squash(Vector2(1.28, 0.76))
				_fx.ring(p["pos"], 28.0, Palette.RED if int(p["team"]) == 0 else Palette.DARK_TEAL, 0.22)

		var step_v: Vector2 = mover.step(mv, delta)
		p["pos"] = _clamp_player((p["pos"] as Vector2) + step_v)

	# Dash steals & checks
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		if float(p["dash_active"]) <= 0.0 or int(p["state"]) == SkaterState.STUNNED:
			continue
		for other_idx in _seat_order:
			if other_idx == sidx:
				continue
			var o: Dictionary = _players[other_idx]
			if int(o["team"]) == int(p["team"]) or int(o["state"]) == SkaterState.STUNNED:
				continue
			var diff: Vector2 = (o["pos"] as Vector2) - (p["pos"] as Vector2)
			if diff.length() <= STEAL_RADIUS:
				var push_dir: Vector2 = diff.normalized() if diff.length() > 0.01 else (p["facing"] as Vector2)
				(o["mover"] as TopdownMover).apply_impulse(push_dir * 380.0)
				o["state"] = SkaterState.STUNNED
				o["stun_timer"] = STUN_DURATION
				o["pickup_cd"] = 0.8
				(o["rig"] as CharacterRig).set_pose("loss")
				(o["rig"] as CharacterRig).trigger_squash(Vector2(1.28, 0.74))
				if _puck_carrier == other_idx:
					_puck_carrier = sidx
					_puck_banked = false
					p["state"] = SkaterState.CARRYING
					_fx.callout((o["pos"] as Vector2) - Vector2(0.0, 42.0), "STEAL!", Palette.MUSTARD, 0.75)
				_fx.ring(o["pos"], 44.0, Palette.RED, 0.24)
				p["dash_active"] = 0.0
				break


func _separate_players() -> void:
	var min_d: float = PLAYER_RADIUS * 1.85
	for i in range(_seat_order.size()):
		var a: Dictionary = _players[_seat_order[i]]
		for j in range(i + 1, _seat_order.size()):
			var b: Dictionary = _players[_seat_order[j]]
			var d: Vector2 = (b["pos"] as Vector2) - (a["pos"] as Vector2)
			var dist: float = d.length()
			if dist < min_d:
				var n: Vector2 = d / dist if dist > 0.01 else Vector2.RIGHT
				var push: float = (min_d - dist) * 0.5
				a["pos"] = _clamp_player((a["pos"] as Vector2) - n * push)
				b["pos"] = _clamp_player((b["pos"] as Vector2) + n * push)


func _step_puck(delta: float) -> void:
	if _puck_carrier >= 0 and _players.has(_puck_carrier):
		var c: Dictionary = _players[_puck_carrier]
		var f: Vector2 = c["facing"]
		_puck_pos = _clamp_puck((c["pos"] as Vector2) + f * (PLAYER_RADIUS + PUCK_RADIUS * 0.6))
		_puck_vel = Vector2.ZERO
		return

	_puck_carrier = -1
	_puck_pos += _puck_vel * delta
	_puck_vel *= exp(-PUCK_DRAG * delta)

	# Goal mouth check on left/right boards
	var mid_y: float = _rink_rect.get_center().y
	var in_goal_y: bool = absf(_puck_pos.y - mid_y) <= GOAL_HEIGHT * 0.5 - PUCK_RADIUS * 0.25
	if in_goal_y:
		if _puck_pos.x <= _rink_rect.position.x + PUCK_RADIUS * 0.3:
			_score_goal(1) # Teal scores in Left (Red) goal
			return
		elif _puck_pos.x >= _rink_rect.end.x - PUCK_RADIUS * 0.3:
			_score_goal(0) # Red scores in Right (Teal) goal
			return

	# Bounce off left/right boards outside goal mouth
	if _puck_pos.x - PUCK_RADIUS < _rink_rect.position.x:
		_puck_pos.x = _rink_rect.position.x + PUCK_RADIUS
		_puck_vel.x = absf(_puck_vel.x) * WALL_BOUNCE
	elif _puck_pos.x + PUCK_RADIUS > _rink_rect.end.x:
		_puck_pos.x = _rink_rect.end.x - PUCK_RADIUS
		_puck_vel.x = -absf(_puck_vel.x) * WALL_BOUNCE

	# Bounce off top/bottom boards — check lit bonus rail!
	var rail_rect: Rect2 = _bonus_rail_rect()
	if _puck_pos.y - PUCK_RADIUS < _rink_rect.position.y:
		_puck_pos.y = _rink_rect.position.y + PUCK_RADIUS
		_puck_vel.y = absf(_puck_vel.y) * WALL_BOUNCE
		if _bonus_rail_idx < 2 and _puck_pos.x >= rail_rect.position.x and _puck_pos.x <= rail_rect.end.x:
			_arm_bank_charge()
	elif _puck_pos.y + PUCK_RADIUS > _rink_rect.end.y:
		_puck_pos.y = _rink_rect.end.y - PUCK_RADIUS
		_puck_vel.y = -absf(_puck_vel.y) * WALL_BOUNCE
		if _bonus_rail_idx >= 2 and _puck_pos.x >= rail_rect.position.x and _puck_pos.x <= rail_rect.end.x:
			_arm_bank_charge()

	# Loose puck pickup by eligible skaters
	var grab_d: float = PLAYER_RADIUS + PUCK_RADIUS + 4.0
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		if int(p["state"]) != SkaterState.SKATING or float(p["pickup_cd"]) > 0.0:
			continue
		if (p["pos"] as Vector2).distance_to(_puck_pos) <= grab_d:
			_puck_carrier = sidx
			_puck_banked = false
			p["state"] = SkaterState.CARRYING
			(p["rig"] as CharacterRig).trigger_squash(Vector2(0.88, 1.16))
			break


func _arm_bank_charge() -> void:
	if not _puck_banked:
		_puck_banked = true
		_fx.ring(_puck_pos, 48.0, Palette.MUSTARD, 0.3)
		_fx.callout(_puck_pos + Vector2(0.0, 26.0 if _bonus_rail_idx < 2 else -26.0), "2X BANK!", Palette.MUSTARD, 0.75)


func _score_goal(scoring_team: int) -> void:
	var pts: int = BANK_GOAL_POINTS if _puck_banked else GOAL_POINTS
	_team_scores[scoring_team] = int(_team_scores[scoring_team]) + pts
	_sync_scores()

	var tname: String = "RED" if scoring_team == 0 else "TEAL"
	var tcol: Color = Palette.RED if scoring_team == 0 else Palette.DARK_TEAL
	var msg: String = "%s BANK SHOT +%d!" % [tname, pts] if _puck_banked else "%s GOAL! +%d" % [tname, pts]
	_fx.banner(msg, _rink_rect.get_center(), tcol)
	_fx.shake(0.24, 8.0)
	_fx.ring(_puck_pos, 72.0, Palette.MUSTARD if _puck_banked else tcol, 0.4)
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		(p["rig"] as CharacterRig).set_pose("win" if int(p["team"]) == scoring_team else "loss")

	_bonus_rail_idx = (_bonus_rail_idx + rng.randi_range(1, 3)) % 4
	_puck_carrier = -1
	_puck_banked = false
	_puck_vel = Vector2.ZERO
	_goal_reset_timer = GOAL_RESET_SEC


func _bonus_rail_rect() -> Rect2:
	var is_top: bool = _bonus_rail_idx < 2
	var is_right: bool = (_bonus_rail_idx % 2) == 1
	var rx: float = _rink_rect.get_center().x + 60.0 if is_right else _rink_rect.get_center().x - 60.0 - BONUS_RAIL_WIDTH
	var ry: float = _rink_rect.position.y - 6.0 if is_top else _rink_rect.end.y - 10.0
	return Rect2(Vector2(rx, ry), Vector2(BONUS_RAIL_WIDTH, 16.0))


func _sync_scores() -> void:
	for sidx in _seat_order:
		var tid: int = int(_players[sidx]["team"])
		var v: int = int(_team_scores[tid])
		if v != int(scores.get(sidx, 0)):
			set_seat_score(sidx, v)


func _read_player_input(p: Dictionary) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return {
			"move": get_seat_move_vector(sidx),
			"action": is_seat_just_pressed(sidx, "confirm"),
		}
	return bot_play(sidx, _compute_bot_input(p))


func _compute_bot_input(p: Dictionary) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	var tid: int = int(p["team"])
	var pos: Vector2 = p["pos"]
	var attack_goal := Vector2(_rink_rect.end.x if tid == 0 else _rink_rect.position.x, _rink_rect.get_center().y)

	if _puck_carrier == sidx:
		# Aim toward goal or bank off lit rail if aligned
		var target: Vector2 = attack_goal
		var rail: Rect2 = _bonus_rail_rect()
		var rail_target := Vector2(rail.get_center().x, _rink_rect.position.y if _bonus_rail_idx < 2 else _rink_rect.end.y)
		var near_attack_half: bool = (tid == 0 and pos.x > _rink_rect.get_center().x - 160.0) or (tid == 1 and pos.x < _rink_rect.get_center().x + 160.0)
		if near_attack_half and ((tid == 0 and _bonus_rail_idx % 2 == 1) or (tid == 1 and _bonus_rail_idx % 2 == 0)) and absf(pos.x - attack_goal.x) > 260.0:
			target = rail_target
		var to_t: Vector2 = target - pos
		var dist_g: float = pos.distance_to(attack_goal)
		var want_shoot: bool = dist_g < 440.0 or (target == rail_target and dist_g < 640.0)
		return {"move": to_t.normalized() if to_t.length() > 10.0 else Vector2.RIGHT, "action": want_shoot}

	# Chase puck or intercept rival carrier
	var chase_pt: Vector2 = _puck_pos
	var want_dash: bool = false
	if _puck_carrier >= 0 and _players.has(_puck_carrier):
		var c: Dictionary = _players[_puck_carrier]
		if int(c["team"]) != tid:
			chase_pt = c["pos"]
			want_dash = pos.distance_to(chase_pt) < STEAL_RADIUS * 1.65
		else:
			# Support teammate ahead toward rival goal
			chase_pt = Vector2(lerpf(float((c["pos"] as Vector2).x), attack_goal.x, 0.45), _rink_rect.get_center().y + (120.0 if int(p["slot_in_team"]) % 2 == 0 else -120.0))
	else:
		want_dash = pos.distance_to(_puck_pos) > 140.0 and pos.distance_to(_puck_pos) < 320.0

	var to_c: Vector2 = chase_pt - pos
	return {"move": to_c.normalized() if to_c.length() > 14.0 else Vector2.ZERO, "action": want_dash}


func _clamp_player(pos: Vector2) -> Vector2:
	return Vector2(
		clampf(pos.x, _rink_rect.position.x + PLAYER_RADIUS, _rink_rect.end.x - PLAYER_RADIUS),
		clampf(pos.y, _rink_rect.position.y + PLAYER_RADIUS, _rink_rect.end.y - PLAYER_RADIUS)
	)


func _clamp_puck(pos: Vector2) -> Vector2:
	return Vector2(
		clampf(pos.x, _rink_rect.position.x + PUCK_RADIUS, _rink_rect.end.x - PUCK_RADIUS),
		clampf(pos.y, _rink_rect.position.y + PUCK_RADIUS, _rink_rect.end.y - PUCK_RADIUS)
	)


func _sync_rigs() -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var rig: CharacterRig = p["rig"]
		var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
		rig.position = pos
		rig.z_index = ArenaController.character_z(pos.y)
		rig.modulate = Color(1.0, 0.72, 0.72, 1.0) if int(p["state"]) == SkaterState.STUNNED else Color.WHITE


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var font: Font = Palette.get_display_font()
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var inner := Rect2(_rink_rect.position + _fx.shake_offset, _rink_rect.size)
	draw_rect(inner.grow(WALL_PAD), Palette.NAVY, true)
	draw_rect(inner, Palette.PAPER, true)

	# Ice markings: center line & faceoff ring
	var mid_x: float = inner.get_center().x
	var mid_y: float = inner.get_center().y
	draw_line(Vector2(mid_x, inner.position.y), Vector2(mid_x, inner.end.y), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.22), 5.0)
	draw_arc(inner.get_center(), 108.0, 0.0, TAU, 36, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.22), 4.0)

	# Goal creases (left = Red defends, right = Teal defends)
	var left_goal := Rect2(Vector2(inner.position.x - GOAL_DEPTH * 0.45, mid_y - GOAL_HEIGHT * 0.5), Vector2(GOAL_DEPTH, GOAL_HEIGHT))
	var right_goal := Rect2(Vector2(inner.end.x - GOAL_DEPTH * 0.55, mid_y - GOAL_HEIGHT * 0.5), Vector2(GOAL_DEPTH, GOAL_HEIGHT))
	draw_rect(left_goal, Color(Palette.RED.r, Palette.RED.g, Palette.RED.b, 0.35), true)
	draw_rect(left_goal, Palette.RED, false, 5.0)
	draw_rect(right_goal, Color(Palette.DARK_TEAL.r, Palette.DARK_TEAL.g, Palette.DARK_TEAL.b, 0.35), true)
	draw_rect(right_goal, Palette.DARK_TEAL, false, 5.0)

	# Lit double-point Bonus Rail
	var rail: Rect2 = _bonus_rail_rect()
	rail.position += _fx.shake_offset
	var pulse_on: bool = sin(_elapsed * TAU * flash_hz(BONUS_RAIL_PULSE_HZ)) >= 0.0
	draw_rect(rail, Palette.MUSTARD if pulse_on else Palette.PAPER.lerp(Palette.MUSTARD, 0.65), true)
	draw_rect(rail, Palette.NAVY, false, 3.5)
	var lbl_y: float = rail.end.y + 24.0 if _bonus_rail_idx < 2 else rail.position.y - 8.0
	draw_string(font, Vector2(rail.position.x, lbl_y), "2X BANK RAIL", HORIZONTAL_ALIGNMENT_CENTER, rail.size.x, 22, Palette.NAVY)

	# Team rings & optional pattern markers
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
		var tid: int = int(p["team"])
		var tcol: Color = Palette.RED if tid == 0 else Palette.DARK_TEAL
		draw_arc(pos + Vector2(0.0, 34.0), 42.0, 0.0, TAU, 24, tcol, 5.5)
		if SessionManager.pattern_markers:
			var mp: Vector2 = pos + Vector2(0.0, 58.0)
			if tid == 0:
				var dia := PackedVector2Array([mp + Vector2(0, -7), mp + Vector2(7, 0), mp + Vector2(0, 7), mp + Vector2(-7, 0)])
				draw_colored_polygon(dia, tcol)
				dia.append(dia[0])
				draw_polyline(dia, Palette.NAVY, 2.0)
			else:
				draw_circle(mp, 6.5, tcol)
				draw_arc(mp, 6.5, 0.0, TAU, 16, Palette.NAVY, 2.0)

	# Scoreboard strip at top center
	var sb := Rect2(Vector2(mid_x - 160.0, inner.position.y + 12.0), Vector2(320.0, 46.0))
	draw_rect(sb, Palette.PAPER, true)
	draw_rect(sb, Palette.NAVY, false, 3.5)
	draw_string(font, Vector2(sb.position.x + 12.0, sb.position.y + 33.0), "RED %d" % int(_team_scores[0]), HORIZONTAL_ALIGNMENT_LEFT, 130.0, 28, Palette.RED)
	draw_string(font, Vector2(sb.position.x, sb.position.y + 33.0), "-", HORIZONTAL_ALIGNMENT_CENTER, sb.size.x, 28, Palette.NAVY)
	draw_string(font, Vector2(sb.end.x - 142.0, sb.position.y + 33.0), "TEAL %d" % int(_team_scores[1]), HORIZONTAL_ALIGNMENT_RIGHT, 130.0, 28, Palette.DARK_TEAL)

	draw_rect(inner, Palette.NAVY, false, 4.5)


func _draw_fx() -> void:
	# Oversized puck renders cleanly on _fx above characters
	var pp: Vector2 = _puck_pos + _fx.shake_offset
	if _puck_banked:
		_fx.draw_circle(pp, PUCK_RADIUS + 10.0, Color(Palette.MUSTARD.r, Palette.MUSTARD.g, Palette.MUSTARD.b, 0.45))
		_fx.draw_arc(pp, PUCK_RADIUS + 10.0, 0.0, TAU, 24, Palette.MUSTARD, 4.0)
	_fx.draw_circle(pp, PUCK_RADIUS, Palette.NAVY)
	_fx.draw_circle(pp, PUCK_RADIUS * 0.42, Palette.MUSTARD if _puck_banked else Palette.PAPER)
	_fx.draw_arc(pp, PUCK_RADIUS, 0.0, TAU, 24, Palette.PAPER if not _puck_banked else Palette.NAVY, 3.0)
