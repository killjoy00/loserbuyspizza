extends MinigameBase
class_name MinigameCrowdControl
## #58 Crowd Control!
## Spec: docs/games/058_crowd_control.md
## Lure a drone swarm behind you, then slice across a charged gate to blast nearby drones.
## Simultaneous gate hits split the blast points fairly.

enum PlayerState {
	ACTIVE,
	STUNNED,
}

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 45.0
const FINAL_SURGE_SEC: float = 15.0
const HERDING_PHASE_DURATION: float = ROUND_DURATION - FINAL_SURGE_SEC

const ARENA_INNER_WIDTH: float = 1520.0
const ARENA_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const SPAWN_RING_RADIUS: float = 220.0

const PLAYER_RADIUS: float = 38.0
const PLAYER_SPEED: float = 370.0
const BOOST_IMPULSE: float = 380.0
const BOOST_COOLDOWN: float = 1.35
const STUN_DURATION: float = 0.85
const SHIELD_DURATION: float = 1.5

const DRONE_RADIUS: float = 18.0
const DRONE_SPEED: float = 215.0
const MAX_DRONES: int = 28
const DRONE_SPAWN_INTERVAL: float = 0.65
const SURGE_SPAWN_MULT: float = 0.5
const DRONE_POINT: int = 1
const MEGA_GATE_MULT: int = 2

const ACTIVE_GATE_COUNT: int = 4
const GATE_LENGTH: float = 124.0
const GATE_TRIGGER_RADIUS: float = 34.0
const GATE_WALL_MARGIN: float = 140.0
const GATE_BLAST_RADIUS: float = 265.0
const SIMULTANEOUS_WINDOW_SEC: float = 0.12
const GATE_RESPAWN_SEC: float = 1.8
const MEGA_GATE_PULSE_HZ: float = 2.2
const BOT_MIN_HERD_TO_DETONATE: int = 3

var _arena_rect: Rect2 = Rect2(200, 160, ARENA_INNER_WIDTH, ARENA_INNER_HEIGHT)
var _elapsed: float = 0.0
var _drone_spawn_timer: float = 0.4
var _mega_spawned: bool = false

var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _drones: Array[Dictionary] = [] # [{pos: Vector2, vel: Vector2, wobble: float}]
var _gates: Array[Dictionary] = [] # [{pos, angle, mega, state, timer, trigger_seats}]

var _fx_layer: Node2D
var _shake_timer: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _bursts: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x58C0DE
	_elapsed = 0.0
	_drone_spawn_timer = 0.25
	_mega_spawned = false
	_shake_timer = 0.0
	_shake_offset = Vector2.ZERO
	_seat_order.clear()
	_players.clear()
	_drones.clear()
	_gates.clear()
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

	var spawns := ArenaController.ring_spawns(_arena_rect.get_center(), SPAWN_RING_RADIUS, active_seats.size())
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var seat_idx: int = int(seat["seat_index"])
		_seat_order.append(seat_idx)
		var mover := TopdownMover.new()
		mover.move_speed = PLAYER_SPEED
		mover.accel = 2600.0
		mover.friction = 2200.0
		mover.knockback_decay = 7.5

		var rig: CharacterRig = spawn_character_rig(seat, spawns[i])
		rig.visual_scale = 0.96

		_players[seat_idx] = {
			"seat_index": seat_idx,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"mover": mover,
			"state": PlayerState.ACTIVE,
			"pos": spawns[i],
			"facing": Vector2.RIGHT,
			"boost_cd": 0.0,
			"stun_timer": 0.0,
			"shield": SHIELD_DURATION,
			"bot_orbit_sign": 1.0 if (i % 2 == 0) else -1.0,
		}

	for _g in range(ACTIVE_GATE_COUNT):
		_gates.append(_make_gate(false))

	# Seed initial small drone swarm along edges so action starts immediately
	for _d in range(8):
		_spawn_drone()

	_sync_rigs()
	queue_redraw()
	_fx_layer.queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	for g in _gates:
		(g["trigger_seats"] as Array).erase(seat_index)

func _on_minigame_start() -> void:
	for seat_idx in _seat_order:
		(_players[seat_idx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_step_fx(delta)

	var in_surge: bool = _elapsed >= HERDING_PHASE_DURATION
	if in_surge and not _mega_spawned:
		_mega_spawned = true
		_gates.append(_make_gate(true))

	_step_drone_spawner(delta, in_surge)
	_step_players(delta)
	_separate_players()
	_step_drones(delta)
	_step_gates(delta)
	_sync_rigs()

	queue_redraw()
	_fx_layer.queue_redraw()


func _on_minigame_time_up() -> void:
	finish_with_current_scores()


func _step_drone_spawner(delta: float, in_surge: bool) -> void:
	if _drones.size() >= MAX_DRONES:
		return
	_drone_spawn_timer -= delta
	if _drone_spawn_timer <= 0.0:
		_drone_spawn_timer = DRONE_SPAWN_INTERVAL * (SURGE_SPAWN_MULT if in_surge else 1.0)
		_spawn_drone()


func _spawn_drone() -> void:
	var edge: int = rng.randi_range(0, 3)
	var pos := Vector2.ZERO
	match edge:
		0:
			pos = Vector2(rng.randf_range(_arena_rect.position.x + 30.0, _arena_rect.end.x - 30.0), _arena_rect.position.y + 26.0)
		1:
			pos = Vector2(rng.randf_range(_arena_rect.position.x + 30.0, _arena_rect.end.x - 30.0), _arena_rect.end.y - 26.0)
		2:
			pos = Vector2(_arena_rect.position.x + 26.0, rng.randf_range(_arena_rect.position.y + 30.0, _arena_rect.end.y - 30.0))
		_:
			pos = Vector2(_arena_rect.end.x - 26.0, rng.randf_range(_arena_rect.position.y + 30.0, _arena_rect.end.y - 30.0))

	_drones.append({
		"pos": pos,
		"vel": Vector2.ZERO,
		"wobble": rng.randf_range(0.0, TAU),
	})


func _step_players(delta: float) -> void:
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		p["boost_cd"] = maxf(0.0, float(p["boost_cd"]) - delta)
		p["shield"] = maxf(0.0, float(p["shield"]) - delta)
		var mover: TopdownMover = p["mover"]

		if int(p["state"]) == PlayerState.STUNNED:
			p["stun_timer"] = float(p["stun_timer"]) - delta
			var step_vec: Vector2 = mover.step(Vector2.ZERO, delta)
			p["pos"] = _clamp_pos((p["pos"] as Vector2) + step_vec, PLAYER_RADIUS)
			if float(p["stun_timer"]) <= 0.0:
				p["state"] = PlayerState.ACTIVE
				p["shield"] = SHIELD_DURATION
				(p["rig"] as CharacterRig).set_pose("idle")
			continue

		var inp: Dictionary = _read_player_input(p)
		var move_vec: Vector2 = inp["move"]
		var want_boost: bool = bool(inp["boost"])

		if move_vec.length() > 0.12:
			p["facing"] = move_vec.normalized()

		if want_boost and float(p["boost_cd"]) <= 0.0:
			var bdir: Vector2 = move_vec.normalized() if move_vec.length() > 0.15 else (p["facing"] as Vector2)
			mover.apply_impulse(bdir * BOOST_IMPULSE)
			p["boost_cd"] = BOOST_COOLDOWN
			(p["rig"] as CharacterRig).trigger_squash(Vector2(1.28, 0.76))
			_bursts.append({"pos": p["pos"], "radius": 30.0, "age": 0.0, "max_age": 0.24, "color": Palette.DARK_TEAL})

		var step_v: Vector2 = mover.step(move_vec, delta)
		p["pos"] = _clamp_pos((p["pos"] as Vector2) + step_v, PLAYER_RADIUS)


func _read_player_input(p: Dictionary) -> Dictionary:
	var seat_idx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return {
			"move": get_seat_move_vector(seat_idx),
			"boost": is_seat_just_pressed(seat_idx, "confirm"),
		}
	return bot_play(seat_idx, _compute_bot_input(p))


func _compute_bot_input(p: Dictionary) -> Dictionary:
	var pos: Vector2 = p["pos"]

	# Dodge imminent drone contact if unshielded
	var danger_push := Vector2.ZERO
	var near_drones: int = 0
	var closest_drone_pos := Vector2.ZERO
	var closest_drone_d: float = 99999.0
	for d in _drones:
		var dpos: Vector2 = d["pos"]
		var dist: float = pos.distance_to(dpos)
		if dist < closest_drone_d:
			closest_drone_d = dist
			closest_drone_pos = dpos
		if dist < GATE_BLAST_RADIUS * 0.95:
			near_drones += 1
		if dist < 96.0 and float(p["shield"]) <= 0.0:
			var away: Vector2 = (pos - dpos).normalized() if dist > 1.0 else Vector2.RIGHT
			danger_push += away * (96.0 - dist) / 96.0

	if danger_push.length() > 0.35:
		return {"move": danger_push.normalized(), "boost": danger_push.length() > 0.75}

	# Score every ready gate by (nearby drones * mult - distance penalty)
	var best_gate_pos := Vector2.ZERO
	var best_gate_val: float = -99999.0
	var best_gate_drones: int = 0
	for g in _gates:
		if str(g["state"]) != "READY":
			continue
		var gpos: Vector2 = g["pos"]
		var g_drones: int = 0
		for d in _drones:
			if gpos.distance_to(d["pos"]) <= GATE_BLAST_RADIUS:
				g_drones += 1
		var mult: float = float(MEGA_GATE_MULT) if bool(g["mega"]) else 1.0
		var val: float = float(g_drones) * mult * 140.0 - pos.distance_to(gpos) * 0.45
		if val > best_gate_val:
			best_gate_val = val
			best_gate_pos = gpos
			best_gate_drones = g_drones

	if (near_drones >= BOT_MIN_HERD_TO_DETONATE or best_gate_drones >= BOT_MIN_HERD_TO_DETONATE) and best_gate_val > -90000.0:
		var to_gate: Vector2 = best_gate_pos - pos
		return {
			"move": to_gate.normalized() if to_gate.length() > 8.0 else Vector2.ZERO,
			"boost": to_gate.length() < 240.0 and best_gate_drones >= 2,
		}

	# Otherwise orbit loosely near drones to herd a bigger tail
	if closest_drone_d < 90000.0:
		var to_d: Vector2 = (closest_drone_pos - pos).normalized()
		var tangent := Vector2(-to_d.y, to_d.x) * float(p["bot_orbit_sign"])
		var desired: Vector2 = (to_d * 0.35 + tangent * 0.85).normalized()
		return {"move": desired, "boost": false}

	return {"move": (_arena_rect.get_center() - pos).normalized(), "boost": false}


func _separate_players() -> void:
	var min_d: float = PLAYER_RADIUS * 1.9
	for i in range(_seat_order.size()):
		var a: Dictionary = _players[_seat_order[i]]
		for j in range(i + 1, _seat_order.size()):
			var b: Dictionary = _players[_seat_order[j]]
			var diff: Vector2 = (b["pos"] as Vector2) - (a["pos"] as Vector2)
			var dist: float = diff.length()
			if dist < min_d:
				var n: Vector2 = diff / dist if dist > 0.001 else Vector2.RIGHT
				var push: float = (min_d - dist) * 0.5
				a["pos"] = _clamp_pos((a["pos"] as Vector2) - n * push, PLAYER_RADIUS)
				b["pos"] = _clamp_pos((b["pos"] as Vector2) + n * push, PLAYER_RADIUS)


func _step_drones(delta: float) -> void:
	var hit_dist: float = PLAYER_RADIUS + DRONE_RADIUS - 6.0
	for i in range(_drones.size()):
		var d: Dictionary = _drones[i]
		var dpos: Vector2 = d["pos"]

		# Home toward nearest ACTIVE player
		var target_pos: Vector2 = _arena_rect.get_center()
		var best_d: float = 999999.0
		var target_seat: int = -1
		for seat_idx in _seat_order:
			var p: Dictionary = _players[seat_idx]
			if int(p["state"]) != PlayerState.ACTIVE:
				continue
			var dist: float = dpos.distance_to(p["pos"])
			if dist < best_d:
				best_d = dist
				target_pos = p["pos"]
				target_seat = seat_idx

		var steer: Vector2 = (target_pos - dpos).normalized() if best_d > 4.0 else Vector2.ZERO
		# Gentle drone-to-drone separation so swarms look like crisp clouds
		var sep := Vector2.ZERO
		for j in range(_drones.size()):
			if i == j:
				continue
			var diff: Vector2 = dpos - (_drones[j]["pos"] as Vector2)
			var ds: float = diff.length()
			if ds > 0.001 and ds < DRONE_RADIUS * 2.4:
				sep += (diff / ds) * (1.0 - ds / (DRONE_RADIUS * 2.4))

		var vel: Vector2 = (steer + sep * 0.85).normalized() * DRONE_SPEED
		d["vel"] = vel
		dpos = _clamp_pos(dpos + vel * delta, DRONE_RADIUS)
		d["pos"] = dpos

		# Check drone contact against ACTIVE unshielded players
		if target_seat >= 0:
			var tp: Dictionary = _players[target_seat]
			if float(tp["shield"]) <= 0.0 and dpos.distance_to(tp["pos"]) < hit_dist:
				tp["state"] = PlayerState.STUNNED
				tp["stun_timer"] = STUN_DURATION
				var away: Vector2 = ((tp["pos"] as Vector2) - dpos).normalized()
				(tp["mover"] as TopdownMover).apply_impulse(away * 260.0)
				(tp["rig"] as CharacterRig).set_pose("loss")
				(tp["rig"] as CharacterRig).trigger_squash(Vector2(1.26, 0.74))
				d["pos"] = _clamp_pos(dpos - away * 54.0, DRONE_RADIUS)
				_bursts.append({"pos": tp["pos"], "radius": 46.0, "age": 0.0, "max_age": 0.30, "color": Palette.RED})
				_callouts.append({"pos": (tp["pos"] as Vector2) - Vector2(0.0, 44.0), "text": "ZAPPED!", "color": Palette.RED, "age": 0.0, "max_age": 0.75})


func _step_gates(delta: float) -> void:
	for i in range(_gates.size()):
		var g: Dictionary = _gates[i]
		var st: String = str(g["state"])

		if st == "COOLDOWN":
			g["timer"] = float(g["timer"]) - delta
			if float(g["timer"]) <= 0.0:
				_gates[i] = _make_gate(bool(g["mega"]))
			continue

		# Check ACTIVE players crossing READY or ARMED gate
		var gpos: Vector2 = g["pos"]
		var ang: float = float(g["angle"])
		var half_seg := Vector2(cos(ang), sin(ang)) * (GATE_LENGTH * 0.5)
		var p1: Vector2 = gpos - half_seg
		var p2: Vector2 = gpos + half_seg

		for seat_idx in _seat_order:
			var p: Dictionary = _players[seat_idx]
			if int(p["state"]) != PlayerState.ACTIVE:
				continue
			if _dist_point_to_segment(p["pos"], p1, p2) <= GATE_TRIGGER_RADIUS:
				var triggers: Array = g["trigger_seats"]
				if not triggers.has(seat_idx):
					triggers.append(seat_idx)
				if st == "READY":
					g["state"] = "ARMED"
					g["timer"] = SIMULTANEOUS_WINDOW_SEC
					st = "ARMED"

		if st == "ARMED":
			g["timer"] = float(g["timer"]) - delta
			if float(g["timer"]) <= 0.0:
				_detonate_gate(g)


func _detonate_gate(g: Dictionary) -> void:
	var gpos: Vector2 = g["pos"]
	var triggers: Array = g["trigger_seats"]
	var survivors: Array[Dictionary] = []
	var blasted: int = 0
	for d in _drones:
		if gpos.distance_to(d["pos"]) <= GATE_BLAST_RADIUS:
			blasted += 1
			_bursts.append({"pos": d["pos"], "radius": 26.0, "age": 0.0, "max_age": 0.28, "color": Palette.RED})
		else:
			survivors.append(d)
	_drones = survivors

	var mult: int = MEGA_GATE_MULT if bool(g["mega"]) else 1
	var total_pts: int = blasted * DRONE_POINT * mult
	if total_pts > 0 and not triggers.is_empty():
		var n: int = triggers.size()
		var base_share: int = int(total_pts / n)
		var rem: int = total_pts % n
		for k in range(n):
			var seat_idx: int = int(triggers[k])
			var share: int = base_share + (1 if k < rem else 0)
			if share > 0:
				add_seat_score(seat_idx, share)
				(_players[seat_idx]["rig"] as CharacterRig).trigger_squash(Vector2(0.84, 1.24))

		var tag_txt: String = "SPLIT +%d!" % total_pts if n > 1 else "+%d!" % total_pts
		_callouts.append({
			"pos": gpos - Vector2(0.0, 24.0),
			"text": tag_txt,
			"color": Palette.RED if bool(g["mega"]) else Palette.DARK_TEAL,
			"age": 0.0,
			"max_age": 0.95,
		})
		_shake_timer = 0.20

	_bursts.append({
		"pos": gpos,
		"radius": GATE_BLAST_RADIUS * 0.72,
		"age": 0.0,
		"max_age": 0.36,
		"color": Palette.RED if bool(g["mega"]) else Palette.MUSTARD,
	})

	g["state"] = "COOLDOWN"
	g["timer"] = GATE_RESPAWN_SEC
	g["trigger_seats"] = []


func _make_gate(is_mega: bool) -> Dictionary:
	var pos := _arena_rect.get_center()
	if not is_mega:
		for _attempt in range(18):
			var cand := Vector2(
				rng.randf_range(_arena_rect.position.x + GATE_WALL_MARGIN, _arena_rect.end.x - GATE_WALL_MARGIN),
				rng.randf_range(_arena_rect.position.y + GATE_WALL_MARGIN, _arena_rect.end.y - GATE_WALL_MARGIN)
			)
			var clear: bool = true
			for other in _gates:
				if cand.distance_to(other["pos"]) < 240.0:
					clear = false
					break
			if clear:
				pos = cand
				break
	else:
		pos = _arena_rect.get_center() + Vector2(rng.randf_range(-160.0, 160.0), rng.randf_range(-90.0, 90.0))

	return {
		"pos": pos,
		"angle": rng.randf_range(0.0, PI),
		"mega": is_mega,
		"state": "READY",
		"timer": 0.0,
		"trigger_seats": [],
	}


func _dist_point_to_segment(pt: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq < 0.0001:
		return pt.distance_to(a)
	var t: float = clampf((pt - a).dot(ab) / len_sq, 0.0, 1.0)
	return pt.distance_to(a + ab * t)


func _clamp_pos(pos: Vector2, pad: float) -> Vector2:
	return Vector2(
		clampf(pos.x, _arena_rect.position.x + pad, _arena_rect.end.x - pad),
		clampf(pos.y, _arena_rect.position.y + pad, _arena_rect.end.y - pad)
	)


func _step_fx(delta: float) -> void:
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var mag: float = 7.0 * (_shake_timer / 0.20)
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
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		var rig: CharacterRig = p["rig"]
		var pos: Vector2 = (p["pos"] as Vector2) + _shake_offset
		rig.position = pos
		rig.z_index = ArenaController.character_z(pos.y)
		if int(p["state"]) == PlayerState.STUNNED:
			rig.modulate = Color(1.0, 0.65, 0.65, 1.0)
		elif float(p["shield"]) > 0.0:
			rig.modulate = Color(1.0, 1.0, 1.0, 0.85)
		else:
			rig.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var font: Font = Palette.get_display_font()
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var outer: Rect2 = _arena_rect.grow(WALL_PAD)
	outer.position += _shake_offset
	var inner := Rect2(_arena_rect.position + _shake_offset, _arena_rect.size)

	draw_rect(outer, Palette.DARK_TEAL, true)
	draw_rect(outer, Palette.NAVY, false, 5.0)
	draw_rect(inner, Palette.PAPER, true)

	# Blueprint floor grid
	var grid_col := Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.08)
	var step: float = 76.0
	var gx: float = inner.position.x + step
	while gx < inner.end.x:
		draw_line(Vector2(gx, inner.position.y), Vector2(gx, inner.end.y), grid_col, 1.5)
		gx += step
	var gy: float = inner.position.y + step
	while gy < inner.end.y:
		draw_line(Vector2(inner.position.x, gy), Vector2(inner.end.x, gy), grid_col, 1.5)
		gy += step

	# Draw Charged Gates
	for g in _gates:
		var st: String = str(g["state"])
		if st == "COOLDOWN":
			continue
		var gpos: Vector2 = (g["pos"] as Vector2) + _shake_offset
		var ang: float = float(g["angle"])
		var is_mega: bool = bool(g["mega"])
		var half_seg := Vector2(cos(ang), sin(ang)) * (GATE_LENGTH * 0.5)
		var p1: Vector2 = gpos - half_seg
		var p2: Vector2 = gpos + half_seg

		# Blast preview halo
		var halo_col: Color = Color(Palette.RED.r, Palette.RED.g, Palette.RED.b, 0.10) if is_mega else Color(Palette.MUSTARD.r, Palette.MUSTARD.g, Palette.MUSTARD.b, 0.09)
		draw_circle(gpos, GATE_BLAST_RADIUS * 0.45, halo_col)

		var beam_col: Color = Palette.RED if (is_mega and sin(_elapsed * TAU * flash_hz(MEGA_GATE_PULSE_HZ)) >= 0.0) else Palette.MUSTARD
		if st == "ARMED":
			beam_col = Palette.PAPER
		draw_line(p1, p2, Palette.NAVY, 16.0)
		draw_line(p1, p2, beam_col, 9.0)

		# Twin pylons
		for ep in [p1, p2]:
			draw_circle(ep, 16.0, Palette.RED if is_mega else Palette.DARK_TEAL)
			draw_arc(ep, 16.0, 0.0, TAU, 16, Palette.NAVY, 3.5)

		if is_mega:
			var badge := Rect2(gpos + Vector2(-34.0, -34.0), Vector2(68.0, 26.0))
			draw_rect(badge, Palette.RED, true)
			draw_rect(badge, Palette.NAVY, false, 2.5)
			draw_string(font, Vector2(badge.position.x, badge.position.y + 21.0), "2X", HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 22, Palette.PAPER)

	# Draw Swarm Drones (crisp Navy-outlined Red diamond drones)
	for d in _drones:
		var dpos: Vector2 = (d["pos"] as Vector2) + _shake_offset
		var vel: Vector2 = d["vel"]
		var fwd: Vector2 = vel.normalized() if vel.length() > 1.0 else Vector2.RIGHT
		var side := Vector2(-fwd.y, fwd.x)
		var poly := PackedVector2Array([
			dpos + fwd * 20.0,
			dpos + side * 13.0 - fwd * 4.0,
			dpos - fwd * 14.0,
			dpos - side * 13.0 - fwd * 4.0,
		])
		draw_colored_polygon(poly, Palette.RED)
		var closed := PackedVector2Array(poly)
		closed.append(poly[0])
		draw_polyline(closed, Palette.NAVY, 3.0)
		draw_circle(dpos + fwd * 4.0, 4.0, Palette.MUSTARD)

	# Player shield rings on floor
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		if float(p["shield"]) > 0.0:
			var pos: Vector2 = (p["pos"] as Vector2) + _shake_offset
			draw_arc(pos + Vector2(0.0, 14.0), 50.0, 0.0, TAU, 24, Color(Palette.LIGHT_TEAL.r, Palette.LIGHT_TEAL.g, Palette.LIGHT_TEAL.b, 0.7), 4.0)

	if _elapsed >= HERDING_PHASE_DURATION:
		var pill := Rect2(Vector2(inner.position.x + 14.0, inner.position.y + 10.0), Vector2(240.0, 42.0))
		draw_rect(pill, Palette.RED, true)
		draw_rect(pill, Palette.NAVY, false, 3.0)
		draw_string(font, Vector2(pill.position.x, pill.position.y + 31.0), "SWARM SURGE! 2X GATE", HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 24, Palette.PAPER)

	draw_rect(inner, Palette.NAVY, false, 4.0)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	for b in _bursts:
		var t: float = clampf(float(b["age"]) / float(b["max_age"]), 0.0, 1.0)
		var col: Color = b["color"]
		col.a = 1.0 - t
		var r: float = lerpf(12.0, float(b["radius"]) * 1.4, t)
		_fx_layer.draw_arc(b["pos"], r, 0.0, TAU, 28, col, 6.0 * (1.0 - t))

	for c in _callouts:
		var t: float = clampf(float(c["age"]) / float(c["max_age"]), 0.0, 1.0)
		var col: Color = c["color"]
		col.a = 1.0 - smoothstep(0.6, 1.0, t)
		var pos: Vector2 = (c["pos"] as Vector2) + Vector2(0.0, -48.0 * t)
		_fx_layer.draw_string(font, pos - Vector2(90.0, 0.0), str(c["text"]), HORIZONTAL_ALIGNMENT_CENTER, 180.0, 36, col)
