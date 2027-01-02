extends MinigameBase
class_name MinigameEverybodyOut
## #51 Everybody Out!
## Spec: docs/games/051_everybody_out.md
## All-together Co-op side-view puzzle room: stack on shoulders to grab the key,
## unlock the upper exit door, and ride the helper lift so everyone escapes together.

enum CoOpState {
	ACTIVE,
	EXITED,
}

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 60.0
const WIN_HOLD_SEC: float = 1.1

const ROOM_INNER_WIDTH: float = 1520.0
const ROOM_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const PLAYER_HALF_W: float = 28.0
const PLAYER_HEIGHT: float = 96.0
const RUN_SPEED: float = 350.0
const GRAVITY: float = 1650.0
const JUMP_VELOCITY: float = -640.0
const STACK_JUMP_MULT: float = 1.18
const PLAT_HEIGHT: float = 26.0
const LIFT_WIDTH: float = 180.0
const LIFT_SPEED: float = 210.0
const KEY_RADIUS: float = 28.0
const DOOR_WIDTH: float = 96.0
const DOOR_HEIGHT: float = 136.0

const KEY_BONUS: int = 2
const UNLOCK_BONUS: int = 2
const ASSIST_BONUS: int = 1
const EXIT_BONUS: int = 3

var _room_rect: Rect2 = Rect2(200, 160, ROOM_INNER_WIDTH, ROOM_INNER_HEIGHT)
var _floor_y: float = 840.0
var _platforms: Array[Rect2] = []
var _switch_rect: Rect2 = Rect2()
var _lift_rect: Rect2 = Rect2()
var _lift_min_y: float = 420.0
var _lift_max_y: float = 800.0
var _door_rect: Rect2 = Rect2()

var _key_home: Vector2 = Vector2.ZERO
var _key_pos: Vector2 = Vector2.ZERO
var _key_carrier: int = -1
var _door_unlocked: bool = false
var _switch_pressed: bool = false
var _win_hold_timer: float = -1.0
var _all_escaped: bool = false

var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x051C009
	_key_carrier = -1
	_door_unlocked = false
	_switch_pressed = false
	_win_hold_timer = -1.0
	_all_escaped = false
	_seat_order.clear()
	_players.clear()
	_platforms.clear()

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
		play.position.x + (play.size.x - ROOM_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - ROOM_INNER_HEIGHT) * 0.5
	)
	_room_rect = Rect2(origin, Vector2(ROOM_INNER_WIDTH, ROOM_INNER_HEIGHT))
	_floor_y = _room_rect.end.y - 36.0

	# Static puzzle platforms:
	# 0: Main floor
	_platforms.append(Rect2(Vector2(_room_rect.position.x, _floor_y), Vector2(ROOM_INNER_WIDTH, 36.0)))
	# 1: Left mid step
	_platforms.append(Rect2(Vector2(_room_rect.position.x + 280.0, _floor_y - 140.0), Vector2(220.0, PLAT_HEIGHT)))
	# 2: High upper-left Key Alcove (requires shoulder-boost from left mid step or mid bridge!)
	_platforms.append(Rect2(Vector2(_room_rect.position.x + 40.0, _floor_y - 310.0), Vector2(260.0, PLAT_HEIGHT)))
	# 3: Center upper bridge
	_platforms.append(Rect2(Vector2(_room_rect.position.x + 560.0, _floor_y - 240.0), Vector2(280.0, PLAT_HEIGHT)))
	# 4: Upper-right Exit Balcony
	_platforms.append(Rect2(Vector2(_room_rect.end.x - 360.0, _floor_y - 270.0), Vector2(360.0, PLAT_HEIGHT)))

	_key_home = Vector2(_room_rect.position.x + 130.0, _floor_y - 310.0 - 44.0)
	_key_pos = _key_home

	_switch_rect = Rect2(Vector2(_room_rect.position.x + 690.0, _floor_y - 18.0), Vector2(110.0, 18.0))
	_lift_min_y = _floor_y - 270.0
	_lift_max_y = _floor_y - 34.0
	_lift_rect = Rect2(Vector2(_room_rect.end.x - 560.0, _lift_max_y), Vector2(LIFT_WIDTH, PLAT_HEIGHT))
	_door_rect = Rect2(Vector2(_room_rect.end.x - 160.0, _floor_y - 270.0 - DOOR_HEIGHT), Vector2(DOOR_WIDTH, DOOR_HEIGHT))

	var n: int = maxi(MIN_PLAYERS, active_seats.size())
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var sx: float = _room_rect.position.x + 220.0 + 700.0 * (float(i) + 0.5) / float(n)
		var spos := Vector2(sx, _floor_y - 54.0)
		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96
		_players[sidx] = {
			"seat_index": sidx,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"state": CoOpState.ACTIVE,
			"pos": spos,
			"vel": Vector2.ZERO,
			"on_ground": true,
			"standing_on_seat": -1,
			"assist_given": false,
			"bot_jump_cd": 0.0,
		}

	_sync_rigs()
	queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	if _key_carrier == seat_index:
		_key_carrier = -1
		if not _door_unlocked:
			_key_pos = _key_home
	for sidx in _seat_order:
		if sidx != seat_index and int(_players[sidx]["standing_on_seat"]) == seat_index:
			_players[sidx]["standing_on_seat"] = -1
	# Check if all remaining active seats already exited
	if _door_unlocked and _win_hold_timer < 0.0:
		var remaining_active: int = 0
		for sidx in _seat_order:
			if sidx != seat_index and int(_players[sidx]["state"]) == CoOpState.ACTIVE:
				remaining_active += 1
		if remaining_active == 0 and _seat_order.size() > 1:
			_trigger_all_escaped()


func _on_minigame_start() -> void:
	for sidx in _seat_order:
		(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))


func _on_minigame_tick(delta: float) -> void:
	_fx.step(delta)
	if _win_hold_timer >= 0.0:
		_win_hold_timer -= delta
		queue_redraw()
		if _win_hold_timer <= 0.0:
			_finish_coop()
		return

	_step_lift(delta)
	_step_players(delta)
	_step_objectives()
	_sync_rigs()
	queue_redraw()


func _on_minigame_time_up() -> void:
	_finish_coop()


func _trigger_all_escaped() -> void:
	if _win_hold_timer >= 0.0:
		return
	_all_escaped = true
	_win_hold_timer = WIN_HOLD_SEC
	_fx.banner("EVERYBODY MADE IT!", _room_rect.get_center(), Palette.DARK_TEAL)
	_fx.shake(0.22, 6.5)


func _finish_coop() -> void:
	finish_with_result(RoundResult.from_raw_scores(meta, scores, seat_teams, _all_escaped, scoring_mode))


func _step_lift(delta: float) -> void:
	var any_exited: bool = false
	_switch_pressed = false
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		if int(p["state"]) == CoOpState.EXITED:
			any_exited = true
			continue
		var pos: Vector2 = p["pos"]
		var feet := Vector2(pos.x, pos.y + 54.0)
		if feet.x >= _switch_rect.position.x - 16.0 and feet.x <= _switch_rect.end.x + 16.0 and absf(feet.y - _floor_y) <= 12.0:
			_switch_pressed = true
			if not bool(p["assist_given"]):
				p["assist_given"] = true
				add_seat_score(sidx, ASSIST_BONUS)

	var lift_up: bool = _switch_pressed or any_exited
	var target_y: float = _lift_min_y if lift_up else _lift_max_y
	var prev_y: float = _lift_rect.position.y
	if _lift_rect.position.y > target_y:
		_lift_rect.position.y = maxf(target_y, _lift_rect.position.y - LIFT_SPEED * delta)
	elif _lift_rect.position.y < target_y:
		_lift_rect.position.y = minf(target_y, _lift_rect.position.y + LIFT_SPEED * delta)
	var dy: float = _lift_rect.position.y - prev_y
	if absf(dy) > 0.001:
		for sidx in _seat_order:
			var p: Dictionary = _players[sidx]
			if int(p["state"]) != CoOpState.ACTIVE or not bool(p["on_ground"]):
				continue
			var pos: Vector2 = p["pos"]
			if pos.x + PLAYER_HALF_W > _lift_rect.position.x and pos.x - PLAYER_HALF_W < _lift_rect.end.x and absf((pos.y + 54.0) - prev_y) <= 10.0:
				p["pos"] = Vector2(pos.x, _lift_rect.position.y - 54.0)


func _step_players(delta: float) -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		if int(p["state"]) != CoOpState.ACTIVE:
			continue
		p["bot_jump_cd"] = maxf(0.0, float(p["bot_jump_cd"]) - delta)

		var inp: Dictionary = _read_player_input(p)
		var mx: float = clampf(float(inp["mx"]), -1.0, 1.0)
		var want_jump: bool = bool(inp["jump"])

		var vel: Vector2 = p["vel"]
		vel.x = mx * RUN_SPEED
		if want_jump and bool(p["on_ground"]):
			var boost_seat: int = int(p["standing_on_seat"])
			var mult: float = STACK_JUMP_MULT if boost_seat >= 0 else 1.0
			vel.y = JUMP_VELOCITY * mult
			p["on_ground"] = false
			p["standing_on_seat"] = -1
			(p["rig"] as CharacterRig).trigger_squash(Vector2(0.82, 1.24))
			if boost_seat >= 0 and _players.has(boost_seat):
				if not bool(_players[boost_seat]["assist_given"]):
					_players[boost_seat]["assist_given"] = true
					add_seat_score(boost_seat, ASSIST_BONUS)
				_fx.callout((p["pos"] as Vector2) - Vector2(0, 30), "TEAM BOOST!", Palette.MUSTARD, 0.75)

		vel.y = minf(960.0, vel.y + GRAVITY * delta)
		var pos: Vector2 = p["pos"]
		var prev_feet_y: float = pos.y + 54.0
		pos += vel * delta
		pos.x = clampf(pos.x, _room_rect.position.x + PLAYER_HALF_W, _room_rect.end.x - PLAYER_HALF_W)
		if pos.y < _room_rect.position.y + 52.0:
			pos.y = _room_rect.position.y + 52.0
			vel.y = maxf(0.0, vel.y)

		var landed: bool = false
		var on_seat: int = -1
		var new_feet_y: float = pos.y + 54.0
		if vel.y >= 0.0:
			# Static platforms + moving helper lift
			var solids: Array[Rect2] = _platforms.duplicate()
			solids.append(_lift_rect)
			for r in solids:
				if pos.x + PLAYER_HALF_W > r.position.x and pos.x - PLAYER_HALF_W < r.end.x:
					if prev_feet_y <= r.position.y + 14.0 and new_feet_y >= r.position.y:
						pos.y = r.position.y - 54.0
						vel.y = 0.0
						landed = true
						break
			# Teammate shoulders act as solid one-way boost platforms!
			if not landed:
				for other_idx in _seat_order:
					if other_idx == sidx:
						continue
					var o: Dictionary = _players[other_idx]
					if int(o["state"]) != CoOpState.ACTIVE:
						continue
					var opos: Vector2 = o["pos"]
					var head_y: float = opos.y - 38.0
					if absf(pos.x - opos.x) <= PLAYER_HALF_W * 1.9 and prev_feet_y <= head_y + 16.0 and new_feet_y >= head_y:
						pos.y = head_y - 54.0
						vel.y = 0.0
						landed = true
						on_seat = other_idx
						break

		p["on_ground"] = landed
		p["standing_on_seat"] = on_seat
		p["pos"] = pos
		p["vel"] = vel


func _step_objectives() -> void:
	# Key pickup
	if not _door_unlocked and _key_carrier < 0:
		for sidx in _seat_order:
			var p: Dictionary = _players[sidx]
			if int(p["state"]) != CoOpState.ACTIVE:
				continue
			if (p["pos"] as Vector2).distance_to(_key_pos) <= KEY_RADIUS + 42.0:
				_key_carrier = sidx
				add_seat_score(sidx, KEY_BONUS)
				_fx.ring(_key_pos, 52.0, Palette.MUSTARD, 0.32)
				_fx.callout(_key_pos - Vector2(0, 24), "GOT THE KEY!", Palette.MUSTARD, 1.0)
				break

	if _key_carrier >= 0 and _players.has(_key_carrier):
		_key_pos = (_players[_key_carrier]["pos"] as Vector2) + Vector2(0.0, -76.0)

	# Door unlock + player exits
	var door_center: Vector2 = _door_rect.get_center()
	var active_left: int = 0
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		if int(p["state"]) != CoOpState.ACTIVE:
			continue
		var pos: Vector2 = p["pos"]
		if pos.distance_to(door_center) <= 68.0:
			if not _door_unlocked and _key_carrier == sidx:
				_door_unlocked = true
				_key_carrier = -1
				add_seat_score(sidx, UNLOCK_BONUS)
				_fx.shake(0.2, 6.0)
				_fx.ring(door_center, 68.0, Palette.DARK_TEAL, 0.38)
				_fx.callout(door_center - Vector2(0, 56), "EXIT OPEN!", Palette.DARK_TEAL, 1.1)
			if _door_unlocked:
				p["state"] = CoOpState.EXITED
				add_seat_score(sidx, EXIT_BONUS)
				(p["rig"] as CharacterRig).set_pose("win")
				(p["rig"] as CharacterRig).trigger_squash(Vector2(0.84, 1.24))
				_fx.callout(door_center - Vector2(0, 24), "P%d OUT!" % (sidx + 1), Palette.DARK_TEAL, 0.8)
				continue
		active_left += 1

	if _door_unlocked and active_left == 0 and not _seat_order.is_empty():
		_trigger_all_escaped()


func _read_player_input(p: Dictionary) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return {
			"mx": get_seat_move_vector(sidx).x,
			"jump": is_seat_just_pressed(sidx, "confirm"),
		}
	return bot_play(sidx, _compute_bot_input(p))


func _compute_bot_input(p: Dictionary) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	var pos: Vector2 = p["pos"]
	var on_g: bool = bool(p["on_ground"])
	var target_x: float = _door_rect.get_center().x
	var need_jump: bool = false

	# Determine cooperative role among active seats
	var active_list: Array[int] = []
	for id in _seat_order:
		if int(_players[id]["state"]) == CoOpState.ACTIVE:
			active_list.append(id)
	var rank_i: int = active_list.find(sidx)

	if not _door_unlocked and _key_carrier < 0:
		var mid_step_x: float = _platforms[1].get_center().x
		var alcove_edge_x: float = _platforms[2].end.x - 40.0
		if rank_i == 0 and active_list.size() >= 2:
			# Stand on the left mid step as a cooperative shoulder booster!
			target_x = _platforms[1].position.x + 56.0
			if pos.y > _platforms[1].position.y - 30.0 and absf(pos.x - mid_step_x) < 160.0 and on_g:
				need_jump = true
		else:
			# Climb mid step -> jump off booster's shoulders -> Key Alcove!
			if pos.y > _platforms[1].position.y - 30.0:
				target_x = mid_step_x
				if absf(pos.x - mid_step_x) < 160.0 and on_g:
					need_jump = true
			elif pos.y > _platforms[2].position.y - 30.0:
				var booster: Dictionary = _players[active_list[0]]
				target_x = float((booster["pos"] as Vector2).x) if int(p["standing_on_seat"]) < 0 else alcove_edge_x
				if on_g and (absf(pos.x - target_x) < 110.0 or int(p["standing_on_seat"]) >= 0):
					need_jump = true
			else:
				target_x = _key_pos.x
	else:
		# Key acquired or door unlocked! One helper holds switch until lift rises if nobody exited yet.
		var any_exited: bool = active_list.size() < _seat_order.size()
		if not any_exited and rank_i == active_list.size() - 1 and _key_carrier != sidx and active_list.size() >= 2 and pos.y > _floor_y - 120.0:
			target_x = _switch_rect.get_center().x
		else:
			# Head onto helper lift or center bridge toward Exit Balcony
			var exit_y: float = _platforms[4].position.y
			if pos.y > exit_y - 20.0:
				if _lift_rect.position.y > _lift_min_y + 40.0 and pos.x > _lift_rect.position.x - 140.0:
					target_x = _lift_rect.get_center().x
					if absf(pos.x - _lift_rect.get_center().x) < 150.0 and on_g and pos.y > _lift_rect.position.y:
						need_jump = true
				elif pos.x < _platforms[3].position.x:
					target_x = _platforms[1].get_center().x if pos.y > _platforms[1].position.y - 20.0 else _platforms[3].get_center().x
					if on_g and absf(pos.x - target_x) < 160.0:
						need_jump = true
				else:
					target_x = _lift_rect.get_center().x
					if on_g and absf(pos.x - _lift_rect.get_center().x) < 160.0:
						need_jump = true
			else:
				target_x = _door_rect.get_center().x
				if on_g and pos.x < _platforms[4].position.x and absf(pos.x - _platforms[4].position.x) < 180.0:
					need_jump = true

	if need_jump and float(p["bot_jump_cd"]) <= 0.0:
		p["bot_jump_cd"] = 0.42
	else:
		need_jump = false
	var dx: float = target_x - pos.x
	return {"mx": clampf(dx / 38.0, -1.0, 1.0), "jump": need_jump}


func _sync_rigs() -> void:
	var exited_idx: int = 0
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var rig: CharacterRig = p["rig"]
		if int(p["state"]) == CoOpState.EXITED:
			var bx: float = _room_rect.end.x - 320.0 + float(exited_idx) * 34.0
			exited_idx += 1
			rig.position = Vector2(bx, _platforms[4].position.y - 54.0) + _fx.shake_offset
			rig.z_index = ArenaController.character_z(rig.position.y) - 10
		else:
			var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
			rig.position = pos
			rig.z_index = ArenaController.character_z(pos.y)


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var font: Font = Palette.get_display_font()
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var inner := Rect2(_room_rect.position + _fx.shake_offset, _room_rect.size)
	draw_rect(inner.grow(WALL_PAD), Palette.NAVY, true)
	draw_rect(inner, Palette.PAPER, true)

	# Platforms
	for i in range(_platforms.size()):
		var r := Rect2(_platforms[i].position + _fx.shake_offset, _platforms[i].size)
		draw_rect(r, Palette.NAVY if i == 0 else Palette.DARK_TEAL, true)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 7.0)), Palette.MUSTARD, true)
		draw_rect(r, Palette.NAVY, false, 3.0)

	# Lift track & moving Helper Lift
	var lr := Rect2(_lift_rect.position + _fx.shake_offset, _lift_rect.size)
	draw_line(Vector2(lr.get_center().x, _lift_min_y + _fx.shake_offset.y), Vector2(lr.get_center().x, _floor_y + _fx.shake_offset.y), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.25), 6.0)
	draw_rect(lr, Palette.MUSTARD, true)
	draw_rect(lr, Palette.NAVY, false, 3.5)
	draw_string(font, Vector2(lr.position.x, lr.position.y + 21.0), "LIFT", HORIZONTAL_ALIGNMENT_CENTER, lr.size.x, 20, Palette.NAVY)

	# Floor Switch
	var sw := Rect2(_switch_rect.position + _fx.shake_offset, _switch_rect.size)
	draw_rect(sw, Palette.LIGHT_TEAL if _switch_pressed else Palette.RED, true)
	draw_rect(sw, Palette.NAVY, false, 3.0)
	draw_string(font, Vector2(sw.position.x - 30.0, sw.position.y - 8.0), "LIFT SWITCH", HORIZONTAL_ALIGNMENT_CENTER, sw.size.x + 60.0, 20, Palette.NAVY)

	# Exit Door
	var dr := Rect2(_door_rect.position + _fx.shake_offset, _door_rect.size)
	draw_rect(dr, Palette.DARK_TEAL if _door_unlocked else Palette.RED, true)
	draw_rect(dr, Palette.NAVY, false, 5.0)
	draw_string(font, Vector2(dr.position.x - 30.0, dr.position.y - 10.0), "EXIT OPEN!" if _door_unlocked else "LOCKED", HORIZONTAL_ALIGNMENT_CENTER, dr.size.x + 60.0, 24, Palette.DARK_TEAL if _door_unlocked else Palette.RED)

	# Top progress pill
	var out_n: int = 0
	for sidx in _seat_order:
		if int(_players[sidx]["state"]) == CoOpState.EXITED:
			out_n += 1
	var pill := Rect2(Vector2(inner.position.x + 16.0, inner.position.y + 12.0), Vector2(310.0, 44.0))
	draw_rect(pill, Palette.DARK_TEAL if _door_unlocked else Palette.MUSTARD, true)
	draw_rect(pill, Palette.NAVY, false, 3.5)
	var status_txt: String = "ESCAPED: %d / %d" % [out_n, _seat_order.size()] if _door_unlocked else "STACK FOR THE KEY!"
	draw_string(font, Vector2(pill.position.x, pill.position.y + 31.0), status_txt, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 26, Palette.PAPER if _door_unlocked else Palette.NAVY)

	draw_rect(inner, Palette.NAVY, false, 4.5)


func _draw_fx() -> void:
	if not _door_unlocked:
		var kp: Vector2 = _key_pos + _fx.shake_offset
		_fx.draw_circle(kp + Vector2(-12, 0), 14.0, Palette.MUSTARD)
		_fx.draw_arc(kp + Vector2(-12, 0), 14.0, 0.0, TAU, 18, Palette.NAVY, 4.0)
		_fx.draw_line(kp + Vector2(2, 0), kp + Vector2(32, 0), Palette.NAVY, 7.0)
		_fx.draw_line(kp + Vector2(2, 0), kp + Vector2(32, 0), Palette.MUSTARD, 3.0)
		_fx.draw_line(kp + Vector2(20, 0), kp + Vector2(20, 14), Palette.NAVY, 5.0)
		_fx.draw_line(kp + Vector2(29, 0), kp + Vector2(29, 14), Palette.NAVY, 5.0)
