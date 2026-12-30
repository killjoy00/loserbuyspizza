extends MinigameBase
class_name MinigameReturnToSender
## #1 Return to Sender!
## Spec: docs/games/001_return_to_sender.md
## Throw a harmless magnetic disc, reposition to line up a rival, then tap A
## to telegraph the return line and reel it back for a knockout.

enum PlayerState {
	ACTIVE,
	RESPAWNING,
}

enum DiscState {
	HELD,
	OUTWARD,
	PLANTED,
	TELEGRAPH,
	RETURNING,
}

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 60.0
const OVERDRIVE_SEC: float = 15.0
const CLASH_PHASE_DURATION: float = ROUND_DURATION - OVERDRIVE_SEC

const ARENA_INNER_WIDTH: float = 1520.0
const ARENA_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const SPAWN_RING_RADIUS: float = 250.0
const POST_RADIUS: float = 36.0

const PLAYER_RADIUS: float = 38.0
const PLAYER_SPEED: float = 365.0
const DISC_RADIUS: float = 24.0
const THROW_SPEED: float = 820.0
const THROW_DRAG: float = 2.8
const RECALL_TELEGRAPH_SEC: float = 0.28
const RETURN_SPEED: float = 980.0
const OVERDRIVE_SPEED_MULT: float = 1.18
const AUTO_RECALL_SEC: float = 5.5
const RESPAWN_DURATION: float = 1.4
const SHIELD_DURATION: float = 1.2
const KO_POINTS: int = 1
const OVERDRIVE_KO_POINTS: int = 2

var _arena_rect: Rect2 = Rect2(200, 160, ARENA_INNER_WIDTH, ARENA_INNER_HEIGHT)
var _posts: Array[Vector2] = []
var _elapsed: float = 0.0

var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _discs: Dictionary = {} # seat_idx -> dict

var _fx_layer: Node2D
var _shake_timer: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _bursts: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x001D15C
	_elapsed = 0.0
	_shake_timer = 0.0
	_shake_offset = Vector2.ZERO
	_seat_order.clear()
	_players.clear()
	_discs.clear()
	_posts.clear()
	_bursts.clear()
	_callouts.clear()

	for child in get_children():
		child.queue_free()

	z_index = ArenaController.Z_FLOOR
	_fx_layer = Node2D.new()
	_fx_layer.z_index = ArenaController.Z_EFFECTS
	_fx_layer.draw.connect(_draw_fx)
	add_child(_fx_layer)

	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var play: Rect2 = ArenaController.playable_rect(vp, 64.0)
	var origin := Vector2(
		play.position.x + (play.size.x - ARENA_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - ARENA_INNER_HEIGHT) * 0.5
	)
	_arena_rect = Rect2(origin, Vector2(ARENA_INNER_WIDTH, ARENA_INNER_HEIGHT))
	var c: Vector2 = _arena_rect.get_center()
	_posts = [c + Vector2(-280.0, 0.0), c + Vector2(280.0, 0.0)]

	var spawns := ArenaController.ring_spawns(c, SPAWN_RING_RADIUS, active_seats.size())
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var cid: String = str(seat.get("character_id", "bolt"))
		var col: Color = Palette.get_character(cid).color
		var rig: CharacterRig = spawn_character_rig(seat, spawns[i])
		rig.visual_scale = 0.96

		_players[sidx] = {
			"seat_index": sidx,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"color": col,
			"state": PlayerState.ACTIVE,
			"pos": spawns[i],
			"facing": (c - spawns[i]).normalized(),
			"respawn_timer": 0.0,
			"shield": SHIELD_DURATION,
			"bot_side": 1.0 if (i % 2 == 0) else -1.0,
		}
		_discs[sidx] = {
			"owner": sidx,
			"color": col,
			"state": DiscState.HELD,
			"pos": spawns[i],
			"vel": Vector2.ZERO,
			"timer": 0.0,
			"spin": 0.0,
			"hit_seats": {},
		}

	_sync_rigs()
	queue_redraw()
	_fx_layer.queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	_discs.erase(seat_index)

func _on_minigame_start() -> void:
	for sidx in _seat_order:
		(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_step_fx(delta)

	var in_overdrive: bool = _elapsed >= CLASH_PHASE_DURATION
	_step_players(delta, in_overdrive)
	_step_discs(delta, in_overdrive)
	_sync_rigs()

	queue_redraw()
	_fx_layer.queue_redraw()


func _on_minigame_time_up() -> void:
	finish_with_current_scores()


func _step_players(delta: float, in_overdrive: bool) -> void:
	var spd_mult: float = OVERDRIVE_SPEED_MULT if in_overdrive else 1.0
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		p["shield"] = maxf(0.0, float(p["shield"]) - delta)

		if int(p["state"]) == PlayerState.RESPAWNING:
			p["respawn_timer"] = float(p["respawn_timer"]) - delta
			if float(p["respawn_timer"]) <= 0.0:
				p["state"] = PlayerState.ACTIVE
				p["shield"] = SHIELD_DURATION
				p["pos"] = _safest_edge_spawn(sidx)
				var rig: CharacterRig = p["rig"]
				rig.visible = true
				rig.set_pose("idle")
				rig.trigger_squash(Vector2(0.84, 1.24))
				var disc: Dictionary = _discs[sidx]
				disc["state"] = DiscState.HELD
				disc["pos"] = p["pos"]
			continue

		var inp: Dictionary = _read_player_input(p)
		var mv: Vector2 = inp["move"]
		if mv.length() > 0.12:
			p["facing"] = mv.normalized()

		var nxt: Vector2 = (p["pos"] as Vector2) + mv.limit_length(1.0) * PLAYER_SPEED * delta
		p["pos"] = _resolve_player_bounds(nxt)

		if bool(inp["action"]):
			var disc: Dictionary = _discs[sidx]
			var dst: int = int(disc["state"])
			if dst == DiscState.HELD:
				var fdir: Vector2 = (p["facing"] as Vector2).normalized()
				disc["state"] = DiscState.OUTWARD
				disc["pos"] = (p["pos"] as Vector2) + fdir * 32.0
				disc["vel"] = fdir * THROW_SPEED * spd_mult
				disc["timer"] = 0.0
				disc["hit_seats"] = {}
				(p["rig"] as CharacterRig).trigger_squash(Vector2(1.24, 0.78))
			elif dst == DiscState.OUTWARD or dst == DiscState.PLANTED:
				disc["state"] = DiscState.TELEGRAPH
				disc["vel"] = Vector2.ZERO
				disc["timer"] = RECALL_TELEGRAPH_SEC
				disc["hit_seats"] = {}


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
	var pos: Vector2 = p["pos"]
	var disc: Dictionary = _discs[sidx]
	var dst: int = int(disc["state"])

	# Sidestep any rival's active recall telegraph line
	for other_idx in _seat_order:
		if other_idx == sidx:
			continue
		var od: Dictionary = _discs[other_idx]
		if int(od["state"]) == DiscState.TELEGRAPH or int(od["state"]) == DiscState.RETURNING:
			var a: Vector2 = od["pos"]
			var b: Vector2 = _players[other_idx]["pos"]
			if _dist_point_seg(pos, a, b) < 76.0:
				var seg_dir: Vector2 = (b - a).normalized() if b.distance_to(a) > 1.0 else Vector2.RIGHT
				var dodge := Vector2(-seg_dir.y, seg_dir.x) * float(p["bot_side"])
				return {"move": dodge, "action": false}

	# Find nearest active rival
	var rival_pos := _arena_rect.get_center()
	var best_d: float = 99999.0
	for other_idx in _seat_order:
		if other_idx == sidx:
			continue
		var o: Dictionary = _players[other_idx]
		if int(o["state"]) != PlayerState.ACTIVE:
			continue
		var d: float = pos.distance_to(o["pos"])
		if d < best_d:
			best_d = d
			rival_pos = o["pos"]

	if dst == DiscState.HELD:
		var to_r: Vector2 = (rival_pos - pos).normalized() if best_d > 1.0 else Vector2.RIGHT
		if best_d < 520.0:
			# Aim slightly past rival flank so disc plants behind them
			var side := Vector2(-to_r.y, to_r.x) * float(p["bot_side"]) * 0.24
			p["facing"] = (to_r + side).normalized()
			return {"move": to_r, "action": true}
		return {"move": to_r, "action": false}

	if dst == DiscState.OUTWARD or dst == DiscState.PLANTED:
		var dpos: Vector2 = disc["pos"]
		# Check if ANY rival is lined up between our disc and us!
		for other_idx in _seat_order:
			if other_idx == sidx:
				continue
			var o: Dictionary = _players[other_idx]
			if int(o["state"]) != PlayerState.ACTIVE or float(o["shield"]) > 0.0:
				continue
			if _dist_point_seg(o["pos"], dpos, pos) <= PLAYER_RADIUS + DISC_RADIUS * 0.8:
				return {"move": Vector2.ZERO, "action": true}
		# Strafe opposite the disc through the rival to line up the return path
		var desired: Vector2 = rival_pos + (rival_pos - dpos).normalized() * 190.0
		desired = _resolve_player_bounds(desired)
		var to_des: Vector2 = desired - pos
		return {"move": to_des.normalized() if to_des.length() > 12.0 else Vector2.ZERO, "action": false}

	return {"move": (rival_pos - pos).normalized() * 0.4, "action": false}


func _step_discs(delta: float, in_overdrive: bool) -> void:
	var spd_mult: float = OVERDRIVE_SPEED_MULT if in_overdrive else 1.0
	var ko_pts: int = OVERDRIVE_KO_POINTS if in_overdrive else KO_POINTS

	for sidx in _seat_order:
		var disc: Dictionary = _discs[sidx]
		var owner: Dictionary = _players[sidx]
		var dst: int = int(disc["state"])
		disc["spin"] = float(disc["spin"]) + delta * 12.0

		if dst == DiscState.HELD:
			disc["pos"] = owner["pos"]
			continue

		if dst == DiscState.OUTWARD:
			var vel: Vector2 = (disc["vel"] as Vector2) * exp(-THROW_DRAG * delta)
			var pos: Vector2 = (disc["pos"] as Vector2) + vel * delta
			# Bounce softly off walls and midfield posts
			if pos.x < _arena_rect.position.x + DISC_RADIUS or pos.x > _arena_rect.end.x - DISC_RADIUS:
				vel.x = -vel.x * 0.55
				pos.x = clampf(pos.x, _arena_rect.position.x + DISC_RADIUS, _arena_rect.end.x - DISC_RADIUS)
			if pos.y < _arena_rect.position.y + DISC_RADIUS or pos.y > _arena_rect.end.y - DISC_RADIUS:
				vel.y = -vel.y * 0.55
				pos.y = clampf(pos.y, _arena_rect.position.y + DISC_RADIUS, _arena_rect.end.y - DISC_RADIUS)
			for post in _posts:
				var diff: Vector2 = pos - post
				var md: float = POST_RADIUS + DISC_RADIUS
				if diff.length() < md and diff.length() > 0.001:
					var n: Vector2 = diff.normalized()
					pos = post + n * md
					vel = vel.bounce(n) * 0.65
			disc["pos"] = pos
			disc["vel"] = vel
			if vel.length() < 95.0:
				disc["state"] = DiscState.PLANTED
				disc["vel"] = Vector2.ZERO
				disc["timer"] = AUTO_RECALL_SEC

		elif dst == DiscState.PLANTED:
			disc["timer"] = float(disc["timer"]) - delta
			# Owner touching planted disc picks it up cleanly
			if int(owner["state"]) == PlayerState.ACTIVE and (owner["pos"] as Vector2).distance_to(disc["pos"]) <= PLAYER_RADIUS + DISC_RADIUS:
				disc["state"] = DiscState.HELD
				continue
			if float(disc["timer"]) <= 0.0:
				disc["state"] = DiscState.TELEGRAPH
				disc["timer"] = RECALL_TELEGRAPH_SEC

		elif dst == DiscState.TELEGRAPH:
			disc["timer"] = float(disc["timer"]) - delta
			if float(disc["timer"]) <= 0.0:
				disc["state"] = DiscState.RETURNING
				disc["hit_seats"] = {}

		elif dst == DiscState.RETURNING:
			var target: Vector2 = owner["pos"]
			var cur: Vector2 = disc["pos"]
			var to_owner: Vector2 = target - cur
			var step_dist: float = RETURN_SPEED * spd_mult * delta
			var next_pos: Vector2 = target if to_owner.length() <= step_dist else cur + to_owner.normalized() * step_dist

			# ONLY the RETURNING trip knocks out rivals!
			var hit_map: Dictionary = disc["hit_seats"]
			for other_idx in _seat_order:
				if other_idx == sidx or hit_map.has(other_idx):
					continue
				var victim: Dictionary = _players[other_idx]
				if int(victim["state"]) != PlayerState.ACTIVE or float(victim["shield"]) > 0.0:
					continue
				if _dist_point_seg(victim["pos"], cur, next_pos) <= PLAYER_RADIUS + DISC_RADIUS - 4.0:
					hit_map[other_idx] = true
					victim["state"] = PlayerState.RESPAWNING
					victim["respawn_timer"] = RESPAWN_DURATION
					(victim["rig"] as CharacterRig).visible = false
					# Neutralize victim's own disc if mid-return
					var vdisc: Dictionary = _discs[other_idx]
					if int(vdisc["state"]) == DiscState.TELEGRAPH or int(vdisc["state"]) == DiscState.RETURNING:
						vdisc["state"] = DiscState.HELD

					add_seat_score(sidx, ko_pts)
					(owner["rig"] as CharacterRig).trigger_squash(Vector2(0.84, 1.24))
					_shake_timer = 0.16
					_bursts.append({"pos": victim["pos"], "radius": 58.0, "age": 0.0, "max_age": 0.30, "color": Palette.RED})
					_callouts.append({"pos": (victim["pos"] as Vector2) - Vector2(0.0, 36.0), "text": "P%d +%d!" % [sidx + 1, ko_pts], "color": Palette.RED, "age": 0.0, "max_age": 0.95})

			disc["pos"] = next_pos
			if next_pos.distance_to(target) <= PLAYER_RADIUS:
				disc["state"] = DiscState.HELD
				disc["pos"] = target


func _safest_edge_spawn(for_seat: int) -> Vector2:
	var best_pt: Vector2 = _arena_rect.get_center()
	var best_d: float = -1.0
	var candidates: Array[Vector2] = [
		Vector2(_arena_rect.position.x + 84.0, _arena_rect.position.y + 84.0),
		Vector2(_arena_rect.end.x - 84.0, _arena_rect.position.y + 84.0),
		Vector2(_arena_rect.position.x + 84.0, _arena_rect.end.y - 84.0),
		Vector2(_arena_rect.end.x - 84.0, _arena_rect.end.y - 84.0),
		Vector2(_arena_rect.get_center().x, _arena_rect.position.y + 84.0),
		Vector2(_arena_rect.get_center().x, _arena_rect.end.y - 84.0),
	]
	for cand in candidates:
		var md: float = 99999.0
		for sidx in _seat_order:
			if sidx == for_seat:
				continue
			if int(_players[sidx]["state"]) == PlayerState.ACTIVE:
				md = minf(md, cand.distance_to(_players[sidx]["pos"]))
		if md > best_d:
			best_d = md
			best_pt = cand
	return best_pt


func _resolve_player_bounds(pos: Vector2) -> Vector2:
	var out := Vector2(
		clampf(pos.x, _arena_rect.position.x + PLAYER_RADIUS, _arena_rect.end.x - PLAYER_RADIUS),
		clampf(pos.y, _arena_rect.position.y + PLAYER_RADIUS, _arena_rect.end.y - PLAYER_RADIUS)
	)
	for post in _posts:
		var diff: Vector2 = out - post
		var md: float = POST_RADIUS + PLAYER_RADIUS
		if diff.length() < md and diff.length() > 0.001:
			out = post + diff.normalized() * md
	return out


func _dist_point_seg(pt: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var l2: float = ab.length_squared()
	if l2 < 0.0001:
		return pt.distance_to(a)
	var t: float = clampf((pt - a).dot(ab) / l2, 0.0, 1.0)
	return pt.distance_to(a + ab * t)


func _step_fx(delta: float) -> void:
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var mag: float = 6.5 * (_shake_timer / 0.16)
		_shake_offset = Vector2(fx_rng.randf_range(-mag, mag), fx_rng.randf_range(-mag, mag))
	else:
		_shake_offset = Vector2.ZERO
	for b in _bursts:
		b["age"] = float(b["age"]) + delta
	_bursts = _bursts.filter(func(b) -> bool: return float(b["age"]) < float(b["max_age"]))
	for c in _callouts:
		c["age"] = float(c["age"]) + delta
	_callouts = _callouts.filter(func(c) -> bool: return float(c["age"]) < float(c["max_age"]))


func _sync_rigs() -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var rig: CharacterRig = p["rig"]
		if int(p["state"]) == PlayerState.RESPAWNING:
			rig.visible = false
			continue
		rig.visible = true
		var pos: Vector2 = (p["pos"] as Vector2) + _shake_offset
		rig.position = pos
		rig.z_index = ArenaController.character_z(pos.y)
		rig.modulate = Color(1.0, 1.0, 1.0, 0.80) if float(p["shield"]) > 0.0 else Color.WHITE


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var font: Font = Palette.get_display_font()
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var outer: Rect2 = _arena_rect.grow(WALL_PAD)
	outer.position += _shake_offset
	var inner := Rect2(_arena_rect.position + _shake_offset, _arena_rect.size)
	draw_rect(outer, Palette.NAVY, true)
	draw_rect(inner, Palette.PAPER, true)

	# Concentric magnetic rings on floor
	var c: Vector2 = inner.get_center()
	for r in [140.0, 270.0, 400.0]:
		draw_arc(c, r, 0.0, TAU, 48, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.08), 2.5)

	# Midfield bumper posts
	for post in _posts:
		var pp: Vector2 = post + _shake_offset
		draw_circle(pp + Vector2(4.0, 4.0), POST_RADIUS, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.16))
		draw_circle(pp, POST_RADIUS, Palette.LIGHT_TEAL)
		draw_arc(pp, POST_RADIUS, 0.0, TAU, 24, Palette.NAVY, 4.5)

	# Held disc indicator rings & recall telegraph lines
	for sidx in _seat_order:
		var disc: Dictionary = _discs[sidx]
		var owner: Dictionary = _players[sidx]
		if int(owner["state"]) != PlayerState.ACTIVE:
			continue
		var dst: int = int(disc["state"])
		var dpos: Vector2 = (disc["pos"] as Vector2) + _shake_offset
		var opos: Vector2 = (owner["pos"] as Vector2) + _shake_offset
		var col: Color = disc["color"]

		if dst == DiscState.TELEGRAPH:
			# Clear dashed recall telegraph line before snap-back!
			var segs: int = 12
			for k in range(segs):
				if k % 2 == 0:
					var a: Vector2 = dpos.lerp(opos, float(k) / float(segs))
					var b: Vector2 = dpos.lerp(opos, float(k + 1) / float(segs))
					draw_line(a, b, Palette.RED, 5.0)
		elif dst == DiscState.RETURNING:
			draw_line(dpos, opos, Palette.MUSTARD, 7.0)
		elif dst == DiscState.HELD:
			var fdir: Vector2 = (owner["facing"] as Vector2).normalized()
			draw_circle(opos + fdir * 42.0, 12.0, col)
			draw_arc(opos + fdir * 42.0, 12.0, 0.0, TAU, 12, Palette.NAVY, 2.5)

		if dst != DiscState.HELD:
			var lethal: bool = dst == DiscState.RETURNING
			draw_circle(dpos, DISC_RADIUS, Palette.RED if lethal else col)
			draw_circle(dpos, DISC_RADIUS * 0.45, Palette.MUSTARD if lethal else Palette.PAPER)
			draw_arc(dpos, DISC_RADIUS, 0.0, TAU, 20, Palette.NAVY, 4.0)

	if _elapsed >= CLASH_PHASE_DURATION:
		var pill := Rect2(Vector2(inner.position.x + 14.0, inner.position.y + 10.0), Vector2(220.0, 42.0))
		draw_rect(pill, Palette.RED, true)
		draw_rect(pill, Palette.NAVY, false, 3.0)
		draw_string(font, Vector2(pill.position.x, pill.position.y + 31.0), "OVERDRIVE! 2X KO", HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 26, Palette.PAPER)

	draw_rect(inner, Palette.NAVY, false, 4.0)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	for b in _bursts:
		var t: float = clampf(float(b["age"]) / float(b["max_age"]), 0.0, 1.0)
		var col: Color = b["color"]
		col.a = 1.0 - t
		_fx_layer.draw_arc(b["pos"], lerpf(12.0, float(b["radius"]) * 1.4, t), 0.0, TAU, 20, col, 5.0 * (1.0 - t))
	for c in _callouts:
		var t: float = clampf(float(c["age"]) / float(c["max_age"]), 0.0, 1.0)
		var col: Color = c["color"]
		col.a = 1.0 - smoothstep(0.6, 1.0, t)
		var pos: Vector2 = (c["pos"] as Vector2) + Vector2(0.0, -44.0 * t)
		_fx_layer.draw_string(font, pos - Vector2(80.0, 0.0), str(c["text"]), HORIZONTAL_ALIGNMENT_CENTER, 160.0, 34, col)
