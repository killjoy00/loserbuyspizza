extends MinigameBase
class_name MinigameLastFloat
## #5 Last Float!
## Format: Free-for-all | Genre: Survival | Players: 2-8 | Duration: 45s
## Rule: Roll into people to bump them off a floating platform. Fallen players steer a wave
## back at the pack, then splash back in. Score a point per ring-out.
## Playtest note: Start here. The stick does everything and the first person overboard
## gets the next big laugh.

enum PlayerState {
	ON_PLATFORM,
	FALLING,
	WAVE_AIM,
	WAVE_SURGE,
	SPLASH_IN,
}

const FINAL_ESCALATION_SEC: float = 15.0
const WARNING_FLASH_HZ: float = 2.5
const Y_SQUASH: float = 0.78
const MIN_RADIUS: float = 175.0
const PLAYER_COLLISION_RADIUS: float = 48.0
const ROLL_ACCEL: float = 1350.0
const ROLL_MAX_SPEED: float = 470.0
const ROLL_DRAG: float = 2.6
const DASH_IMPULSE: float = 430.0
const DASH_COOLDOWN: float = 1.15
const BUMP_CREDIT_WINDOW: float = 3.5

const FALL_DURATION: float = 0.45
const WAVE_AIM_DURATION: float = 2.1
const WAVE_SURGE_DURATION: float = 0.92
const SPLASH_IN_DURATION: float = 0.55
const SPAWN_SHIELD_DURATION: float = 1.0

var round_seed: int = 0
var _center: Vector2 = Vector2(960.0, 520.0)
var _start_radius: float = 385.0
var _current_radius: float = 385.0
var _elapsed: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _rng := RandomNumberGenerator.new()
var _fx_layer: Node2D

# seat_index -> Dictionary state record
var _players: Dictionary = {}
# Active waves surging across the deck: [{owner, pos, dir, speed, width, life, max_life, hit_seats}]
var _waves: Array[Dictionary] = []
# Flat screen-print cutout bursts & callouts
var _bursts: Array[Dictionary] = [] # [{pos, radius, life, max_life, kind}]
var _callouts: Array[Dictionary] = [] # [{pos, text, color, life, max_life}]


func _on_minigame_setup() -> void:
	if round_seed != 0:
		_rng.seed = round_seed
	else:
		_rng.randomize()
	if _fx_layer == null:
		_fx_layer = Node2D.new()
		_fx_layer.z_index = ArenaController.Z_EFFECTS
		_fx_layer.draw.connect(_draw_fx)
		add_child(_fx_layer)
	var arena := ArenaController.playable_rect(get_viewport_rect().size, 80.0)
	_center = arena.get_center() + Vector2(0.0, 12.0)

	# Scale starting float slightly by headcount so 2p feels tight and 8p has breathing room
	var count: int = maxi(2, active_seats.size())
	_start_radius = clampf(320.0 + float(count - 2) * 14.0, 320.0, 405.0)
	_current_radius = _start_radius
	_elapsed = 0.0
	_players.clear()
	_waves.clear()
	_bursts.clear()
	_callouts.clear()

	var spawn_r: float = _start_radius * 0.56
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var sidx: int = int(seat["seat_index"])
		var angle: float = -PI * 0.5 + TAU * float(i) / float(count)
		var local_pos := Vector2(cos(angle), sin(angle)) * spawn_r
		var world_pos := _deck_to_world(local_pos)

		var rig: CharacterRig = spawn_character_rig(seat, world_pos)
		rig.visual_scale = 0.96 # Keeps neutral sprite height ~134px at 1080p (>= 12% check)

		_players[sidx] = {
			"seat": seat,
			"seat_index": sidx,
			"character_id": str(seat.get("character_id", "bolt")),
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"state": PlayerState.ON_PLATFORM,
			"state_timer": 0.0,
			"deck_pos": local_pos, # In circular platform coordinates (before Y_SQUASH)
			"vel": Vector2.ZERO,
			"dash_cd": 0.0,
			"shield": 0.0,
			"last_bumped_by": -1,
			"last_bump_time": -99.0,
			"wave_angle": angle,
			"splash_from": local_pos,
			"splash_to": Vector2.ZERO,
		}

	_sync_all_rig_transforms()
	queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	_waves.assign(_waves.filter(func(w: Dictionary) -> bool: return int(w["owner"]) != seat_index))
	for p in _players.values():
		if int(p["last_bumped_by"]) == seat_index:
			p["last_bumped_by"] = -1

func _on_minigame_start() -> void:
	for p in _players.values():
		var rig: CharacterRig = p["rig"]
		rig.trigger_squash(Vector2(1.18, 0.84))


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	var total_dur: float = float(meta.duration_sec) if meta else 45.0
	var progress: float = clampf(_elapsed / maxf(1.0, total_dur), 0.0, 1.0)
	# Gentle shrink early, faster tension in the last third
	var shrink_curve: float = pow(progress, 1.25)
	_current_radius = lerpf(_start_radius, MIN_RADIUS, shrink_curve)

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)

	_step_players(delta)
	_resolve_player_collisions()
	_step_waves(delta)
	_step_fx(delta)
	_sync_all_rig_transforms()
	queue_redraw()
	if _fx_layer:
		_fx_layer.queue_redraw()


func _on_minigame_time_up() -> void:
	finish_with_current_scores()


func _step_players(delta: float) -> void:
	for sidx in _players.keys():
		var p: Dictionary = _players[sidx]
		p["dash_cd"] = maxf(0.0, float(p["dash_cd"]) - delta)
		p["shield"] = maxf(0.0, float(p["shield"]) - delta)

		match int(p["state"]):
			PlayerState.ON_PLATFORM:
				_step_on_platform(p, delta)
			PlayerState.FALLING:
				_step_falling(p, delta)
			PlayerState.WAVE_AIM:
				_step_wave_aim(p, delta)
			PlayerState.WAVE_SURGE:
				_step_wave_wait(p, delta)
			PlayerState.SPLASH_IN:
				_step_splash_in(p, delta)


func _step_on_platform(p: Dictionary, delta: float) -> void:
	var input_vec: Vector2 = _get_sumo_input(p)
	var vel: Vector2 = p["vel"]

	if input_vec.length_squared() > 0.01:
		vel += input_vec * ROLL_ACCEL * delta
		if vel.length() > ROLL_MAX_SPEED:
			# Preserve excess knockback momentum while capping self-propelled top speed
			var excess: float = vel.length() - ROLL_MAX_SPEED
			vel = vel.normalized() * (ROLL_MAX_SPEED + excess * exp(-5.0 * delta))
	else:
		vel = vel.move_toward(Vector2.ZERO, vel.length() * ROLL_DRAG * delta + 180.0 * delta)

	# Optional A-button bump lunge (stick alone still plays the entire game cleanly)
	if _wants_dash(p, input_vec) and float(p["dash_cd"]) <= 0.0:
		var dash_dir: Vector2 = input_vec.normalized() if input_vec.length() > 0.1 else (vel.normalized() if vel.length() > 20.0 else Vector2.RIGHT)
		vel += dash_dir * DASH_IMPULSE
		p["dash_cd"] = DASH_COOLDOWN
		(p["rig"] as CharacterRig).trigger_squash(Vector2(1.28, 0.76))

	var pos: Vector2 = p["deck_pos"] + vel * delta
	p["vel"] = vel
	p["deck_pos"] = pos

	# Check ring-out!
	if pos.length() > _current_radius + 10.0:
		_trigger_ring_out(p)


func _trigger_ring_out(p: Dictionary) -> void:
	var victim_idx: int = int(p["seat_index"])
	var pos: Vector2 = p["deck_pos"]
	p["state"] = PlayerState.FALLING
	p["state_timer"] = FALL_DURATION
	p["wave_angle"] = atan2(pos.y, pos.x)
	p["vel"] = pos.normalized() * 140.0

	var rig: CharacterRig = p["rig"]
	rig.set_pose("loss")
	rig.trigger_squash(Vector2(0.72, 1.32))

	var splash_world := _deck_to_world(pos)
	_spawn_burst(splash_world, 84.0, "splash")
	_trigger_shake(0.18, 9.0)

	# Credit ring-out score to whoever last bumped/waved this player within the credit window
	var attacker_idx: int = int(p["last_bumped_by"])
	var bump_age: float = _elapsed - float(p["last_bump_time"])
	if attacker_idx != -1 and attacker_idx != victim_idx and bump_age <= BUMP_CREDIT_WINDOW:
		add_seat_score(attacker_idx, 1)
		var attacker_data := Palette.get_character(str(_players[attacker_idx]["character_id"]))
		_spawn_callout(splash_world + Vector2(0, -48), "P%d +1!" % (attacker_idx + 1), attacker_data.color)
		if _players.has(attacker_idx):
			(_players[attacker_idx]["rig"] as CharacterRig).trigger_squash(Vector2(1.25, 0.8))
	else:
		_spawn_callout(splash_world + Vector2(0, -48), "SPLASH!", Palette.RED)

	p["last_bumped_by"] = -1


func _step_falling(p: Dictionary, delta: float) -> void:
	p["state_timer"] = float(p["state_timer"]) - delta
	p["deck_pos"] = p["deck_pos"] + p["vel"] * delta * 0.55
	if float(p["state_timer"]) <= 0.0:
		p["state"] = PlayerState.WAVE_AIM
		p["state_timer"] = WAVE_AIM_DURATION


func _step_wave_aim(p: Dictionary, delta: float) -> void:
	p["state_timer"] = float(p["state_timer"]) - delta
	var angle: float = float(p["wave_angle"])
	var steer: Vector2 = _get_wave_aim_input(p)

	if steer.length() > 0.2:
		# Steer around the water perimeter directly toward where the stick points
		var desired_angle: float = atan2(steer.y, steer.x)
		var diff: float = wrapf(desired_angle - angle, -PI, PI)
		angle += clampf(diff, -3.4 * delta, 3.4 * delta)
	p["wave_angle"] = angle

	var orbit_r: float = _current_radius + 92.0
	p["deck_pos"] = Vector2(cos(angle), sin(angle)) * orbit_r

	var fire_early: bool = false
	if not bool(p["is_bot"]):
		fire_early = is_seat_action_just_pressed(int(p["seat_index"]))
	elif float(p["state_timer"]) < 0.75:
		fire_early = true

	if fire_early or float(p["state_timer"]) <= 0.0:
		_launch_revenge_wave(p)


func _launch_revenge_wave(p: Dictionary) -> void:
	var owner_idx: int = int(p["seat_index"])
	var angle: float = float(p["wave_angle"])
	var start_pos: Vector2 = Vector2(cos(angle), sin(angle)) * (_current_radius + 68.0)
	var surge_dir: Vector2 = (-start_pos).normalized()

	_waves.append({
		"owner": owner_idx,
		"color": Palette.get_character(str(p["character_id"])).color,
		"deck_pos": start_pos,
		"dir": surge_dir,
		"speed": (_current_radius * 2.35) / WAVE_SURGE_DURATION,
		"half_width": 96.0,
		"life": WAVE_SURGE_DURATION,
		"max_life": WAVE_SURGE_DURATION,
		"hit_seats": {},
	})

	p["state"] = PlayerState.WAVE_SURGE
	p["state_timer"] = WAVE_SURGE_DURATION * 0.78
	_spawn_burst(_deck_to_world(start_pos), 70.0, "splash")
	_trigger_shake(0.14, 7.0)


func _step_wave_wait(p: Dictionary, delta: float) -> void:
	p["state_timer"] = float(p["state_timer"]) - delta
	if float(p["state_timer"]) <= 0.0:
		p["state"] = PlayerState.SPLASH_IN
		p["state_timer"] = SPLASH_IN_DURATION
		p["splash_from"] = p["deck_pos"]
		# Land safely inside the current shrinking float
		var land_angle: float = float(p["wave_angle"]) + PI + _rng.randf_range(-0.45, 0.45)
		var land_r: float = _current_radius * _rng.randf_range(0.15, 0.42)
		p["splash_to"] = Vector2(cos(land_angle), sin(land_angle)) * land_r


func _step_splash_in(p: Dictionary, delta: float) -> void:
	p["state_timer"] = float(p["state_timer"]) - delta
	var t: float = clampf(1.0 - float(p["state_timer"]) / SPLASH_IN_DURATION, 0.0, 1.0)
	p["deck_pos"] = (p["splash_from"] as Vector2).lerp(p["splash_to"] as Vector2, t)
	if float(p["state_timer"]) <= 0.0:
		p["state"] = PlayerState.ON_PLATFORM
		p["vel"] = Vector2.ZERO
		p["shield"] = SPAWN_SHIELD_DURATION
		p["last_bumped_by"] = -1
		var rig: CharacterRig = p["rig"]
		rig.set_pose("idle")
		rig.trigger_squash(Vector2(1.3, 0.74))
		_spawn_burst(_deck_to_world(p["deck_pos"]), 58.0, "splash")


func _resolve_player_collisions() -> void:
	var on_deck: Array[Dictionary] = []
	for p in _players.values():
		if int(p["state"]) == PlayerState.ON_PLATFORM:
			on_deck.append(p)

	var min_dist: float = PLAYER_COLLISION_RADIUS * 2.0
	for i in range(on_deck.size()):
		for j in range(i + 1, on_deck.size()):
			var a: Dictionary = on_deck[i]
			var b: Dictionary = on_deck[j]
			var pa: Vector2 = a["deck_pos"]
			var pb: Vector2 = b["deck_pos"]
			var delta_pos: Vector2 = pb - pa
			var dist: float = delta_pos.length()
			if dist < min_dist and dist > 0.001:
				var normal: Vector2 = delta_pos / dist
				var overlap: float = (min_dist - dist) * 0.52
				a["deck_pos"] = pa - normal * overlap
				b["deck_pos"] = pb + normal * overlap

				var va: Vector2 = a["vel"]
				var vb: Vector2 = b["vel"]
				var rel_speed: float = (va - vb).dot(normal)
				if rel_speed > -40.0:
					var speed_a: float = va.length()
					var speed_b: float = vb.length()
					var base_kick: float = maxf(260.0, absf(rel_speed) * 1.15)
					# Faster charger sends the slower rival flying farther
					var ratio_a: float = clampf((speed_b + 120.0) / (speed_a + 120.0), 0.55, 1.75)
					var ratio_b: float = clampf((speed_a + 120.0) / (speed_b + 120.0), 0.55, 1.75)

					if float(a["shield"]) <= 0.0:
						a["vel"] = va - normal * (base_kick * ratio_a)
						a["last_bumped_by"] = int(b["seat_index"])
						a["last_bump_time"] = _elapsed
					if float(b["shield"]) <= 0.0:
						b["vel"] = vb + normal * (base_kick * ratio_b)
						b["last_bumped_by"] = int(a["seat_index"])
						b["last_bump_time"] = _elapsed

					(a["rig"] as CharacterRig).trigger_squash(Vector2(0.76, 1.24))
					(b["rig"] as CharacterRig).trigger_squash(Vector2(0.76, 1.24))
					var hit_world := _deck_to_world((pa + pb) * 0.5)
					_spawn_burst(hit_world, 54.0, "bump")
					_trigger_shake(0.1, 6.0)


func _step_waves(delta: float) -> void:
	for i in range(_waves.size() - 1, -1, -1):
		var w: Dictionary = _waves[i]
		w["life"] = float(w["life"]) - delta
		w["deck_pos"] = (w["deck_pos"] as Vector2) + (w["dir"] as Vector2) * float(w["speed"]) * delta

		var w_pos: Vector2 = w["deck_pos"]
		var w_dir: Vector2 = w["dir"]
		var w_perp := Vector2(-w_dir.y, w_dir.x)
		var owner_idx: int = int(w["owner"])
		var hit_seats: Dictionary = w["hit_seats"]

		for sidx in _players.keys():
			if int(sidx) == owner_idx or hit_seats.has(sidx):
				continue
			var p: Dictionary = _players[sidx]
			if int(p["state"]) != PlayerState.ON_PLATFORM or float(p["shield"]) > 0.0:
				continue
			var rel: Vector2 = (p["deck_pos"] as Vector2) - w_pos
			var along: float = absf(rel.dot(w_dir))
			var across: float = absf(rel.dot(w_perp))
			if along < 46.0 and across < float(w["half_width"]):
				hit_seats[sidx] = true
				p["vel"] = (p["vel"] as Vector2) + w_dir * 640.0
				p["last_bumped_by"] = owner_idx
				p["last_bump_time"] = _elapsed
				(p["rig"] as CharacterRig).trigger_squash(Vector2(1.3, 0.72))
				_spawn_burst(_deck_to_world(p["deck_pos"]), 62.0, "bump")
				_trigger_shake(0.12, 8.0)

		if float(w["life"]) <= 0.0:
			_waves.remove_at(i)


func _step_fx(delta: float) -> void:
	for i in range(_bursts.size() - 1, -1, -1):
		_bursts[i]["life"] = float(_bursts[i]["life"]) - delta
		if float(_bursts[i]["life"]) <= 0.0:
			_bursts.remove_at(i)

	for i in range(_callouts.size() - 1, -1, -1):
		_callouts[i]["life"] = float(_callouts[i]["life"]) - delta
		_callouts[i]["pos"] = (_callouts[i]["pos"] as Vector2) + Vector2(0.0, -55.0 * delta)
		if float(_callouts[i]["life"]) <= 0.0:
			_callouts.remove_at(i)


func _sync_all_rig_transforms() -> void:
	var shake_offset := Vector2.ZERO
	if _shake_timer > 0.0:
		shake_offset = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * _shake_strength

	for p in _players.values():
		var rig: CharacterRig = p["rig"]
		var deck_pos: Vector2 = p["deck_pos"]
		var world_pos: Vector2 = _deck_to_world(deck_pos) + shake_offset
		var st: int = int(p["state"])

		match st:
			PlayerState.ON_PLATFORM:
				rig.visible = true
				rig.position = world_pos + Vector2(0.0, -28.0)
				rig.z_index = ArenaController.character_z(world_pos.y)
			PlayerState.FALLING:
				var fall_t: float = clampf(1.0 - float(p["state_timer"]) / FALL_DURATION, 0.0, 1.0)
				rig.visible = true
				rig.position = world_pos + Vector2(0.0, lerpf(-28.0, 44.0, fall_t))
				rig.z_index = ArenaController.Z_FALLEN
			PlayerState.WAVE_AIM:
				rig.visible = true
				rig.position = world_pos + Vector2(0.0, -8.0)
				rig.z_index = ArenaController.Z_FOREGROUND
			PlayerState.WAVE_SURGE:
				rig.visible = false
			PlayerState.SPLASH_IN:
				var t: float = clampf(1.0 - float(p["state_timer"]) / SPLASH_IN_DURATION, 0.0, 1.0)
				var arc_h: float = sin(t * PI) * 210.0
				rig.visible = true
				rig.position = world_pos + Vector2(0.0, -28.0 - arc_h)
				rig.z_index = ArenaController.Z_AIRBORNE


func _get_sumo_input(p: Dictionary) -> Vector2:
	var sidx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return get_seat_move_vector(sidx)
	return bot_play(sidx, _bot_sumo_move(p))


func _bot_sumo_move(p: Dictionary) -> Vector2:
	var sidx: int = int(p["seat_index"])
	# Smart sumo bot: stay on the shrinking float, hunt rivals closest to the rim
	var my_pos: Vector2 = p["deck_pos"]
	if my_pos.length() > _current_radius * 0.70:
		return (-my_pos).normalized()

	var best_target: Vector2 = Vector2.ZERO
	var best_score: float = -INF
	for other in _players.values():
		if int(other["seat_index"]) == sidx or int(other["state"]) != PlayerState.ON_PLATFORM:
			continue
		var opos: Vector2 = other["deck_pos"]
		var edge_bonus: float = opos.length() * 1.35
		var dist_pen: float = my_pos.distance_to(opos) * 0.85
		var sc: float = edge_bonus - dist_pen
		if sc > best_score:
			best_score = sc
			best_target = opos

	if best_score > -INF:
		return (best_target - my_pos).normalized()
	return (-my_pos).normalized() if my_pos.length() > 30.0 else Vector2.ZERO


func _wants_dash(p: Dictionary, input_vec: Vector2) -> bool:
	var sidx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return is_seat_action_just_pressed(sidx)
	return bot_play(sidx, _bot_wants_dash(p, input_vec))


func _bot_wants_dash(p: Dictionary, input_vec: Vector2) -> bool:
	var sidx: int = int(p["seat_index"])
	# Bot dashes if a rival is right in front of it and bot is not near the edge
	var my_pos: Vector2 = p["deck_pos"]
	if my_pos.length() > _current_radius * 0.62 or input_vec.length() < 0.2:
		return false
	for other in _players.values():
		if int(other["seat_index"]) == sidx or int(other["state"]) != PlayerState.ON_PLATFORM:
			continue
		var d: float = my_pos.distance_to(other["deck_pos"])
		if d < 165.0 and (other["deck_pos"] - my_pos).normalized().dot(input_vec.normalized()) > 0.7:
			return true
	return false


func _get_wave_aim_input(p: Dictionary) -> Vector2:
	var sidx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return get_seat_move_vector(sidx)
	return bot_play(sidx, _bot_wave_aim(p))


func _bot_wave_aim(p: Dictionary) -> Vector2:
	var sidx: int = int(p["seat_index"])
	# Bot aims its revenge wave from the side that sweeps straight through a rival toward the far edge
	var best_pos: Vector2 = Vector2.ZERO
	var max_edge: float = -1.0
	for other in _players.values():
		if int(other["seat_index"]) == sidx or int(other["state"]) != PlayerState.ON_PLATFORM:
			continue
		var opos: Vector2 = other["deck_pos"]
		if opos.length() > max_edge:
			max_edge = opos.length()
			best_pos = opos
	if max_edge > 10.0:
		# Stand opposite the rival's closest edge so the inward wave blasts them off!
		return (-best_pos).normalized()
	return Vector2.RIGHT


func _deck_to_world(deck_pos: Vector2) -> Vector2:
	return _center + Vector2(deck_pos.x, deck_pos.y * Y_SQUASH)


func _spawn_burst(world_pos: Vector2, radius: float, kind: String) -> void:
	_bursts.append({
		"pos": world_pos,
		"radius": radius,
		"life": 0.28,
		"max_life": 0.28,
		"kind": kind,
	})


func _spawn_callout(world_pos: Vector2, text: String, col: Color) -> void:
	_callouts.append({
		"pos": world_pos,
		"text": text,
		"color": col,
		"life": 0.95,
		"max_life": 0.95,
	})


func _trigger_shake(duration: float, strength: float) -> void:
	_shake_timer = maxf(_shake_timer, duration)
	_shake_strength = maxf(_shake_strength, strength)


func _draw() -> void:
	var vp := get_viewport_rect().size

	# 1. Flat screen-printed water background (Palette.WATER used strictly for water)
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.WATER, true)
	_draw_water_stripes(vp)

	# 2. Floating platform (isometric depth rim + calm paper top + danger edge stripe)
	_draw_floating_platform()

	# 3. Sumo rolling rings & wave aim telegraph markers
	_draw_player_floor_markers()

	# 4. Active surging revenge waves
	_draw_revenge_waves()


func _draw_water_stripes(vp: Vector2) -> void:
	var ripple_col := Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.32)
	var drift: float = fmod(_elapsed * 32.0, 180.0)
	for row in range(1, 10):
		var y: float = float(row) * (vp.y / 10.0)
		var row_offset: float = drift if row % 2 == 0 else -drift
		for col in range(-1, 12):
			var x: float = float(col) * 180.0 + row_offset
			draw_line(Vector2(x, y), Vector2(x + 64.0, y), ripple_col, 4.0)


func _draw_floating_platform() -> void:
	var r: float = _current_radius
	var rim_height: float = 34.0
	var segments: int = 48

	# Water foam ring outside the float
	var foam_pts := _make_ellipse_points(_center + Vector2(0, rim_height + 4.0), r + 16.0, (r + 16.0) * Y_SQUASH, segments)
	draw_polyline(foam_pts, Palette.PAPER, 5.0, true)

	# Isometric vertical side wall (Red/Mustard warning rim when small, Dark Teal normally; <= 3 Hz)
	var low_time: bool = time_remaining <= FINAL_ESCALATION_SEC
	var flash_on: bool = fmod(_elapsed * flash_hz(WARNING_FLASH_HZ), 1.0) < 0.5
	var wall_col: Color = Palette.RED if (low_time and flash_on) else Palette.DARK_TEAL
	var side_poly := PackedVector2Array()
	var half_segs: int = segments >> 1
	for i in range(0, half_segs + 1):
		var a: float = float(i) * (PI / float(half_segs))
		side_poly.append(_center + Vector2(cos(a) * r, sin(a) * r * Y_SQUASH))
	for i in range(half_segs, -1, -1):
		var a: float = float(i) * (PI / float(half_segs))
		side_poly.append(_center + Vector2(cos(a) * r, sin(a) * r * Y_SQUASH + rim_height))
	draw_colored_polygon(side_poly, wall_col)
	var side_outline := side_poly.duplicate()
	side_outline.append(side_poly[0])
	draw_polyline(side_outline, Palette.NAVY, 6.0, true)

	# Calm walkable PAPER top surface
	var top_poly := _make_ellipse_points(_center, r, r * Y_SQUASH, segments, false)
	draw_colored_polygon(top_poly, Palette.PAPER)

	# Hazard warning ring near the outer rim (Red & Mustard accent ring)
	var warn_pts := _make_ellipse_points(_center, r - 18.0, (r - 18.0) * Y_SQUASH, segments)
	draw_polyline(warn_pts, Palette.RED if low_time else Palette.MUSTARD, 10.0, true)

	# Quiet center sumo circle & crosshairs for spatial readability
	var inner_pts := _make_ellipse_points(_center, r * 0.45, r * 0.45 * Y_SQUASH, 36)
	draw_polyline(inner_pts, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.22), 4.0, true)
	draw_line(_center + Vector2(-24, 0), _center + Vector2(24, 0), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.25), 4.0)
	draw_line(_center + Vector2(0, -18), _center + Vector2(0, 18), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.25), 4.0)

	# Heavy navy outer lip
	var outer_pts := _make_ellipse_points(_center, r, r * Y_SQUASH, segments)
	draw_polyline(outer_pts, Palette.NAVY, 7.0, true)


func _draw_player_floor_markers() -> void:
	for p in _players.values():
		var st: int = int(p["state"])
		var cdata := Palette.get_character(str(p["character_id"]))
		var world_pos: Vector2 = _deck_to_world(p["deck_pos"])

		if st == PlayerState.ON_PLATFORM:
			# Rolling bumper ring around the player's footprint
			var ring_pts := _make_ellipse_points(world_pos + Vector2(0, 14), PLAYER_COLLISION_RADIUS, PLAYER_COLLISION_RADIUS * Y_SQUASH, 24)
			draw_polyline(ring_pts, Palette.NAVY, 6.0, true)
			var inner_ring := _make_ellipse_points(world_pos + Vector2(0, 14), PLAYER_COLLISION_RADIUS - 5.0, (PLAYER_COLLISION_RADIUS - 5.0) * Y_SQUASH, 24)
			draw_polyline(inner_ring, cdata.color, 3.0, true)

			if float(p["shield"]) > 0.0:
				var shield_pts := _make_ellipse_points(world_pos + Vector2(0, 14), PLAYER_COLLISION_RADIUS + 10.0, (PLAYER_COLLISION_RADIUS + 10.0) * Y_SQUASH, 24)
				draw_polyline(shield_pts, Palette.MUSTARD, 4.0, true)

		elif st == PlayerState.WAVE_AIM:
			# Bold inward telegraph arrow showing where the fallen player's wave will sweep
			var angle: float = float(p["wave_angle"])
			var p0: Vector2 = _deck_to_world(Vector2(cos(angle), sin(angle)) * (_current_radius + 54.0))
			var p1: Vector2 = _deck_to_world(Vector2(cos(angle), sin(angle)) * (_current_radius - 60.0))
			draw_line(p0, p1, Palette.NAVY, 14.0)
			draw_line(p0, p1, cdata.color, 7.0)
			var head_dir: Vector2 = (p1 - p0).normalized()
			var perp := Vector2(-head_dir.y, head_dir.x)
			var tri := PackedVector2Array([p1 + head_dir * 18.0, p1 - head_dir * 12.0 + perp * 20.0, p1 - head_dir * 12.0 - perp * 20.0])
			draw_colored_polygon(tri, Palette.MUSTARD)
			tri.append(tri[0])
			draw_polyline(tri, Palette.NAVY, 4.0, true)


func _draw_revenge_waves() -> void:
	for w in _waves:
		var deck_pos: Vector2 = w["deck_pos"]
		var dir: Vector2 = w["dir"]
		var perp := Vector2(-dir.y, dir.x)
		var hw: float = float(w["half_width"])
		var col: Color = w["color"]

		# Curved screen-printed wave crest sweeping across the float
		var front_pts := PackedVector2Array()
		var back_pts := PackedVector2Array()
		for i in range(9):
			var u: float = lerpf(-1.0, 1.0, float(i) / 8.0)
			var curve_push: float = (1.0 - u * u) * 34.0
			var f_deck: Vector2 = deck_pos + perp * (u * hw) + dir * (22.0 + curve_push)
			var b_deck: Vector2 = deck_pos + perp * (u * hw * 0.85) - dir * 24.0
			front_pts.append(_deck_to_world(f_deck))
			back_pts.append(_deck_to_world(b_deck))

		var wave_poly := PackedVector2Array()
		for pt in front_pts:
			wave_poly.append(pt)
		for i in range(back_pts.size() - 1, -1, -1):
			wave_poly.append(back_pts[i])

		draw_colored_polygon(wave_poly, Palette.WATER.lerp(Palette.PAPER, 0.35))
		var outline := wave_poly.duplicate()
		outline.append(wave_poly[0])
		draw_polyline(outline, Palette.NAVY, 6.0, true)
		# Crisp cream foam crest + player ink stripe so everyone knows whose wave just hit them
		draw_polyline(front_pts, Palette.PAPER, 8.0, true)
		draw_polyline(front_pts, col, 3.5, true)


func _draw_fx() -> void:
	if _fx_layer == null:
		return
	for b in _bursts:
		var t: float = 1.0 - clampf(float(b["life"]) / float(b["max_life"]), 0.0, 1.0)
		var pos: Vector2 = b["pos"]
		var r: float = float(b["radius"]) * lerpf(0.45, 1.25, t)
		if str(b["kind"]) == "splash":
			var ring := _make_ellipse_points(pos, r, r * Y_SQUASH, 24)
			_fx_layer.draw_polyline(ring, Palette.PAPER, 6.0 * (1.0 - t) + 2.0, true)
			var inner := _make_ellipse_points(pos, r * 0.65, r * 0.65 * Y_SQUASH, 20)
			_fx_layer.draw_polyline(inner, Palette.NAVY, 3.0, true)
		else:
			# Flat cream, mustard, and red star cutout burst (matching Plate 04)
			var outer_star := _make_star_points(pos, r, r * 0.45, 8)
			var mid_star := _make_star_points(pos, r * 0.68, r * 0.3, 8)
			_fx_layer.draw_colored_polygon(outer_star, Palette.RED)
			_fx_layer.draw_colored_polygon(mid_star, Palette.MUSTARD)
			var closed := outer_star.duplicate()
			closed.append(outer_star[0])
			_fx_layer.draw_polyline(closed, Palette.NAVY, 3.5, true)

	var font := Palette.get_display_font()
	for c in _callouts:
		var pos: Vector2 = c["pos"]
		var text: String = str(c["text"])
		var col: Color = c["color"]
		_fx_layer.draw_string(font, pos + Vector2(-78, 3), text, HORIZONTAL_ALIGNMENT_CENTER, 160.0, 42, Palette.NAVY)
		_fx_layer.draw_string(font, pos + Vector2(-80, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 160.0, 42, col)


func _make_ellipse_points(center: Vector2, rx: float, ry: float, segs: int, closed: bool = true) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var total: int = segs + 1 if closed else segs
	for i in range(total):
		var a: float = TAU * float(i) / float(segs)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func _make_star_points(center: Vector2, outer_r: float, inner_r: float, spikes: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(spikes * 2):
		var a: float = TAU * float(i) / float(spikes * 2)
		var r: float = outer_r if i % 2 == 0 else inner_r
		pts.append(center + Vector2(cos(a) * r, sin(a) * r))
	return pts
