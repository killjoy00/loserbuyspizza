extends MinigameBase
class_name MinigameLookBothWays
## #69 Look Both Ways!
## Spec: docs/games/069_look_both_ways.md
## Free-for-all (2-8p) street crossing: weave across six alternating lanes of traffic
## to board the yellow city bus at the top curb.

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 30.0
const FINAL_BUS_SEC: float = 10.0
const MAIN_CROSS_DURATION: float = ROUND_DURATION - FINAL_BUS_SEC

const ROAD_INNER_WIDTH: float = 1520.0
const CURB_HEIGHT: float = 96.0
const LANE_COUNT: int = 6
const LANE_HEIGHT: float = 88.0
const ROAD_INNER_HEIGHT: float = CURB_HEIGHT * 2.0 + float(LANE_COUNT) * LANE_HEIGHT
const WALL_PAD: float = 20.0

const PLAYER_RADIUS: float = 30.0
const WALK_SPEED: float = 360.0
const HOP_IMPULSE: float = 420.0
const HOP_COOLDOWN: float = 0.85
const HIT_SHIELD_SEC: float = 0.75
const SPAWN_SHIELD_SEC: float = 0.45

const CAR_WIDTH: float = 132.0
const CAR_HEIGHT: float = 54.0
const CAR_GAP_MIN: float = 240.0
const TRAFFIC_SPEED_MIN: float = 175.0
const TRAFFIC_SPEED_MAX: float = 320.0
const FINAL_SPEED_MULT: float = 1.22

const BOARD_POINTS: int = 1
const FINAL_BOARD_POINTS: int = 2

var _road_rect: Rect2 = Rect2(200, 160, ROAD_INNER_WIDTH, ROAD_INNER_HEIGHT)
var _elapsed: float = 0.0
var _final_bus_announced: bool = false
var _bus_flash: float = 0.0

var _lanes: Array[Dictionary] = []
var _vehicles: Array[Dictionary] = []
var _seat_order: Array[int] = []
var _players: Dictionary = {}
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x069B055
	_elapsed = 0.0
	_final_bus_announced = false
	_bus_flash = 0.0
	_lanes.clear()
	_vehicles.clear()
	_seat_order.clear()
	_players.clear()

	for child in get_children():
		child.queue_free()

	z_index = ArenaController.Z_FLOOR
	_fx = GameFx.new(fx_rng)
	add_child(_fx)

	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var play: Rect2 = ArenaController.playable_rect(vp, 64.0)
	var origin := Vector2(
		play.position.x + (play.size.x - ROAD_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - ROAD_INNER_HEIGHT) * 0.5
	)
	_road_rect = Rect2(origin, Vector2(ROAD_INNER_WIDTH, ROAD_INNER_HEIGHT))

	_build_traffic()

	var count: int = maxi(1, active_seats.size())
	var curb_y: float = _road_rect.end.y - CURB_HEIGHT * 0.5
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var frac: float = (float(i) + 1.0) / float(count + 1)
		var spos := Vector2(_road_rect.position.x + _road_rect.size.x * frac, curb_y)

		var mover := TopdownMover.new()
		mover.move_speed = WALK_SPEED
		mover.accel = 2400.0
		mover.friction = 1800.0
		mover.knockback_decay = 9.0

		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96
		rig.z_index = ArenaController.character_z(spos.y)

		_players[sidx] = {
			"seat_index": sidx,
			"is_bot": bool(seat.get("is_bot", false)),
			"spawn_x": spos.x,
			"pos": spos,
			"mover": mover,
			"rig": rig,
			"hop_cd": 0.0,
			"shield": SPAWN_SHIELD_SEC,
		}
		scores[sidx] = 0
		set_seat_score(sidx, 0)

	queue_redraw()


func _build_traffic() -> void:
	var car_colors: Array[Color] = [
		Palette.RED,
		Palette.DARK_TEAL,
		Palette.NAVY,
	]
	var wrap_span: float = ROAD_INNER_WIDTH + CAR_WIDTH * 2.0
	for lane_idx in range(LANE_COUNT):
		var dir: float = 1.0 if (lane_idx % 2 == 0) else -1.0
		var speed: float = rng.randf_range(TRAFFIC_SPEED_MIN, TRAFFIC_SPEED_MAX)
		if lane_idx == 2 or lane_idx == 3:
			speed = maxf(speed, 245.0)
		var lane_y: float = _road_rect.position.y + CURB_HEIGHT + (float(lane_idx) + 0.5) * LANE_HEIGHT
		_lanes.append({
			"index": lane_idx,
			"dir": dir,
			"speed": speed,
			"y": lane_y,
		})

		var num_cars: int = rng.randi_range(3, 4)
		var slot_w: float = wrap_span / float(num_cars)
		var base_offset: float = rng.randf_range(0.0, slot_w)
		for c in range(num_cars):
			var car_w: float = CAR_WIDTH if rng.randf() < 0.72 else CAR_WIDTH + 34.0
			var max_jitter: float = maxf(0.0, slot_w - car_w - CAR_GAP_MIN)
			var cx: float = _road_rect.position.x - CAR_WIDTH + fposmod(base_offset + float(c) * slot_w + rng.randf_range(0.0, max_jitter), wrap_span)
			_vehicles.append({
				"lane": lane_idx,
				"x": cx,
				"y": lane_y,
				"w": car_w,
				"h": CAR_HEIGHT,
				"dir": dir,
				"speed": speed,
				"color": car_colors[(lane_idx + c) % car_colors.size()],
			})


func _on_minigame_start() -> void:
	_elapsed = 0.0
	_final_bus_announced = false
	for sidx in _seat_order:
		if _players.has(sidx):
			(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))
	queue_redraw()


func _is_final_bus() -> bool:
	return _elapsed >= MAIN_CROSS_DURATION


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_bus_flash = maxf(0.0, _bus_flash - delta * 2.5)
	_fx.step(delta)

	if _is_final_bus() and not _final_bus_announced:
		_final_bus_announced = true
		_fx.callout(
			Vector2(_road_rect.get_center().x, _road_rect.position.y + CURB_HEIGHT * 0.65),
			"FINAL BUS! x2",
			Palette.RED,
			1.3,
			true
		)

	var speed_mult: float = FINAL_SPEED_MULT if _is_final_bus() else 1.0
	var min_x: float = _road_rect.position.x - CAR_WIDTH
	var max_x: float = _road_rect.end.x + CAR_WIDTH
	var span: float = max_x - min_x
	for v in _vehicles:
		var nx: float = float(v["x"]) + float(v["dir"]) * float(v["speed"]) * speed_mult * delta
		if nx > max_x:
			nx -= span
		elif nx < min_x:
			nx += span
		v["x"] = nx

	var bus_line_y: float = _road_rect.position.y + CURB_HEIGHT + 8.0
	var curb_y: float = _road_rect.end.y - CURB_HEIGHT * 0.5

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		p["hop_cd"] = maxf(0.0, float(p["hop_cd"]) - delta)
		p["shield"] = maxf(0.0, float(p["shield"]) - delta)

		var move_in := Vector2.ZERO
		var want_hop := false
		if bool(p["is_bot"]):
			var bot_out: Dictionary = _bot_decide(p, speed_mult)
			var filtered: Dictionary = bot_play(sidx, bot_out)
			move_in = filtered.get("move", Vector2.ZERO)
			want_hop = bool(filtered.get("hop", false))
		else:
			move_in = get_seat_move_vector(sidx)
			want_hop = is_seat_just_pressed(sidx, "confirm")

		var mover: TopdownMover = p["mover"]
		var rig: CharacterRig = p["rig"]
		if want_hop and float(p["hop_cd"]) <= 0.0:
			var hop_dir: Vector2 = move_in.normalized() if move_in.length() > 0.15 else Vector2.UP
			mover.apply_impulse(hop_dir * HOP_IMPULSE)
			p["hop_cd"] = HOP_COOLDOWN
			stats[sidx]["presses"] += 1
			rig.trigger_squash(Vector2(0.84, 1.2))
			_fx.ring(p["pos"], 28.0, Palette.DARK_TEAL, 0.22)

		var step_v: Vector2 = mover.step(move_in, delta)
		var npos: Vector2 = (p["pos"] as Vector2) + step_v
		npos.x = clampf(npos.x, _road_rect.position.x + PLAYER_RADIUS, _road_rect.end.x - PLAYER_RADIUS)
		npos.y = clampf(npos.y, _road_rect.position.y + PLAYER_RADIUS, _road_rect.end.y - PLAYER_RADIUS)
		p["pos"] = npos

		# Check bus boarding at top curb.
		if npos.y <= bus_line_y:
			var pts: int = FINAL_BOARD_POINTS if _is_final_bus() else BOARD_POINTS
			scores[sidx] = int(scores.get(sidx, 0)) + pts
			set_seat_score(sidx, int(scores[sidx]))
			_bus_flash = 1.0
			_fx.ring(npos, 64.0, Palette.MUSTARD, 0.38)
			_fx.callout(
				Vector2(npos.x, _road_rect.position.y + CURB_HEIGHT * 0.6),
				"BOARDED! +%d" % pts,
				Palette.MUSTARD,
				0.9,
				true
			)
			var reset_pos := Vector2(float(p["spawn_x"]), curb_y)
			p["pos"] = reset_pos
			mover.velocity = Vector2.ZERO
			mover.knockback = Vector2.ZERO
			p["shield"] = SPAWN_SHIELD_SEC
			rig.position = reset_pos + _fx.shake_offset
			rig.z_index = ArenaController.character_z(reset_pos.y)
			rig.trigger_squash(Vector2(1.2, 0.82))
			continue

		# Check traffic collisions (one-lane bump back, never traps outside arena).
		if float(p["shield"]) <= 0.0:
			for v in _vehicles:
				var half_w: float = float(v["w"]) * 0.5
				var half_h: float = float(v["h"]) * 0.5
				var vrect := Rect2(float(v["x"]) - half_w, float(v["y"]) - half_h, float(v["w"]), float(v["h"]))
				if _circle_hits_rect(npos, PLAYER_RADIUS * 0.78, vrect):
					var bumped_y: float = minf(npos.y + LANE_HEIGHT, curb_y)
					p["pos"] = Vector2(npos.x, bumped_y)
					mover.velocity = Vector2.ZERO
					mover.knockback = Vector2(float(v["dir"]) * 120.0, 90.0)
					p["shield"] = HIT_SHIELD_SEC
					_fx.ring(npos, 56.0, Palette.RED, 0.32)
					_fx.callout(npos + Vector2(0, -36), "HONK!", Palette.RED, 0.7, true)
					_fx.shake(0.18, 7.0)
					rig.trigger_squash(Vector2(1.28, 0.74))
					break

		rig.position = (p["pos"] as Vector2) + _fx.shake_offset
		rig.z_index = ArenaController.character_z((p["pos"] as Vector2).y)
		if float(p["shield"]) > 0.0:
			rig.modulate.a = 0.62 if int(floor(_elapsed * 10.0)) % 2 == 0 else 1.0
		else:
			rig.modulate.a = 1.0

	queue_redraw()


func _on_minigame_time_up() -> void:
	_finish_race()


func _bot_decide(p: Dictionary, speed_mult: float) -> Dictionary:
	var pos: Vector2 = p["pos"]
	var skill: float = float(BOT_SKILL.get(bot_level, 0.8))
	var look_y: float = pos.y - LANE_HEIGHT * 0.72
	var ahead_lane: int = int(floor((look_y - (_road_rect.position.y + CURB_HEIGHT)) / LANE_HEIGHT))

	var blocked: bool = false
	var block_dir: float = 1.0
	if ahead_lane >= 0 and ahead_lane < LANE_COUNT:
		var lookahead_t: float = lerpf(0.28, 0.56, skill)
		for v in _vehicles:
			if int(v["lane"]) != ahead_lane:
				continue
			var vx: float = float(v["x"])
			var vdir: float = float(v["dir"])
			var vspeed: float = float(v["speed"]) * speed_mult
			var future_x: float = vx + vdir * vspeed * lookahead_t
			var half_w: float = float(v["w"]) * 0.5 + PLAYER_RADIUS + 26.0
			if (pos.x >= minf(vx, future_x) - half_w) and (pos.x <= maxf(vx, future_x) + half_w):
				blocked = true
				block_dir = vdir
				break

	if not blocked:
		var hop: bool = float(p["hop_cd"]) <= 0.0 and ahead_lane >= 0 and ahead_lane < LANE_COUNT and rng.randf() < (0.04 + 0.04 * skill)
		return {"move": Vector2.UP, "hop": hop}

	var side_x: float = -block_dir * 0.55 if absf(pos.x - _road_rect.get_center().x) < ROAD_INNER_WIDTH * 0.42 else (1.0 if pos.x < _road_rect.get_center().x else -1.0) * 0.55
	return {"move": Vector2(side_x, 0.12).normalized(), "hop": false}


func _finish_race() -> void:
	var curb_y: float = _road_rect.end.y - CURB_HEIGHT * 0.5
	var bus_y: float = _road_rect.position.y + CURB_HEIGHT
	var span_y: float = maxf(1.0, curb_y - bus_y)
	var keys: Dictionary = {}
	for sidx in _seat_order:
		var sc: int = int(scores.get(sidx, 0))
		var prog: float = 0.0
		if _players.has(sidx):
			var py: float = float((_players[sidx]["pos"] as Vector2).y)
			prog = clampf((curb_y - py) / span_y, 0.0, 1.0)
		keys[sidx] = [sc, int(round(prog * 1000.0))]
	finish_with_sort_keys(keys)


func _on_seat_leaving(_seat_index: int) -> void:
	pass


func _circle_hits_rect(center: Vector2, radius: float, rect: Rect2) -> bool:
	var closest := Vector2(
		clampf(center.x, rect.position.x, rect.end.x),
		clampf(center.y, rect.position.y, rect.end.y)
	)
	return center.distance_squared_to(closest) <= radius * radius


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var road := Rect2(_road_rect.position + _fx.shake_offset, _road_rect.size)
	draw_rect(road.grow(WALL_PAD), Palette.NAVY)
	draw_rect(road, Color("#D8D2C2"))

	var top_curb := Rect2(road.position.x, road.position.y, road.size.x, CURB_HEIGHT)
	var bot_curb := Rect2(road.position.x, road.end.y - CURB_HEIGHT, road.size.x, CURB_HEIGHT)
	draw_rect(top_curb, Palette.PAPER)
	draw_rect(bot_curb, Palette.PAPER)
	draw_line(Vector2(road.position.x, top_curb.end.y), Vector2(road.end.x, top_curb.end.y), Palette.NAVY, 4.0)
	draw_line(Vector2(road.position.x, bot_curb.position.y), Vector2(road.end.x, bot_curb.position.y), Palette.NAVY, 4.0)

	for sx in range(int(road.position.x + 36.0), int(road.end.x - 36.0), 76):
		draw_rect(Rect2(float(sx), top_curb.end.y + 4.0, 36.0, 10.0), Color(Palette.PAPER, 0.72))
		draw_rect(Rect2(float(sx), bot_curb.position.y - 14.0, 36.0, 10.0), Color(Palette.PAPER, 0.72))

	for i in range(1, LANE_COUNT):
		var ly: float = road.position.y + CURB_HEIGHT + float(i) * LANE_HEIGHT
		var dash_col := Palette.MUSTARD if i == 3 else Color(Palette.PAPER, 0.75)
		var x: float = road.position.x + 24.0
		while x < road.end.x - 24.0:
			draw_line(Vector2(x, ly), Vector2(minf(x + 42.0, road.end.x - 24.0), ly), dash_col, 3.0)
			x += 78.0

	# City Bus parked along the top curb.
	var bus_w: float = 520.0
	var bus_h: float = 68.0
	var bus_rect := Rect2(road.get_center().x - bus_w * 0.5, road.position.y + 12.0, bus_w, bus_h)
	var bus_fill := Palette.MUSTARD.lerp(Palette.PAPER, _bus_flash * 0.55)
	draw_rect(bus_rect, bus_fill)
	draw_rect(bus_rect, Palette.NAVY, false, 4.0)
	for w_i in range(6):
		var win := Rect2(bus_rect.position.x + 24.0 + float(w_i) * 78.0, bus_rect.position.y + 14.0, 56.0, 26.0)
		draw_rect(win, Palette.DARK_TEAL)
		draw_rect(win, Palette.NAVY, false, 2.0)

	var font: Font = Palette.get_display_font()
	var bus_label := "FINAL BUS! x2" if _is_final_bus() else "CITY BUS — BOARD HERE"
	var label_col := Palette.RED if _is_final_bus() else Palette.NAVY
	draw_string(font, Vector2(road.position.x + 28.0, road.position.y + 58.0), bus_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, label_col)
	draw_string(font, Vector2(road.position.x + 28.0, road.end.y - 36.0), "START CURB", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(Palette.NAVY, 0.55))

	# Vehicles.
	for v in _vehicles:
		var vw: float = float(v["w"])
		var vh: float = float(v["h"])
		var vx: float = float(v["x"]) + _fx.shake_offset.x
		var vy: float = float(v["y"]) + _fx.shake_offset.y
		var vrect := Rect2(vx - vw * 0.5, vy - vh * 0.5, vw, vh)
		var clipped: Rect2 = vrect.intersection(road)
		if clipped.size.x <= 2.0 or clipped.size.y <= 2.0:
			continue
		var vcol: Color = v["color"]
		draw_rect(clipped, vcol)
		draw_rect(clipped, Palette.NAVY, false, 3.0)
		var dir: float = float(v["dir"])
		var front_x: float = vrect.end.x - 24.0 if dir > 0.0 else vrect.position.x + 8.0
		var wind := Rect2(front_x, vrect.position.y + 8.0, 16.0, vh - 16.0).intersection(road)
		if wind.size.x > 2.0:
			draw_rect(wind, Palette.PAPER)
		var light_x: float = vrect.end.x - 4.0 if dir > 0.0 else vrect.position.x + 4.0
		if light_x >= road.position.x and light_x <= road.end.x:
			draw_circle(Vector2(light_x, vy - vh * 0.28), 5.0, Palette.MUSTARD)
			draw_circle(Vector2(light_x, vy + vh * 0.28), 5.0, Palette.MUSTARD)
