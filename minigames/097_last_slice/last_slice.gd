extends MinigameBase
class_name MinigameLastSlice
## #97 Last Slice!
## Spec: docs/games/097_last_slice.md
## Giant 8-slice pizza arena where slices crack and drop away one by one.
## Bump rivals onto shaking wedges and stay standing for the final slice.

enum PlayerState {
	ON_PIZZA,
	FALLING,
	ELIMINATED,
}

enum SliceState {
	SOLID,
	CRACKING,
	DROPPED,
}

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 45.0
const INITIAL_GRACE_SEC: float = 3.0
const SLICE_COUNT: int = 8
const FINAL_SLICE_COUNT: int = 1
const DROPPED_SLICE_TOTAL: int = SLICE_COUNT - FINAL_SLICE_COUNT
const SLICE_DROP_INTERVAL: float = 4.5
const SLICE_WARNING_SEC: float = 2.0
const CRUMBLING_PHASE_DURATION: float = float(DROPPED_SLICE_TOTAL) * SLICE_DROP_INTERVAL
const FINAL_SLICE_DURATION: float = ROUND_DURATION - INITIAL_GRACE_SEC - CRUMBLING_PHASE_DURATION
const WINNER_HOLD_SEC: float = 1.1
const WARNING_FLASH_HZ: float = 2.5

const PIZZA_RADIUS: float = 390.0
const Y_SQUASH: float = 0.80
const SPAWN_RING_RADIUS: float = PIZZA_RADIUS * 0.56
const FINAL_RADIUS_MULT: float = 0.78

const PLAYER_RADIUS: float = 44.0
const SEAM_FORGIVENESS_PX: float = PLAYER_RADIUS * 0.25
const MOVE_ACCEL: float = 1600.0
const MOVE_MAX_SPEED: float = 370.0
const MOVE_DRAG: float = 3.2
const DASH_IMPULSE: float = 470.0
const DASH_COOLDOWN: float = 1.1
const BUMP_BASE_IMPULSE: float = 340.0
const DASH_BUMP_MULT: float = 1.45
const BUMP_CREDIT_WINDOW: float = 3.5
const FALL_DURATION: float = 0.45
const MIN_ALIVE_TO_CONTINUE: int = 1
const BOT_DASH_RANGE: float = 155.0

var _center: Vector2 = Vector2(960.0, 520.0)
var _elapsed: float = 0.0
var _active_radius: float = PIZZA_RADIUS
var _winner_hold_timer: float = -1.0
var _winner_banner: String = ""

# Array of {state: SliceState, warn_timer: float, drop_anim: float, pepperonis: Array[Vector2]}
var _slices: Array[Dictionary] = []
var _drop_order: Array[int] = []
var _next_drop_idx: int = 0
var _next_crack_time: float = INITIAL_GRACE_SEC

# seat_idx -> dict
var _players: Dictionary = {}
var _seat_order: Array[int] = []

var _fx_layer: Node2D
var _shake_timer: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _bursts: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x9751CE
	_elapsed = 0.0
	_active_radius = PIZZA_RADIUS
	_winner_hold_timer = -1.0
	_winner_banner = ""
	_next_drop_idx = 0
	_next_crack_time = INITIAL_GRACE_SEC
	_shake_timer = 0.0
	_shake_offset = Vector2.ZERO
	_bursts.clear()
	_callouts.clear()
	_players.clear()
	_seat_order.clear()
	_slices.clear()
	_drop_order.clear()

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
	var play: Rect2 = ArenaController.playable_rect(vp, 80.0)
	_center = play.get_center() + Vector2(0.0, 6.0)

	# Build 8 slices with seeded pepperoni positions
	for i in range(SLICE_COUNT):
		var a0: float = -PI + TAU * float(i) / float(SLICE_COUNT)
		var a1: float = -PI + TAU * float(i + 1) / float(SLICE_COUNT)
		var peps: Array[Vector2] = []
		for p_i in range(3):
			var r_frac: float = 0.32 + float(p_i) * 0.21 + fx_rng.randf_range(-0.04, 0.04)
			var a_mid: float = lerpf(a0 + 0.16, a1 - 0.16, fx_rng.randf_range(0.18, 0.82))
			peps.append(Vector2(cos(a_mid), sin(a_mid)) * (PIZZA_RADIUS * r_frac))
		_slices.append({
			"state": SliceState.SOLID,
			"warn_timer": 0.0,
			"drop_anim": 0.0,
			"pepperonis": peps,
		})
		_drop_order.append(i)

	# Seeded Fisher-Yates shuffle for drop order
	for i in range(_drop_order.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = _drop_order[i]
		_drop_order[i] = _drop_order[j]
		_drop_order[j] = tmp

	var count: int = maxi(MIN_PLAYERS, active_seats.size())
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var seat_idx: int = int(seat["seat_index"])
		_seat_order.append(seat_idx)
		var ang: float = -PI * 0.5 + TAU * float(i) / float(count)
		var local_pos := Vector2(cos(ang), sin(ang)) * SPAWN_RING_RADIUS
		var rig: CharacterRig = spawn_character_rig(seat, _local_to_world(local_pos))
		rig.visual_scale = 0.96

		_players[seat_idx] = {
			"seat_index": seat_idx,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"state": PlayerState.ON_PIZZA,
			"local_pos": local_pos,
			"vel": Vector2.ZERO,
			"facing": Vector2(-cos(ang), -sin(ang)).normalized(),
			"dash_cd": 0.0,
			"dash_active": 0.0,
			"fall_timer": 0.0,
			"survival_sec": 0.0,
			"ko_count": 0,
			"last_bumped_by": -1,
			"last_bump_time": -99.0,
			"bot_aggro": rng.randf_range(0.35, 0.85),
			"bot_wander_phase": rng.randf_range(0.0, TAU),
		}

	_sync_rigs()
	queue_redraw()
	_fx_layer.queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	for p in _players.values():
		if int(p["last_bumped_by"]) == seat_index:
			p["last_bumped_by"] = -1

func _on_minigame_start() -> void:
	for seat_idx in _seat_order:
		var rig: CharacterRig = _players[seat_idx]["rig"]
		rig.trigger_squash(Vector2(1.18, 0.84))


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_step_fx(delta)

	if _winner_hold_timer >= 0.0:
		_winner_hold_timer -= delta
		_step_falling_only(delta)
		_sync_rigs()
		queue_redraw()
		_fx_layer.queue_redraw()
		if _winner_hold_timer <= 0.0:
			_finish_round()
		return

	_step_slices(delta)
	_step_players(delta)
	_resolve_bumps()
	_check_surface_falls()
	_check_early_finish()
	_sync_rigs()

	queue_redraw()
	_fx_layer.queue_redraw()


func _on_minigame_time_up() -> void:
	_finish_round()


func _step_slices(delta: float) -> void:
	# Schedule next slice crack
	if _next_drop_idx < DROPPED_SLICE_TOTAL and _elapsed >= _next_crack_time:
		var slice_idx: int = _drop_order[_next_drop_idx]
		_slices[slice_idx]["state"] = SliceState.CRACKING
		_slices[slice_idx]["warn_timer"] = SLICE_WARNING_SEC
		_next_drop_idx += 1
		_next_crack_time += SLICE_DROP_INTERVAL

	for i in range(SLICE_COUNT):
		var s: Dictionary = _slices[i]
		if int(s["state"]) == SliceState.CRACKING:
			s["warn_timer"] = float(s["warn_timer"]) - delta
			if float(s["warn_timer"]) <= 0.0:
				s["state"] = SliceState.DROPPED
				s["drop_anim"] = 0.0
				_trigger_shake(0.18)
		elif int(s["state"]) == SliceState.DROPPED:
			s["drop_anim"] = minf(1.0, float(s["drop_anim"]) + delta / 0.45)

	# Final slice outer crust trims gently in the last climax phase
	var final_start: float = INITIAL_GRACE_SEC + CRUMBLING_PHASE_DURATION
	if _elapsed > final_start:
		var t: float = clampf((_elapsed - final_start) / maxf(0.1, FINAL_SLICE_DURATION), 0.0, 1.0)
		_active_radius = lerpf(PIZZA_RADIUS, PIZZA_RADIUS * FINAL_RADIUS_MULT, t)
	else:
		_active_radius = PIZZA_RADIUS


func _step_players(delta: float) -> void:
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		p["dash_cd"] = maxf(0.0, float(p["dash_cd"]) - delta)
		p["dash_active"] = maxf(0.0, float(p["dash_active"]) - delta)

		var st: int = int(p["state"])
		if st == PlayerState.ON_PIZZA:
			p["survival_sec"] = float(p["survival_sec"]) + delta
			var whole_sec: int = int(floor(float(p["survival_sec"])))
			if whole_sec != int(scores.get(seat_idx, 0)):
				set_seat_score(seat_idx, whole_sec)

			var inp: Dictionary = _read_player_input(p)
			var move_vec: Vector2 = inp["move"]
			var want_dash: bool = bool(inp["dash"])

			if move_vec.length() > 0.12:
				p["facing"] = move_vec.normalized()

			var vel: Vector2 = p["vel"]
			if move_vec.length() > 0.05:
				vel += move_vec * MOVE_ACCEL * delta
			var speed: float = vel.length()
			if speed > MOVE_MAX_SPEED and float(p["dash_active"]) <= 0.0:
				vel = vel.lerp(vel.normalized() * MOVE_MAX_SPEED, clampf(6.0 * delta, 0.0, 1.0))
			vel *= exp(-MOVE_DRAG * delta)

			if want_dash and float(p["dash_cd"]) <= 0.0:
				var dash_dir: Vector2 = move_vec.normalized() if move_vec.length() > 0.15 else (p["facing"] as Vector2)
				vel += dash_dir * DASH_IMPULSE
				p["dash_cd"] = DASH_COOLDOWN
				p["dash_active"] = 0.22
				(p["rig"] as CharacterRig).trigger_squash(Vector2(1.28, 0.76))
				_bursts.append({
					"pos": _local_to_world(p["local_pos"]),
					"radius": 28.0,
					"age": 0.0,
					"max_age": 0.24,
					"color": Palette.MUSTARD,
				})

			p["vel"] = vel
			p["local_pos"] = (p["local_pos"] as Vector2) + vel * delta

		elif st == PlayerState.FALLING:
			p["fall_timer"] = float(p["fall_timer"]) + delta
			p["local_pos"] = (p["local_pos"] as Vector2) + (p["vel"] as Vector2) * delta * 0.45
			if float(p["fall_timer"]) >= FALL_DURATION:
				p["state"] = PlayerState.ELIMINATED
				(p["rig"] as CharacterRig).visible = false


func _step_falling_only(delta: float) -> void:
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		if int(p["state"]) == PlayerState.FALLING:
			p["fall_timer"] = float(p["fall_timer"]) + delta
			p["local_pos"] = (p["local_pos"] as Vector2) + (p["vel"] as Vector2) * delta * 0.45
			if float(p["fall_timer"]) >= FALL_DURATION:
				p["state"] = PlayerState.ELIMINATED
				(p["rig"] as CharacterRig).visible = false


func _read_player_input(p: Dictionary) -> Dictionary:
	var seat_idx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return {
			"move": get_seat_move_vector(seat_idx),
			"dash": is_seat_just_pressed(seat_idx, "confirm"),
		}
	return bot_play(seat_idx, _compute_bot_input(p))


func _compute_bot_input(p: Dictionary) -> Dictionary:
	var pos: Vector2 = p["local_pos"]
	var my_seat: int = int(p["seat_index"])

	# Pick safest standing slice center (prefer SOLID over CRACKING)
	var target_pt: Vector2 = _safest_point_for_bot(pos)
	var to_safe: Vector2 = target_pt - pos
	var cur_slice: int = _slice_index_for_pos(pos)
	var cur_state: int = int(_slices[cur_slice]["state"]) if cur_slice >= 0 else SliceState.DROPPED

	var urgent: bool = cur_state != SliceState.SOLID or pos.length() > _active_radius * 0.78
	var move_dir: Vector2 = to_safe.normalized() if to_safe.length() > 14.0 else Vector2.ZERO
	var want_dash: bool = false

	if not urgent:
		# Look for a rival to bump toward the edge/void
		var nearest_rival: Vector2 = Vector2.ZERO
		var best_dist: float = 99999.0
		for other_idx in _seat_order:
			if other_idx == my_seat:
				continue
			var o: Dictionary = _players[other_idx]
			if int(o["state"]) != PlayerState.ON_PIZZA:
				continue
			var d: float = pos.distance_to(o["local_pos"])
			if d < best_dist:
				best_dist = d
				nearest_rival = o["local_pos"]

		if best_dist < BOT_DASH_RANGE and float(p["bot_aggro"]) > 0.45:
			var toward_rival: Vector2 = (nearest_rival - pos).normalized()
			# Only dash if it won't immediately carry us off the edge
			var projected: Vector2 = pos + toward_rival * 95.0
			if _is_point_supported(projected):
				move_dir = toward_rival
				want_dash = best_dist < BOT_DASH_RANGE * 0.85
		elif to_safe.length() < 55.0:
			var wobble: float = _elapsed * 2.1 + float(p["bot_wander_phase"])
			move_dir = Vector2(cos(wobble), sin(wobble)) * 0.45
	else:
		# Dash back onto safety if standing on a cracking slice near drop
		if cur_state == SliceState.CRACKING and float(_slices[cur_slice]["warn_timer"]) < 0.75 and to_safe.length() > 70.0:
			want_dash = true

	return {
		"move": move_dir.limit_length(1.0),
		"dash": want_dash,
	}


func _safest_point_for_bot(from_pos: Vector2) -> Vector2:
	var best_pt: Vector2 = Vector2.ZERO
	var best_score: float = -999999.0
	for i in range(SLICE_COUNT):
		var st: int = int(_slices[i]["state"])
		if st == SliceState.DROPPED:
			continue
		var mid_ang: float = -PI + TAU * (float(i) + 0.5) / float(SLICE_COUNT)
		var pt := Vector2(cos(mid_ang), sin(mid_ang)) * (_active_radius * 0.44)
		var score: float = 400.0 if st == SliceState.SOLID else 40.0
		score -= from_pos.distance_to(pt) * 0.65
		if score > best_score:
			best_score = score
			best_pt = pt
	return best_pt


func _resolve_bumps() -> void:
	var min_dist: float = PLAYER_RADIUS * 2.0
	for i in range(_seat_order.size()):
		var a: Dictionary = _players[_seat_order[i]]
		if int(a["state"]) != PlayerState.ON_PIZZA:
			continue
		for j in range(i + 1, _seat_order.size()):
			var b: Dictionary = _players[_seat_order[j]]
			if int(b["state"]) != PlayerState.ON_PIZZA:
				continue
			var pos_a: Vector2 = a["local_pos"]
			var pos_b: Vector2 = b["local_pos"]
			var diff: Vector2 = pos_b - pos_a
			var dist: float = diff.length()
			if dist >= min_dist:
				continue
			var n: Vector2 = diff / dist if dist > 0.001 else Vector2(1.0, 0.0)
			var overlap: float = (min_dist - dist) * 0.5
			a["local_pos"] = pos_a - n * overlap
			b["local_pos"] = pos_b + n * overlap

			var a_dash: bool = float(a["dash_active"]) > 0.0
			var b_dash: bool = float(b["dash_active"]) > 0.0
			var imp_to_b: float = BUMP_BASE_IMPULSE * (DASH_BUMP_MULT if a_dash else 1.0)
			var imp_to_a: float = BUMP_BASE_IMPULSE * (DASH_BUMP_MULT if b_dash else 1.0)
			a["vel"] = (a["vel"] as Vector2) - n * imp_to_a
			b["vel"] = (b["vel"] as Vector2) + n * imp_to_b

			a["last_bumped_by"] = int(b["seat_index"])
			a["last_bump_time"] = _elapsed
			b["last_bumped_by"] = int(a["seat_index"])
			b["last_bump_time"] = _elapsed

			(a["rig"] as CharacterRig).trigger_squash(Vector2(1.24, 0.78))
			(b["rig"] as CharacterRig).trigger_squash(Vector2(1.24, 0.78))
			var mid_world: Vector2 = _local_to_world((pos_a + pos_b) * 0.5)
			_bursts.append({
				"pos": mid_world,
				"radius": 44.0 if (a_dash or b_dash) else 32.0,
				"age": 0.0,
				"max_age": 0.26,
				"color": Palette.RED if (a_dash or b_dash) else Palette.MUSTARD,
			})
			if a_dash or b_dash:
				_trigger_shake(0.14)


func _check_surface_falls() -> void:
	# Resolve all falls on the same physics tick together
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		if int(p["state"]) != PlayerState.ON_PIZZA:
			continue
		if not _is_point_supported(p["local_pos"]):
			p["state"] = PlayerState.FALLING
			p["fall_timer"] = 0.0
			(p["rig"] as CharacterRig).set_pose("loss")

			var killer: int = int(p["last_bumped_by"])
			if killer >= 0 and killer != seat_idx and (_elapsed - float(p["last_bump_time"])) <= BUMP_CREDIT_WINDOW:
				_players[killer]["ko_count"] = int(_players[killer]["ko_count"]) + 1
				_callouts.append({
					"pos": _local_to_world(p["local_pos"]) - Vector2(0.0, 26.0),
					"text": "P%d KO!" % (killer + 1),
					"color": Palette.RED,
					"age": 0.0,
					"max_age": 0.95,
				})
			else:
				_callouts.append({
					"pos": _local_to_world(p["local_pos"]) - Vector2(0.0, 26.0),
					"text": "OUT!",
					"color": Palette.NAVY,
					"age": 0.0,
					"max_age": 0.85,
				})


func _check_early_finish() -> void:
	var alive_seats: Array[int] = []
	for seat_idx in _seat_order:
		if int(_players[seat_idx]["state"]) == PlayerState.ON_PIZZA:
			alive_seats.append(seat_idx)
	if alive_seats.size() <= MIN_ALIVE_TO_CONTINUE:
		_winner_hold_timer = WINNER_HOLD_SEC
		if alive_seats.size() == 1:
			var w: int = alive_seats[0]
			(_players[w]["rig"] as CharacterRig).set_pose("win")
			_winner_banner = "P%d TAKES THE LAST SLICE!" % (w + 1)
		else:
			_winner_banner = "EVERYONE FELL!"


func _is_point_supported(local_pos: Vector2) -> bool:
	var dist: float = local_pos.length()
	if dist > _active_radius + SEAM_FORGIVENESS_PX:
		return false
	# Very center hub supports players as long as any slice remains
	if dist < SEAM_FORGIVENESS_PX * 1.4:
		for s in _slices:
			if int(s["state"]) != SliceState.DROPPED:
				return true
		return false

	var sidx: int = _slice_index_for_pos(local_pos)
	if sidx >= 0 and int(_slices[sidx]["state"]) != SliceState.DROPPED:
		return true

	# Seam forgiveness: check tiny perpendicular offsets
	var offsets: Array[Vector2] = [
		Vector2(SEAM_FORGIVENESS_PX, 0.0),
		Vector2(-SEAM_FORGIVENESS_PX, 0.0),
		Vector2(0.0, SEAM_FORGIVENESS_PX),
		Vector2(0.0, -SEAM_FORGIVENESS_PX),
	]
	for off in offsets:
		var pt: Vector2 = local_pos + off
		if pt.length() <= _active_radius:
			var near_idx: int = _slice_index_for_pos(pt)
			if near_idx >= 0 and int(_slices[near_idx]["state"]) != SliceState.DROPPED:
				return true
	return false


func _slice_index_for_pos(local_pos: Vector2) -> int:
	var ang: float = atan2(local_pos.y, local_pos.x) # -PI..PI
	var norm: float = fposmod(ang + PI, TAU) / TAU
	return clampi(int(floor(norm * float(SLICE_COUNT))), 0, SLICE_COUNT - 1)


func _local_to_world(local_pos: Vector2) -> Vector2:
	return _center + Vector2(local_pos.x, local_pos.y * Y_SQUASH)


func _finish_round() -> void:
	var sort_keys: Dictionary = {}
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		var alive_flag: float = 1.0 if int(p["state"]) == PlayerState.ON_PIZZA else 0.0
		sort_keys[seat_idx] = [
			alive_flag,
			float(p["survival_sec"]),
			float(p["ko_count"]),
		]
	finish_with_sort_keys(sort_keys)


func _trigger_shake(dur: float) -> void:
	_shake_timer = maxf(_shake_timer, dur)


func _step_fx(delta: float) -> void:
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var mag: float = 7.0 * (_shake_timer / 0.18)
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
		var st: int = int(p["state"])
		if st == PlayerState.ELIMINATED:
			rig.visible = false
			continue
		rig.visible = true
		var wpos: Vector2 = _local_to_world(p["local_pos"]) + _shake_offset
		if st == PlayerState.FALLING:
			var t: float = clampf(float(p["fall_timer"]) / FALL_DURATION, 0.0, 1.0)
			rig.position = wpos + Vector2(0.0, t * t * 140.0)
			rig.visual_scale = lerpf(0.96, 0.25, t)
			rig.z_index = ArenaController.Z_FALLEN
		else:
			rig.position = wpos
			rig.visual_scale = 0.96
			rig.z_index = ArenaController.character_z(wpos.y)


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	# Retro checkered pizzeria tablecloth frame
	var play: Rect2 = ArenaController.playable_rect(vp, 64.0)
	var frame := Rect2(
		Vector2(_center.x - (PIZZA_RADIUS + 80.0), _center.y - (PIZZA_RADIUS * Y_SQUASH + 60.0)),
		Vector2(PIZZA_RADIUS * 2.0 + 160.0, PIZZA_RADIUS * Y_SQUASH * 2.0 + 120.0)
	)
	var tile: float = 48.0
	var cols: int = int(ceil(frame.size.x / tile))
	var rows: int = int(ceil(frame.size.y / tile))
	for r in range(rows):
		for c in range(cols):
			if (r + c) % 2 == 0:
				var cell := Rect2(frame.position + Vector2(float(c) * tile, float(r) * tile), Vector2(tile, tile)).intersection(frame)
				draw_rect(cell, Color(Palette.RED.r, Palette.RED.g, Palette.RED.b, 0.07), true)
	draw_rect(frame, Palette.NAVY, false, 4.0)

	# Dark pizza peel shadow underneath
	var c_draw: Vector2 = _center + _shake_offset
	_draw_ellipse(c_draw + Vector2(0.0, 22.0), PIZZA_RADIUS + 14.0, (PIZZA_RADIUS + 14.0) * Y_SQUASH, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.22))
	_draw_ellipse(c_draw + Vector2(0.0, 10.0), PIZZA_RADIUS + 6.0, (PIZZA_RADIUS + 6.0) * Y_SQUASH, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.14))

	# Draw slices (dropped animating first, then solid/cracking)
	for i in range(SLICE_COUNT):
		var s: Dictionary = _slices[i]
		if int(s["state"]) == SliceState.DROPPED and float(s["drop_anim"]) < 1.0:
			_draw_slice(i, s, c_draw)
	for i in range(SLICE_COUNT):
		var s: Dictionary = _slices[i]
		if int(s["state"]) != SliceState.DROPPED:
			_draw_slice(i, s, c_draw)

	# Slice counter pill in upper-left of table frame
	var remaining: int = 0
	for s in _slices:
		if int(s["state"]) != SliceState.DROPPED:
			remaining += 1
	var font: Font = Palette.get_display_font()
	var pill := Rect2(Vector2(play.position.x + 12.0, play.position.y + 8.0), Vector2(220.0, 48.0))
	draw_rect(pill, Palette.MUSTARD if remaining > 1 else Palette.RED, true)
	draw_rect(pill, Palette.NAVY, false, 3.5)
	var label_txt: String = "SLICES LEFT: %d" % remaining if remaining > 1 else "FINAL SLICE!"
	draw_string(font, Vector2(pill.position.x, pill.position.y + 34.0), label_txt, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 28, Palette.NAVY if remaining > 1 else Palette.PAPER)


func _draw_slice(slice_idx: int, s: Dictionary, center_pt: Vector2) -> void:
	var st: int = int(s["state"])
	var a0: float = -PI + TAU * float(slice_idx) / float(SLICE_COUNT)
	var a1: float = -PI + TAU * float(slice_idx + 1) / float(SLICE_COUNT)
	var mid_a: float = (a0 + a1) * 0.5

	var offset := Vector2.ZERO
	var alpha: float = 1.0
	var r_outer: float = _active_radius
	if st == SliceState.CRACKING:
		var shake_x: float = sin(_elapsed * 42.0 + float(slice_idx)) * 5.0
		offset = Vector2(cos(mid_a), sin(mid_a) * Y_SQUASH) * 8.0 + Vector2(shake_x, 0.0)
	elif st == SliceState.DROPPED:
		var dt: float = float(s["drop_anim"])
		offset = Vector2(cos(mid_a) * 30.0 * dt, 160.0 * dt * dt)
		alpha = 1.0 - dt

	var base: Vector2 = center_pt + offset
	var steps: int = 8
	var crust_pts := PackedVector2Array([base])
	var cheese_pts := PackedVector2Array([base])
	var r_cheese: float = r_outer * 0.85

	for k in range(steps + 1):
		var a: float = lerpf(a0, a1, float(k) / float(steps))
		crust_pts.append(base + Vector2(cos(a) * r_outer, sin(a) * r_outer * Y_SQUASH))
		cheese_pts.append(base + Vector2(cos(a) * r_cheese, sin(a) * r_cheese * Y_SQUASH))

	var crust_col := Color(Palette.MUSTARD.r, Palette.MUSTARD.g, Palette.MUSTARD.b, alpha)
	var cheese_col := Color(0.99, 0.93, 0.76, alpha)
	var flash_warn: bool = st == SliceState.CRACKING and sin(_elapsed * TAU * flash_hz(WARNING_FLASH_HZ)) >= 0.0
	if flash_warn:
		cheese_col = Color(Palette.RED.r, Palette.RED.g, Palette.RED.b, 0.35)
		crust_col = Color(Palette.RED.r, Palette.RED.g, Palette.RED.b, alpha)

	draw_colored_polygon(crust_pts, crust_col)
	draw_colored_polygon(cheese_pts, cheese_col)

	# Pepperoni circles
	var pep_col := Color(Palette.RED.r, Palette.RED.g, Palette.RED.b, 0.86 * alpha)
	var pep_border := Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.75 * alpha)
	for pep in s["pepperonis"]:
		var pv: Vector2 = (pep as Vector2) * (r_outer / PIZZA_RADIUS)
		var pp: Vector2 = base + Vector2(pv.x, pv.y * Y_SQUASH)
		_draw_ellipse(pp, 20.0, 20.0 * Y_SQUASH, pep_col)
		_draw_ellipse_outline(pp, 20.0, 20.0 * Y_SQUASH, pep_border, 2.0)

	# Outline wedge in crisp Navy
	var outline_col := Color(Palette.RED.r, Palette.RED.g, Palette.RED.b, alpha) if flash_warn else Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, alpha)
	var closed_crust := PackedVector2Array(crust_pts)
	closed_crust.append(base)
	draw_polyline(closed_crust, outline_col, 4.0)

	# Red crack zig-zag when cracking
	if st == SliceState.CRACKING:
		var c1: Vector2 = base + Vector2(cos(mid_a) * r_outer * 0.28, sin(mid_a) * r_outer * 0.28 * Y_SQUASH)
		var c2: Vector2 = base + Vector2(cos(mid_a + 0.08) * r_outer * 0.56, sin(mid_a + 0.08) * r_outer * 0.56 * Y_SQUASH)
		var c3: Vector2 = base + Vector2(cos(mid_a - 0.06) * r_outer * 0.84, sin(mid_a - 0.06) * r_outer * 0.84 * Y_SQUASH)
		draw_polyline(PackedVector2Array([base, c1, c2, c3]), Palette.RED, 4.5)


func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(32):
		var a: float = TAU * float(i) / 32.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


func _draw_ellipse_outline(center: Vector2, rx: float, ry: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in range(25):
		var a: float = TAU * float(i) / 24.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, col, width)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	for b in _bursts:
		var t: float = clampf(float(b["age"]) / float(b["max_age"]), 0.0, 1.0)
		var col: Color = b["color"]
		col.a = 1.0 - t
		var r: float = lerpf(12.0, float(b["radius"]) * 1.45, t)
		_fx_layer.draw_arc(b["pos"], r, 0.0, TAU, 24, col, 5.0 * (1.0 - t))

	for c in _callouts:
		var t: float = clampf(float(c["age"]) / float(c["max_age"]), 0.0, 1.0)
		var col: Color = c["color"]
		col.a = 1.0 - smoothstep(0.6, 1.0, t)
		var pos: Vector2 = (c["pos"] as Vector2) + Vector2(0.0, -48.0 * t)
		_fx_layer.draw_string(font, pos - Vector2(70.0, 0.0), str(c["text"]), HORIZONTAL_ALIGNMENT_CENTER, 140.0, 34, col)

	if not _winner_banner.is_empty():
		var box := Rect2(Vector2(_center.x - 320.0, _center.y - 54.0), Vector2(640.0, 108.0))
		_fx_layer.draw_rect(box.grow(6.0), Palette.PAPER, true)
		_fx_layer.draw_rect(box, Palette.RED, true)
		_fx_layer.draw_rect(box, Palette.NAVY, false, 5.0)
		_fx_layer.draw_string(font, Vector2(box.position.x, box.position.y + 70.0), _winner_banner, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 48, Palette.PAPER)
