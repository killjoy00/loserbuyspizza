extends MinigameBase
class_name MinigameAirDrop
## #63 Air Drop!
## Spec: docs/games/063_air_drop.md
## Two simultaneous 15s ramp-and-glider flights onto moving rafts.
## Fold/open glider with A, bump rivals mid-air, and nail tiny high-point rafts.

enum FlightState {
	ROLLING,
	GLIDING,
	DIVING,
	LANDED,
	SPLASHED,
}

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const FLIGHTS_PER_ROUND: int = 2
const FLIGHT_FLY_SEC: float = 12.5
const FLIGHT_SCORE_SEC: float = 2.5

const SKY_WIDTH: float = 1520.0
const SKY_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const RAMP_WIDTH: float = 240.0
const WATERLINE_Y: float = SKY_HEIGHT - 84.0

const PLAYER_RADIUS: float = 32.0
const LAUNCH_SPEED_MIN: float = 240.0
const LAUNCH_SPEED_MAX: float = 460.0
const GLIDE_GRAVITY: float = 135.0
const GLIDE_MAX_FALL: float = 115.0
const DIVE_GRAVITY: float = 860.0
const GLIDE_STEER_ACCEL: float = 540.0
const AIR_BUMP_IMPULSE: float = 250.0

const RAFT_HEIGHT: float = 26.0
const BIG_RAFT_WIDTH: float = 240.0
const BIG_RAFT_POINTS: int = 1
const MED_RAFT_WIDTH: float = 155.0
const MED_RAFT_POINTS: int = 3
const TINY_RAFT_WIDTH: float = 96.0
const TINY_RAFT_POINTS: int = 5
const BULLSEYE_BONUS: int = 1
const WATER_POINTS: int = 0
const RAFT_SPEED: float = 130.0
const FLIGHT_TWO_SPEED_MULT: float = 1.35

const PHASE_FLY: String = "FLIGHT_ACTIVE"
const PHASE_SCORE: String = "FLIGHT_SCORE"

var _phase_timer := PhaseTimer.new()
var _sky_rect: Rect2 = Rect2(200, 160, SKY_WIDTH, SKY_HEIGHT)
var _water_y: float = 796.0
var _ramp_start: Vector2 = Vector2.ZERO
var _ramp_lip: Vector2 = Vector2.ZERO
var _elapsed: float = 0.0

var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _rafts: Array[Dictionary] = [] # [{x, min_x, max_x, dir, width, points, color, speed_mult}]

var _fx_layer: Node2D
var _bursts: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x63A18D
	_elapsed = 0.0
	_seat_order.clear()
	_players.clear()
	_rafts.clear()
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
		play.position.x + (play.size.x - SKY_WIDTH) * 0.5,
		play.position.y + (play.size.y - SKY_HEIGHT) * 0.5
	)
	_sky_rect = Rect2(origin, Vector2(SKY_WIDTH, SKY_HEIGHT))
	_water_y = _sky_rect.position.y + WATERLINE_Y
	_ramp_start = _sky_rect.position + Vector2(36.0, 88.0)
	_ramp_lip = _sky_rect.position + Vector2(RAMP_WIDTH, 248.0)

	# Three moving target rafts in distinct patrol lanes
	var lane_left: float = _sky_rect.position.x + RAMP_WIDTH + 90.0
	var lane_span: float = (_sky_rect.end.x - 40.0) - lane_left
	var specs: Array = [
		{"w": BIG_RAFT_WIDTH, "pts": BIG_RAFT_POINTS, "col": Palette.DARK_TEAL, "f0": 0.04, "f1": 0.34, "sm": 0.85},
		{"w": MED_RAFT_WIDTH, "pts": MED_RAFT_POINTS, "col": Palette.MUSTARD, "f0": 0.36, "f1": 0.68, "sm": 1.05},
		{"w": TINY_RAFT_WIDTH, "pts": TINY_RAFT_POINTS, "col": Palette.RED, "f0": 0.70, "f1": 0.98, "sm": 1.25},
	]
	for sp in specs:
		var mn: float = lane_left + lane_span * float(sp["f0"]) + float(sp["w"]) * 0.5
		var mx: float = lane_left + lane_span * float(sp["f1"]) - float(sp["w"]) * 0.5
		_rafts.append({
			"x": rng.randf_range(mn, mx),
			"min_x": mn,
			"max_x": mx,
			"dir": 1.0 if rng.randf() < 0.5 else -1.0,
			"width": float(sp["w"]),
			"points": int(sp["pts"]),
			"color": sp["col"],
			"speed_mult": float(sp["sm"]),
		})

	for seat in active_seats:
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var cid: String = str(seat.get("character_id", "bolt"))
		var rig: CharacterRig = spawn_character_rig(seat, _ramp_start)
		rig.visual_scale = 0.78 # Side-view glider rig with wings cleanly visible

		_players[sidx] = {
			"seat_index": sidx,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"color": Palette.get_character(cid).color,
			"state": FlightState.ROLLING,
			"pos": _ramp_start,
			"vel": Vector2.ZERO,
			"ramp_t": 0.0,
			"landed_raft": -1,
			"landed_offset_x": 0.0,
			"bot_target_raft": 1,
		}

	_phase_timer.configure([
		{"name": PHASE_FLY, "duration": FLIGHT_FLY_SEC},
		{"name": PHASE_SCORE, "duration": FLIGHT_SCORE_SEC},
	], FLIGHTS_PER_ROUND)

	_begin_flight(0)
	_sync_rigs()
	queue_redraw()
	_fx_layer.queue_redraw()


func _on_minigame_start() -> void:
	pass


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_step_fx(delta)
	_step_rafts(delta)

	if _phase_timer.phase_name == PHASE_FLY:
		_step_players(delta)
		_resolve_air_bumps()
	else:
		_carry_landed_players()

	var events: Array[Dictionary] = _phase_timer.step(delta)
	for ev in events:
		var et: String = str(ev["type"])
		if et == "phase_changed" and str(ev["phase"]) == PHASE_SCORE:
			_settle_unlanded_players()
		elif et == "cycle_changed":
			_begin_flight(int(ev["cycle"]))
		elif et == "finished":
			finish_with_current_scores()
			return

	_sync_rigs()
	queue_redraw()
	_fx_layer.queue_redraw()


func _on_minigame_time_up() -> void:
	_settle_unlanded_players()
	finish_with_current_scores()


func _begin_flight(_flight_idx: int) -> void:
	_bursts.clear()
	_callouts.clear()
	for i in range(_seat_order.size()):
		var sidx: int = _seat_order[i]
		var p: Dictionary = _players[sidx]
		p["state"] = FlightState.ROLLING
		p["ramp_t"] = -0.06 * float(i)
		p["pos"] = _ramp_start + Vector2(0.0, -float(i % 2) * 14.0)
		p["vel"] = Vector2.ZERO
		p["landed_raft"] = -1
		p["landed_offset_x"] = 0.0
		var greed: float = rng.randf()
		p["bot_target_raft"] = 2 if greed > 0.55 else (1 if greed > 0.22 else 0)
		(p["rig"] as CharacterRig).set_pose("idle")


func _step_rafts(delta: float) -> void:
	var fmult: float = FLIGHT_TWO_SPEED_MULT if _phase_timer.cycle_index >= 1 else 1.0
	for r in _rafts:
		var x: float = float(r["x"]) + float(r["dir"]) * RAFT_SPEED * float(r["speed_mult"]) * fmult * delta
		if x >= float(r["max_x"]):
			x = float(r["max_x"])
			r["dir"] = -1.0
		elif x <= float(r["min_x"]):
			x = float(r["min_x"])
			r["dir"] = 1.0
		r["x"] = x


func _step_players(delta: float) -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var st: int = int(p["state"])

		if st == FlightState.LANDED:
			var r_i: int = int(p["landed_raft"])
			if r_i >= 0 and r_i < _rafts.size():
				p["pos"] = Vector2(float(_rafts[r_i]["x"]) + float(p["landed_offset_x"]), _water_y - RAFT_HEIGHT - 44.0)
			continue
		if st == FlightState.SPLASHED:
			continue

		var inp: Dictionary = _read_player_input(p)
		var mv: Vector2 = inp["move"]
		var toggle_wing: bool = bool(inp["toggle"])

		if st == FlightState.ROLLING:
			var boost: float = lerpf(0.85, 1.25, (mv.x + 1.0) * 0.5)
			p["ramp_t"] = float(p["ramp_t"]) + delta * 0.85 * boost
			var t: float = clampf(float(p["ramp_t"]), 0.0, 1.0)
			p["pos"] = _ramp_start.lerp(_ramp_lip, t)
			if float(p["ramp_t"]) >= 1.0:
				p["state"] = FlightState.GLIDING
				var launch_spd: float = lerpf(LAUNCH_SPEED_MIN, LAUNCH_SPEED_MAX, (mv.x + 1.0) * 0.5)
				p["vel"] = Vector2(launch_spd, -45.0)
				(p["rig"] as CharacterRig).trigger_squash(Vector2(1.22, 0.82))
			continue

		if toggle_wing:
			st = FlightState.DIVING if st == FlightState.GLIDING else FlightState.GLIDING
			p["state"] = st
			(p["rig"] as CharacterRig).trigger_squash(Vector2(0.84, 1.22))

		var vel: Vector2 = p["vel"]
		if st == FlightState.GLIDING:
			vel.x = clampf(vel.x + mv.x * GLIDE_STEER_ACCEL * delta, -260.0, 460.0)
			vel.x *= exp(-0.75 * delta)
			vel.y = minf(GLIDE_MAX_FALL + mv.y * 45.0, vel.y + GLIDE_GRAVITY * delta)
		else:
			vel.x = clampf(vel.x + mv.x * GLIDE_STEER_ACCEL * 0.55 * delta, -180.0, 320.0)
			vel.x *= exp(-1.6 * delta)
			vel.y = minf(620.0, vel.y + DIVE_GRAVITY * delta)

		var pos: Vector2 = (p["pos"] as Vector2) + vel * delta
		pos.x = clampf(pos.x, _sky_rect.position.x + PLAYER_RADIUS, _sky_rect.end.x - PLAYER_RADIUS)
		pos.y = maxf(_sky_rect.position.y + 76.0, pos.y)

		# Check touchdown on moving rafts or water
		if pos.y + 44.0 >= _water_y - RAFT_HEIGHT:
			var hit_raft: int = -1
			for r_i in range(_rafts.size()):
				var r: Dictionary = _rafts[r_i]
				var rx: float = float(r["x"])
				var hw: float = float(r["width"]) * 0.5 + 14.0
				if absf(pos.x - rx) <= hw:
					hit_raft = r_i
					break

			if hit_raft >= 0:
				var r: Dictionary = _rafts[hit_raft]
				var off_x: float = pos.x - float(r["x"])
				var pts: int = int(r["points"])
				var bullseye: bool = absf(off_x) <= float(r["width"]) * 0.18
				if bullseye:
					pts += BULLSEYE_BONUS
				p["state"] = FlightState.LANDED
				p["landed_raft"] = hit_raft
				p["landed_offset_x"] = clampf(off_x, -float(r["width"]) * 0.42, float(r["width"]) * 0.42)
				p["pos"] = Vector2(float(r["x"]) + float(p["landed_offset_x"]), _water_y - RAFT_HEIGHT - 44.0)
				p["vel"] = Vector2.ZERO
				add_seat_score(sidx, pts)
				(p["rig"] as CharacterRig).set_pose("win")
				(p["rig"] as CharacterRig).trigger_squash(Vector2(1.26, 0.76))
				var lbl: String = "BULLSEYE +%d!" % pts if bullseye else "+%d!" % pts
				_bursts.append({"pos": p["pos"], "radius": 52.0, "age": 0.0, "max_age": 0.36, "color": Palette.MUSTARD})
				_callouts.append({"pos": (p["pos"] as Vector2) - Vector2(0.0, 44.0), "text": lbl, "color": Palette.DARK_TEAL, "age": 0.0, "max_age": 1.1})
			elif pos.y + 44.0 >= _water_y:
				p["state"] = FlightState.SPLASHED
				p["pos"] = Vector2(pos.x, _water_y - 18.0)
				p["vel"] = Vector2.ZERO
				(p["rig"] as CharacterRig).set_pose("loss")
				_bursts.append({"pos": Vector2(pos.x, _water_y), "radius": 48.0, "age": 0.0, "max_age": 0.38, "color": Palette.WATER})
				_callouts.append({"pos": Vector2(pos.x, _water_y - 54.0), "text": "SPLASH!", "color": Palette.NAVY, "age": 0.0, "max_age": 0.9})
			else:
				p["pos"] = pos
				p["vel"] = vel
		else:
			p["pos"] = pos
			p["vel"] = vel


func _carry_landed_players() -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		if int(p["state"]) == FlightState.LANDED:
			var r_i: int = int(p["landed_raft"])
			if r_i >= 0 and r_i < _rafts.size():
				p["pos"] = Vector2(float(_rafts[r_i]["x"]) + float(p["landed_offset_x"]), _water_y - RAFT_HEIGHT - 44.0)


func _settle_unlanded_players() -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var st: int = int(p["state"])
		if st != FlightState.LANDED and st != FlightState.SPLASHED:
			p["state"] = FlightState.SPLASHED
			p["pos"] = Vector2(float((p["pos"] as Vector2).x), _water_y - 18.0)
			(p["rig"] as CharacterRig).set_pose("loss")


func _resolve_air_bumps() -> void:
	var md: float = PLAYER_RADIUS * 1.9
	for i in range(_seat_order.size()):
		var a: Dictionary = _players[_seat_order[i]]
		var sa: int = int(a["state"])
		if sa != FlightState.GLIDING and sa != FlightState.DIVING:
			continue
		for j in range(i + 1, _seat_order.size()):
			var b: Dictionary = _players[_seat_order[j]]
			var sb: int = int(b["state"])
			if sb != FlightState.GLIDING and sb != FlightState.DIVING:
				continue
			var diff: Vector2 = (b["pos"] as Vector2) - (a["pos"] as Vector2)
			var dist: float = diff.length()
			if dist < md and dist > 0.001:
				var n: Vector2 = diff / dist
				var push: float = (md - dist) * 0.5
				a["pos"] = (a["pos"] as Vector2) - n * push
				b["pos"] = (b["pos"] as Vector2) + n * push
				a["vel"] = (a["vel"] as Vector2) - n * AIR_BUMP_IMPULSE
				b["vel"] = (b["vel"] as Vector2) + n * AIR_BUMP_IMPULSE
				_bursts.append({"pos": ((a["pos"] as Vector2) + (b["pos"] as Vector2)) * 0.5, "radius": 32.0, "age": 0.0, "max_age": 0.22, "color": Palette.MUSTARD})


func _read_player_input(p: Dictionary) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return {
			"move": get_seat_move_vector(sidx),
			"toggle": is_seat_just_pressed(sidx, "confirm"),
		}
	return bot_play(sidx, _compute_bot_input(p))


func _compute_bot_input(p: Dictionary) -> Dictionary:
	var st: int = int(p["state"])
	var r: Dictionary = _rafts[clampi(int(p["bot_target_raft"]), 0, _rafts.size() - 1)]
	var target_x: float = float(r["x"]) + float(r["dir"]) * 65.0
	if st == FlightState.ROLLING:
		var want_speed: float = clampf((target_x - _ramp_lip.x) / 900.0, 0.0, 1.0)
		return {"move": Vector2(want_speed * 2.0 - 1.0, 0.0), "toggle": false}

	var pos: Vector2 = p["pos"]
	var dx: float = target_x - pos.x
	var aligned: bool = absf(dx) < float(r["width"]) * 0.36
	var toggle_now: bool = false
	if st == FlightState.GLIDING and aligned and pos.y > _sky_rect.position.y + 180.0:
		toggle_now = true
	elif st == FlightState.DIVING and not aligned and pos.y < _water_y - 160.0:
		toggle_now = true
	return {"move": Vector2(clampf(dx / 90.0, -1.0, 1.0), 0.0), "toggle": toggle_now}


func _step_fx(delta: float) -> void:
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
		var pos: Vector2 = p["pos"]
		rig.position = pos
		var st: int = int(p["state"])
		if st == FlightState.GLIDING or st == FlightState.DIVING:
			rig.z_index = ArenaController.Z_AIRBORNE + sidx
		elif st == FlightState.SPLASHED:
			rig.z_index = ArenaController.Z_FALLEN
		else:
			rig.z_index = ArenaController.character_z(pos.y)


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var font: Font = Palette.get_display_font()
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	draw_rect(_sky_rect.grow(WALL_PAD), Palette.NAVY, true)
	draw_rect(_sky_rect, Palette.PAPER, true)

	# Print clouds in sky
	var cloud_col := Color(Palette.LIGHT_TEAL.r, Palette.LIGHT_TEAL.g, Palette.LIGHT_TEAL.b, 0.14)
	for cx_f in [0.34, 0.62, 0.84]:
		var cp := Vector2(_sky_rect.position.x + SKY_WIDTH * float(cx_f), _sky_rect.position.y + 110.0 + sin(float(cx_f) * 9.0) * 35.0)
		draw_circle(cp, 46.0, cloud_col)
		draw_circle(cp + Vector2(36.0, 8.0), 34.0, cloud_col)
		draw_circle(cp + Vector2(-36.0, 10.0), 32.0, cloud_col)

	# Left ski launch ramp
	var ramp_poly := PackedVector2Array([
		Vector2(_sky_rect.position.x, _ramp_start.y + 18.0),
		_ramp_start + Vector2(0.0, 18.0),
		_ramp_lip + Vector2(0.0, 18.0),
		Vector2(_ramp_lip.x, _water_y),
		Vector2(_sky_rect.position.x, _water_y),
	])
	draw_colored_polygon(ramp_poly, Palette.MUSTARD)
	draw_polyline(PackedVector2Array([_ramp_start + Vector2(0.0, 18.0), _ramp_lip + Vector2(0.0, 18.0)]), Palette.NAVY, 6.0)
	draw_line(Vector2(_ramp_lip.x, _ramp_lip.y + 18.0), Vector2(_ramp_lip.x, _water_y), Palette.NAVY, 4.0)

	# Ocean water strip
	var water_rect := Rect2(Vector2(_sky_rect.position.x, _water_y), Vector2(SKY_WIDTH, _sky_rect.end.y - _water_y))
	draw_rect(water_rect, Palette.WATER, true)
	draw_line(Vector2(_sky_rect.position.x, _water_y), Vector2(_sky_rect.end.x, _water_y), Palette.NAVY, 4.0)

	# Moving Target Rafts
	for r in _rafts:
		var rx: float = float(r["x"])
		var rw: float = float(r["width"])
		var rr := Rect2(Vector2(rx - rw * 0.5, _water_y - RAFT_HEIGHT), Vector2(rw, RAFT_HEIGHT))
		draw_rect(rr, r["color"], true)
		# Bullseye center tick
		draw_rect(Rect2(Vector2(rx - 14.0, rr.position.y), Vector2(28.0, 8.0)), Palette.PAPER, true)
		draw_rect(rr, Palette.NAVY, false, 4.0)
		draw_string(font, Vector2(rr.position.x, rr.end.y + 28.0), "+%d PTS" % int(r["points"]), HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, 24, Palette.PAPER)

	# Flight counter badge tucked cleanly inside the solid launch ramp base
	var f_num: int = mini(_phase_timer.cycle_index + 1, FLIGHTS_PER_ROUND)
	var badge := Rect2(Vector2(_sky_rect.position.x + 14.0, _water_y - 62.0), Vector2(180.0, 44.0))
	draw_rect(badge, Palette.PAPER, true)
	draw_rect(badge, Palette.NAVY, false, 3.5)
	draw_string(font, Vector2(badge.position.x, badge.position.y + 32.0), "FLIGHT %d / %d" % [f_num, FLIGHTS_PER_ROUND], HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 26, Palette.NAVY)

	draw_rect(_sky_rect, Palette.NAVY, false, 4.5)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	# Glider wings drawn above gliding players (tucked on diving)
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var st: int = int(p["state"])
		var pos: Vector2 = p["pos"]
		if st == FlightState.GLIDING:
			var wing := PackedVector2Array([
				pos + Vector2(-52.0, -44.0),
				pos + Vector2(0.0, -64.0),
				pos + Vector2(52.0, -44.0),
				pos + Vector2(0.0, -34.0),
			])
			_fx_layer.draw_colored_polygon(wing, p["color"])
			_fx_layer.draw_polyline(PackedVector2Array([wing[0], wing[1], wing[2], wing[3], wing[0]]), Palette.NAVY, 3.5)
		elif st == FlightState.DIVING:
			var dive_tri := PackedVector2Array([
				pos + Vector2(-18.0, -42.0),
				pos + Vector2(18.0, -42.0),
				pos + Vector2(0.0, -18.0),
			])
			_fx_layer.draw_colored_polygon(dive_tri, Palette.RED)

	for b in _bursts:
		var t: float = clampf(float(b["age"]) / float(b["max_age"]), 0.0, 1.0)
		var col: Color = b["color"]
		col.a = 1.0 - t
		_fx_layer.draw_arc(b["pos"], lerpf(12.0, float(b["radius"]) * 1.4, t), 0.0, TAU, 20, col, 5.0 * (1.0 - t))
	for c in _callouts:
		var t: float = clampf(float(c["age"]) / float(c["max_age"]), 0.0, 1.0)
		var col: Color = c["color"]
		col.a = 1.0 - smoothstep(0.6, 1.0, t)
		var pos: Vector2 = (c["pos"] as Vector2) + Vector2(0.0, -42.0 * t)
		_fx_layer.draw_string(font, pos - Vector2(85.0, 0.0), str(c["text"]), HORIZONTAL_ALIGNMENT_CENTER, 170.0, 32, col)
