extends MinigameBase
class_name MinigameNobodyMove
## #99 Nobody Move!
## Spec: docs/games/099_nobody_move.md
## Free-for-all (2-8p) Red Light, Green Light sprint: rush across five gallery zones
## while the Spotlight Sentinel looks away, freeze dead still before RED locks in.

enum LightPhase {
	GREEN,
	WARN,
	RED,
}

enum RunnerState {
	RUNNING,
	CAUGHT,
	FINISHED,
}

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 45.0
const FINAL_SPRINT_SEC: float = 15.0
const WIN_HOLD_SEC: float = 1.1

const HALL_INNER_WIDTH: float = 1520.0
const HALL_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const ZONE_COUNT: int = 5
const START_MARGIN_X: float = 110.0
const FINISH_MARGIN_X: float = 150.0

const PLAYER_RADIUS: float = 32.0
const SPRINT_SPEED: float = 335.0
const BRAKE_DECEL: float = 2400.0
const HOP_IMPULSE: float = 370.0
const HOP_COOLDOWN: float = 1.15

const GREEN_MIN_SEC: float = 1.5
const GREEN_MAX_SEC: float = 3.2
const WARN_SEC: float = 0.62
const FINAL_WARN_MULT: float = 0.82
const RED_MIN_SEC: float = 1.3
const RED_MAX_SEC: float = 2.3
const RED_GRACE_SEC: float = 0.16
const MOVE_TOLERANCE: float = 42.0
const CAUGHT_HOLD_SEC: float = 0.65
const WARN_FLICKER_HZ: float = 2.6

const MAX_DISTANCE_SCORE: int = 100
const FINISH_BONUS_BASE: int = 20

var _hall_rect: Rect2 = Rect2(200, 160, HALL_INNER_WIDTH, HALL_INNER_HEIGHT)
var _start_x: float = 310.0
var _finish_x: float = 1570.0
var _zone_width: float = 252.0

var _elapsed: float = 0.0
var _light_phase: int = LightPhase.GREEN
var _light_timer: float = 2.2
var _red_age: float = 0.0
var _finishers_count: int = 0
var _win_hold_timer: float = -1.0

var _seat_order: Array[int] = []
var _players: Dictionary = {}
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x099F4E2
	_elapsed = 0.0
	_light_phase = LightPhase.GREEN
	_light_timer = rng.randf_range(GREEN_MIN_SEC, GREEN_MAX_SEC)
	_red_age = 0.0
	_finishers_count = 0
	_win_hold_timer = -1.0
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
		play.position.x + (play.size.x - HALL_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - HALL_INNER_HEIGHT) * 0.5
	)
	_hall_rect = Rect2(origin, Vector2(HALL_INNER_WIDTH, HALL_INNER_HEIGHT))
	_start_x = _hall_rect.position.x + START_MARGIN_X
	_finish_x = _hall_rect.end.x - FINISH_MARGIN_X
	_zone_width = (_finish_x - _start_x) / float(ZONE_COUNT)

	var count: int = maxi(1, active_seats.size())
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var lane_y: float = _hall_rect.position.y + 64.0 + (_hall_rect.size.y - 128.0) * (float(i) + 0.5) / float(count)
		var spos := Vector2(_start_x, lane_y)

		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96
		rig.z_index = ArenaController.character_z(spos.y)

		_players[sidx] = {
			"seat_index": sidx,
			"is_bot": bool(seat.get("is_bot", false)),
			"pos": spos,
			"vel": Vector2.ZERO,
			"state": RunnerState.RUNNING,
			"hop_cd": 0.0,
			"caught_timer": 0.0,
			"caught_target_x": _start_x,
			"rig": rig,
		}
		scores[sidx] = 0
		set_seat_score(sidx, 0)

	queue_redraw()


func _on_minigame_start() -> void:
	_elapsed = 0.0
	for sidx in _seat_order:
		if _players.has(sidx):
			(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))
	queue_redraw()


func _is_final_sprint() -> bool:
	return _elapsed >= (ROUND_DURATION - FINAL_SPRINT_SEC)


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_fx.step(delta)

	if _win_hold_timer >= 0.0:
		_win_hold_timer -= delta
		if _win_hold_timer <= 0.0:
			finish_with_current_scores()
			return
		queue_redraw()
		return

	# Advance Spotlight Sentinel phase cycle.
	_light_timer -= delta
	if _light_phase == LightPhase.RED:
		_red_age += delta
	if _light_timer <= 0.0:
		if _light_phase == LightPhase.GREEN:
			_light_phase = LightPhase.WARN
			var mult: float = FINAL_WARN_MULT if _is_final_sprint() else 1.0
			_light_timer = WARN_SEC * mult
		elif _light_phase == LightPhase.WARN:
			_light_phase = LightPhase.RED
			_light_timer = rng.randf_range(RED_MIN_SEC, RED_MAX_SEC)
			_red_age = 0.0
		else:
			_light_phase = LightPhase.GREEN
			_light_timer = rng.randf_range(GREEN_MIN_SEC, GREEN_MAX_SEC)
			_red_age = 0.0

	var new_finishers: Array[int] = []

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		p["hop_cd"] = maxf(0.0, float(p["hop_cd"]) - delta)
		var rig: CharacterRig = p["rig"]
		var st: int = int(p["state"])

		if st == RunnerState.FINISHED:
			rig.position = (p["pos"] as Vector2) + _fx.shake_offset
			rig.z_index = ArenaController.character_z((p["pos"] as Vector2).y)
			continue

		if st == RunnerState.CAUGHT:
			p["caught_timer"] = maxf(0.0, float(p["caught_timer"]) - delta)
			var cur_p: Vector2 = p["pos"]
			cur_p.x = lerpf(cur_p.x, float(p["caught_target_x"]), clampf(10.0 * delta, 0.0, 1.0))
			p["pos"] = cur_p
			p["vel"] = Vector2.ZERO
			_update_distance_score(sidx, cur_p.x)
			rig.position = cur_p + _fx.shake_offset
			rig.z_index = ArenaController.character_z(cur_p.y)
			rig.modulate = Color(1.0, 0.65, 0.65, 1.0)
			if float(p["caught_timer"]) <= 0.0:
				p["state"] = RunnerState.RUNNING
				rig.modulate = Color.WHITE
			continue

		# Runner is RUNNING.
		var move_in := Vector2.ZERO
		var want_hop := false
		if bool(p["is_bot"]):
			var bot_out: Dictionary = _bot_decide(p)
			var filtered: Dictionary = bot_play(sidx, bot_out)
			move_in = filtered.get("move", Vector2.ZERO)
			want_hop = bool(filtered.get("hop", false))
		else:
			move_in = get_seat_move_vector(sidx)
			want_hop = is_seat_just_pressed(sidx, "confirm")

		var vel: Vector2 = p["vel"]
		if want_hop and float(p["hop_cd"]) <= 0.0:
			var hdir := Vector2(1.0, clampf(move_in.y * 0.35, -0.35, 0.35)).normalized()
			vel = hdir * (SPRINT_SPEED + HOP_IMPULSE * 0.65)
			p["hop_cd"] = HOP_COOLDOWN
			stats[sidx]["presses"] += 1
			rig.trigger_squash(Vector2(1.24, 0.78))
			_fx.ring(p["pos"], 32.0, Palette.DARK_TEAL, 0.24)
		elif move_in.length() > 0.14:
			var target_v := Vector2(move_in.x, move_in.y * 0.55).limit_length(1.0) * SPRINT_SPEED
			vel = vel.move_toward(target_v, BRAKE_DECEL * delta)
		else:
			vel = vel.move_toward(Vector2.ZERO, BRAKE_DECEL * delta)

		p["vel"] = vel
		var npos: Vector2 = (p["pos"] as Vector2) + vel * delta
		npos.x = clampf(npos.x, _start_x - 24.0, _hall_rect.end.x - PLAYER_RADIUS)
		npos.y = clampf(npos.y, _hall_rect.position.y + PLAYER_RADIUS + 8.0, _hall_rect.end.y - PLAYER_RADIUS - 8.0)
		p["pos"] = npos

		# Check RED light violation after grace window.
		if _light_phase == LightPhase.RED and _red_age >= RED_GRACE_SEC:
			if vel.length() > MOVE_TOLERANCE or move_in.length() > 0.22:
				p["state"] = RunnerState.CAUGHT
				p["caught_timer"] = CAUGHT_HOLD_SEC
				p["caught_target_x"] = maxf(_start_x, npos.x - _zone_width)
				p["vel"] = Vector2.ZERO
				rig.trigger_squash(Vector2(1.3, 0.7))
				_fx.ring(npos, 60.0, Palette.RED, 0.38)
				_fx.callout(npos + Vector2(0, -38), "CAUGHT!", Palette.RED, 0.8, true)
				_fx.shake(0.2, 8.0)
				continue

		# Check finish crossing.
		if npos.x >= _finish_x:
			p["state"] = RunnerState.FINISHED
			p["vel"] = Vector2.ZERO
			p["pos"] = Vector2(_finish_x + 42.0, npos.y)
			new_finishers.append(sidx)
		else:
			_update_distance_score(sidx, npos.x)

		rig.position = (p["pos"] as Vector2) + _fx.shake_offset
		rig.z_index = ArenaController.character_z((p["pos"] as Vector2).y)
		rig.modulate = Color.WHITE

	# Award simultaneous finishers identical finish-order bonus.
	if not new_finishers.is_empty():
		var bonus: int = maxi(1, FINISH_BONUS_BASE - _finishers_count)
		for fidx in new_finishers:
			scores[fidx] = MAX_DISTANCE_SCORE + bonus
			set_seat_score(fidx, int(scores[fidx]))
			if _players.has(fidx):
				var fp: Dictionary = _players[fidx]
				var frig: CharacterRig = fp["rig"]
				frig.set_pose("win")
				frig.trigger_squash(Vector2(0.84, 1.24))
				_fx.ring(fp["pos"], 72.0, Palette.MUSTARD, 0.45)
				_fx.callout((fp["pos"] as Vector2) + Vector2(-40, -40), "FINISH! +%d" % bonus, Palette.MUSTARD, 1.0, true)
		_finishers_count += new_finishers.size()
		_check_all_finished()

	queue_redraw()


func _update_distance_score(sidx: int, pos_x: float) -> void:
	var span: float = maxf(1.0, _finish_x - _start_x)
	var frac: float = clampf((pos_x - _start_x) / span, 0.0, 0.99)
	var dist_score: int = int(floor(frac * float(MAX_DISTANCE_SCORE)))
	scores[sidx] = dist_score
	set_seat_score(sidx, dist_score)


func _check_all_finished(excluding_seat: int = -1) -> void:
	var remaining: int = 0
	for sidx in _seat_order:
		if sidx == excluding_seat:
			continue
		if _players.has(sidx):
			remaining += 1
			if int(_players[sidx]["state"]) != RunnerState.FINISHED:
				return
	if remaining > 0 and _win_hold_timer < 0.0:
		_win_hold_timer = WIN_HOLD_SEC
		_fx.callout(_hall_rect.get_center(), "ALL FINISHED!", Palette.MUSTARD, 1.1, true)


func _on_minigame_time_up() -> void:
	finish_with_current_scores()


func _bot_decide(p: Dictionary) -> Dictionary:
	var skill: float = float(BOT_SKILL.get(bot_level, 0.8))
	if _light_phase == LightPhase.GREEN:
		var hop: bool = float(p["hop_cd"]) <= 0.0 and _light_timer > 0.7 and rng.randf() < (0.025 + 0.03 * skill)
		return {"move": Vector2.RIGHT, "hop": hop}
	if _light_phase == LightPhase.WARN:
		# Harder bots brake immediately; easier bots occasionally push a beat too late.
		var risky: bool = _light_timer > lerpf(0.18, 0.45, skill)
		return {"move": Vector2.RIGHT if risky else Vector2.ZERO, "hop": false}
	return {"move": Vector2.ZERO, "hop": false}


func _on_seat_leaving(seat_index: int) -> void:
	_check_all_finished(seat_index)


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var hall := Rect2(_hall_rect.position + _fx.shake_offset, _hall_rect.size)
	draw_rect(hall.grow(WALL_PAD), Palette.NAVY)
	draw_rect(hall, Palette.PAPER)

	var sx: float = _start_x + _fx.shake_offset.x
	var fx_line: float = _finish_x + _fx.shake_offset.x

	# Alternating 5 setback floor zones.
	for z in range(ZONE_COUNT):
		var zrect := Rect2(sx + float(z) * _zone_width, hall.position.y, _zone_width, hall.size.y)
		var tint := Color(Palette.NAVY, 0.04 if z % 2 == 0 else 0.08)
		draw_rect(zrect, tint)
		draw_line(Vector2(zrect.position.x, hall.position.y), Vector2(zrect.position.x, hall.end.y), Color(Palette.NAVY, 0.22), 3.0)
		var font: Font = Palette.get_display_font()
		draw_string(font, Vector2(zrect.position.x + 14.0, hall.end.y - 18.0), "ZONE %d" % (z + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(Palette.NAVY, 0.35))

	# Start Line & Checkered Finish Line.
	draw_line(Vector2(sx, hall.position.y), Vector2(sx, hall.end.y), Palette.DARK_TEAL, 6.0)
	var sq: float = 24.0
	var rows: int = int(ceil(hall.size.y / sq))
	for r in range(rows):
		for c in range(2):
			var col := Palette.NAVY if (r + c) % 2 == 0 else Palette.PAPER
			var crect := Rect2(fx_line + float(c) * sq, hall.position.y + float(r) * sq, sq, sq).intersection(hall)
			draw_rect(crect, col)

	# Spotlight Sentinel mounted on right wall + searchlight cone.
	var sentinel_pos := Vector2(hall.end.x - 44.0, hall.get_center().y)
	if _light_phase == LightPhase.RED:
		var cone := PackedVector2Array([
			sentinel_pos,
			Vector2(hall.position.x, hall.position.y),
			Vector2(hall.position.x, hall.end.y),
		])
		draw_colored_polygon(cone, Color(Palette.RED, 0.20))
	elif _light_phase == LightPhase.WARN:
		var hz: float = flash_hz(WARN_FLICKER_HZ)
		var on: bool = sin(_elapsed * TAU * hz) >= 0.0
		var cone := PackedVector2Array([
			sentinel_pos,
			Vector2(hall.position.x + 280.0, hall.position.y + 80.0),
			Vector2(hall.position.x + 280.0, hall.end.y - 80.0),
		])
		draw_colored_polygon(cone, Color(Palette.MUSTARD, 0.24 if on else 0.10))

	var lamp_col: Color = Palette.DARK_TEAL
	if _light_phase == LightPhase.WARN:
		lamp_col = Palette.MUSTARD
	elif _light_phase == LightPhase.RED:
		lamp_col = Palette.RED
	draw_circle(sentinel_pos, 34.0, Palette.NAVY)
	draw_circle(sentinel_pos, 24.0, lamp_col)
	draw_arc(sentinel_pos, 34.0, 0.0, TAU, 28, Palette.PAPER, 3.0)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	var cx: float = _hall_rect.get_center().x + _fx.shake_offset.x
	var banner := Rect2(cx - 170.0, _hall_rect.position.y + _fx.shake_offset.y - 54.0, 340.0, 42.0)
	var bg: Color = Palette.DARK_TEAL
	var txt: String = "MOVE!"
	if _light_phase == LightPhase.WARN:
		bg = Palette.MUSTARD
		txt = "WATCH OUT!"
	elif _light_phase == LightPhase.RED:
		bg = Palette.RED
		txt = "FREEZE!"
	_fx.draw_rect(banner, bg)
	_fx.draw_rect(banner, Palette.NAVY, false, 3.5)
	_fx.draw_string(font, Vector2(banner.position.x, banner.position.y + 31.0), txt, HORIZONTAL_ALIGNMENT_CENTER, banner.size.x, 28, Palette.PAPER if _light_phase != LightPhase.WARN else Palette.NAVY)
