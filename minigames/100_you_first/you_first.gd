extends MinigameBase
class_name MinigameYouFirst
## #100 You First!
## Spec: docs/games/100_you_first.md
## Free-for-all (2-8p) cliff-edge chicken across three escalating heats: every cart
## accelerates automatically toward the drop; press A once to slam brakes and skid
## closest to the cliff edge without tumbling over.

enum CartState {
	ACCELERATING,
	BRAKING,
	STOPPED,
	FELL_OFF,
}

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const HEATS_PER_ROUND: int = 3
const HEAT_RUN_SEC: float = 7.5
const HEAT_SETTLE_SEC: float = 2.5
const HEAT_DURATION: float = HEAT_RUN_SEC + HEAT_SETTLE_SEC
const ROUND_DURATION: float = float(HEATS_PER_ROUND) * HEAT_DURATION

const RUNWAY_INNER_WIDTH: float = 1520.0
const RUNWAY_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const CLIFF_DROP_WIDTH: float = 240.0

const PLAYER_RADIUS: float = 34.0
const BASE_ACCEL: float = 260.0
const HEAT_SPEED_STEP: float = 1.18
const MAX_RUN_SPEED: float = 660.0
const BRAKE_DECEL: float = 520.0
const HEAT_BEST_POINTS: int = 5
const HEAT_MIN_POINTS: int = 1
const FINAL_HEAT_MULT: int = 2

const PHASE_RUN: String = "HEAT_RUN"
const PHASE_SETTLE: String = "HEAT_SETTLE"

var _runway_rect: Rect2 = Rect2(200, 160, RUNWAY_INNER_WIDTH, RUNWAY_INNER_HEIGHT)
var _start_x: float = 288.0
var _cliff_x: float = 1480.0

var _phase_timer := PhaseTimer.new()
var _heat_index: int = 0
var _heat_scored: bool = false

var _seat_order: Array[int] = []
var _players: Dictionary = {}
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x100C11F
	_heat_index = 0
	_heat_scored = false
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
		play.position.x + (play.size.x - RUNWAY_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - RUNWAY_INNER_HEIGHT) * 0.5
	)
	_runway_rect = Rect2(origin, Vector2(RUNWAY_INNER_WIDTH, RUNWAY_INNER_HEIGHT))
	_start_x = _runway_rect.position.x + 88.0
	_cliff_x = _runway_rect.end.x - CLIFF_DROP_WIDTH

	var count: int = maxi(1, active_seats.size())
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var lane_y: float = _runway_rect.position.y + (_runway_rect.size.y * (float(i) + 0.5) / float(count))
		var spos := Vector2(_start_x, lane_y)

		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96
		rig.z_index = ArenaController.character_z(spos.y)

		_players[sidx] = {
			"seat_index": sidx,
			"is_bot": bool(seat.get("is_bot", false)),
			"lane_y": lane_y,
			"pos": spos,
			"speed": 0.0,
			"fall_vy": 0.0,
			"state": CartState.ACCELERATING,
			"brake_x": -1.0,
			"heat_pts": 0,
			"bot_margin": 40.0,
			"rig": rig,
		}
		scores[sidx] = 0
		set_seat_score(sidx, 0)

	_phase_timer.configure([
		{"name": PHASE_RUN, "duration": HEAT_RUN_SEC},
		{"name": PHASE_SETTLE, "duration": HEAT_SETTLE_SEC},
	], HEATS_PER_ROUND)
	_begin_heat(0)
	queue_redraw()


func _begin_heat(h_idx: int) -> void:
	_heat_index = h_idx
	_heat_scored = false
	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		var spos := Vector2(_start_x, float(p["lane_y"]))
		p["pos"] = spos
		p["speed"] = 0.0
		p["fall_vy"] = 0.0
		p["fall_t"] = 0.0
		p["state"] = CartState.ACCELERATING
		p["brake_x"] = -1.0
		p["heat_pts"] = 0
		var skill: float = float(BOT_SKILL.get(bot_level, 0.8))
		# Seeded nerve margin: higher skill aims tighter to the cliff edge with fewer overshoots.
		var base_margin: float = lerpf(85.0, 24.0, skill)
		var jitter: float = lerpf(120.0, 32.0, skill)
		p["bot_margin"] = base_margin + rng.randf_range(-jitter, jitter)
		var rig: CharacterRig = p["rig"]
		rig.visible = true
		rig.scale = Vector2.ONE
		rig.position = spos
		rig.rotation = 0.0
		rig.modulate = Color.WHITE
		rig.set_pose("idle")
		rig.trigger_squash(Vector2(1.16, 0.86))

	if h_idx == HEATS_PER_ROUND - 1:
		_fx.callout(_runway_rect.get_center(), "FINAL HEAT! x%d" % FINAL_HEAT_MULT, Palette.RED, 1.3, true)


func _on_minigame_start() -> void:
	queue_redraw()


func _on_minigame_tick(delta: float) -> void:
	_fx.step(delta)

	var heat_accel: float = BASE_ACCEL * pow(HEAT_SPEED_STEP, float(_heat_index))

	if _phase_timer.phase_name == PHASE_RUN:
		var all_resolved: bool = not _seat_order.is_empty()
		for sidx in _seat_order:
			if not _players.has(sidx):
				continue
			var p: Dictionary = _players[sidx]
			var st: int = int(p["state"])
			var pos: Vector2 = p["pos"]
			var rig: CharacterRig = p["rig"]

			if st == CartState.ACCELERATING:
				all_resolved = false
				var want_brake := false
				if bool(p["is_bot"]):
					var spd_now: float = float(p["speed"])
					var stop_dist: float = (spd_now * spd_now) / (2.0 * BRAKE_DECEL)
					var bumper_x: float = pos.x + PLAYER_RADIUS
					var trigger: bool = (bumper_x + stop_dist) >= (_cliff_x - float(p["bot_margin"]))
					var filtered: Dictionary = bot_play(sidx, {"brake": trigger})
					want_brake = bool(filtered.get("brake", false))
				else:
					want_brake = is_seat_just_pressed(sidx, "confirm")

				if want_brake:
					p["state"] = CartState.BRAKING
					p["brake_x"] = pos.x
					stats[sidx]["presses"] += 1
					rig.trigger_squash(Vector2(0.82, 1.2))
					_fx.ring(pos, 42.0, Palette.MUSTARD, 0.28)
					_fx.callout(pos + Vector2(0, -34), "SKID!", Palette.NAVY, 0.55, false)
				else:
					var ns: float = minf(MAX_RUN_SPEED, float(p["speed"]) + heat_accel * delta)
					p["speed"] = ns
					pos.x += ns * delta

			elif st == CartState.BRAKING:
				all_resolved = false
				var ns: float = maxf(0.0, float(p["speed"]) - BRAKE_DECEL * delta)
				p["speed"] = ns
				pos.x += ns * delta
				if ns <= 0.5:
					p["speed"] = 0.0
					p["state"] = CartState.STOPPED

			elif st == CartState.FELL_OFF:
				_step_fall_tumble(p, delta)
				pos = p["pos"]

			# Check cliff drop for moving carts.
			if (st == CartState.ACCELERATING or st == CartState.BRAKING) and (pos.x + PLAYER_RADIUS > _cliff_x):
				p["state"] = CartState.FELL_OFF
				p["fall_vy"] = 60.0
				p["fall_t"] = 0.0
				rig.set_pose("loss")
				rig.trigger_squash(Vector2(1.26, 0.74))
				_fx.ring(Vector2(_cliff_x, float(p["lane_y"])), 58.0, Palette.RED, 0.4)
				_fx.callout(Vector2(_cliff_x - 36.0, float(p["lane_y"]) - 28.0), "OVER THE EDGE!", Palette.RED, 0.9, true)
				_fx.shake(0.2, 8.0)

			p["pos"] = pos
			rig.position = pos + _fx.shake_offset
			rig.z_index = ArenaController.character_z(float(p["lane_y"]))

		if all_resolved:
			var skip_events: Array[Dictionary] = _phase_timer.step(_phase_timer.phase_remaining() + 0.01)
			_handle_phase_events(skip_events)
			queue_redraw()
			return
	else:
		# Keep tumbled carts animating during settle.
		for sidx in _seat_order:
			if not _players.has(sidx):
				continue
			var p: Dictionary = _players[sidx]
			if int(p["state"]) == CartState.FELL_OFF:
				_step_fall_tumble(p, delta)
				var rig: CharacterRig = p["rig"]
				rig.position = (p["pos"] as Vector2) + _fx.shake_offset

	var events: Array[Dictionary] = _phase_timer.step(delta)
	_handle_phase_events(events)
	queue_redraw()


func _step_fall_tumble(p: Dictionary, delta: float) -> void:
	var rig: CharacterRig = p["rig"]
	var ft: float = float(p.get("fall_t", 0.0)) + delta
	p["fall_t"] = ft
	if ft >= 0.55:
		rig.visible = false
		return
	var pos: Vector2 = p["pos"]
	p["fall_vy"] = float(p["fall_vy"]) + 380.0 * delta
	pos.x = clampf(pos.x + 120.0 * delta, _cliff_x + 20.0, _runway_rect.end.x - 40.0)
	pos.y = clampf(pos.y + float(p["fall_vy"]) * delta, _runway_rect.position.y + 32.0, _runway_rect.end.y - 32.0)
	p["pos"] = pos
	var fade: float = lerpf(1.0, 0.0, clampf(ft / 0.55, 0.0, 1.0))
	rig.modulate = Color(1.0, 1.0, 1.0, fade)
	rig.rotation += 5.5 * delta


func _handle_phase_events(events: Array[Dictionary]) -> void:
	for ev in events:
		var et: String = str(ev["type"])
		var ph: String = str(ev["phase"])
		if et == "phase_changed" and ph == PHASE_SETTLE:
			_score_current_heat()
		elif et == "cycle_changed":
			_begin_heat(int(ev["cycle"]))
		elif et == "finished":
			if not _heat_scored:
				_score_current_heat()
			finish_with_current_scores()
			return


func _score_current_heat() -> void:
	if _heat_scored:
		return
	_heat_scored = true

	var mult: int = FINAL_HEAT_MULT if _heat_index == HEATS_PER_ROUND - 1 else 1
	var span: float = maxf(1.0, _cliff_x - (_start_x + PLAYER_RADIUS))
	var best_x: float = -INF
	var survivors: Array[int] = []

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		if int(p["state"]) == CartState.FELL_OFF:
			p["heat_pts"] = 0
			continue
		# Any cart still moving at HEAT_RUN_SEC expiration halts where it stands if still before cliff.
		var pos: Vector2 = p["pos"]
		if pos.x + PLAYER_RADIUS > _cliff_x:
			p["state"] = CartState.FELL_OFF
			p["heat_pts"] = 0
			continue
		p["state"] = CartState.STOPPED
		p["speed"] = 0.0
		survivors.append(sidx)
		best_x = maxf(best_x, pos.x)

	for sidx in survivors:
		var p: Dictionary = _players[sidx]
		var pos: Vector2 = p["pos"]
		var prox: float = clampf((pos.x + PLAYER_RADIUS - _start_x) / span, 0.0, 1.0)
		var base_pts: int = clampi(int(round(lerpf(float(HEAT_MIN_POINTS), float(HEAT_BEST_POINTS), prox))), HEAT_MIN_POINTS, HEAT_BEST_POINTS)
		if absf(pos.x - best_x) <= 2.0:
			base_pts = HEAT_BEST_POINTS
			var rig: CharacterRig = p["rig"]
			rig.set_pose("win")
			_fx.callout(pos + Vector2(0, -44), "CLOSEST!", Palette.MUSTARD, 1.2, true)
		var awarded: int = base_pts * mult
		p["heat_pts"] = awarded
		scores[sidx] = int(scores.get(sidx, 0)) + awarded
		set_seat_score(sidx, int(scores[sidx]))
		_fx.score_card(pos + Vector2(0, -24), awarded, Palette.DARK_TEAL, 1.2)


func _on_minigame_time_up() -> void:
	if not _heat_scored:
		_score_current_heat()
	finish_with_current_scores()


func _on_seat_leaving(_seat_index: int) -> void:
	pass


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var run := Rect2(_runway_rect.position + _fx.shake_offset, _runway_rect.size)
	draw_rect(run.grow(WALL_PAD), Palette.NAVY)
	draw_rect(run, Palette.PAPER)

	var sx: float = _start_x + _fx.shake_offset.x
	var cx: float = _cliff_x + _fx.shake_offset.x

	# Parallel horizontal lanes.
	var count: int = maxi(1, _seat_order.size())
	var lane_h: float = run.size.y / float(count)
	for i in range(count):
		var ly: float = run.position.y + float(i) * lane_h
		if i % 2 == 1:
			draw_rect(Rect2(run.position.x, ly, cx - run.position.x, lane_h), Color(Palette.NAVY, 0.04))
		if i > 0:
			draw_line(Vector2(run.position.x, ly), Vector2(cx, ly), Color(Palette.NAVY, 0.25), 2.5)

	# Danger approach chevrons before cliff edge.
	draw_rect(Rect2(cx - 220.0, run.position.y, 140.0, run.size.y), Color(Palette.MUSTARD, 0.16))
	draw_rect(Rect2(cx - 80.0, run.position.y, 80.0, run.size.y), Color(Palette.RED, 0.20))
	draw_line(Vector2(sx, run.position.y), Vector2(sx, run.end.y), Palette.DARK_TEAL, 4.0)

	# Cliff Drop abyss on the right.
	var chasm := Rect2(cx, run.position.y, run.end.x - cx, run.size.y)
	draw_rect(chasm, Palette.NAVY)
	# Hazard stripes along the cliff precipice.
	var stripe_h: float = 28.0
	var n_stripes: int = int(ceil(run.size.y / stripe_h))
	for s in range(n_stripes):
		var col := Palette.MUSTARD if s % 2 == 0 else Palette.RED
		var sr := Rect2(cx - 8.0, run.position.y + float(s) * stripe_h, 16.0, stripe_h).intersection(run)
		draw_rect(sr, col)

	# Tire skid marks behind braking / stopped players.
	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		var bx: float = float(p["brake_x"])
		if bx > 0.0:
			var px: float = minf((p["pos"] as Vector2).x, _cliff_x) + _fx.shake_offset.x
			var ly: float = float(p["lane_y"]) + _fx.shake_offset.y
			draw_line(Vector2(bx + _fx.shake_offset.x, ly + 18.0), Vector2(px, ly + 18.0), Palette.NAVY, 6.0)
			draw_line(Vector2(bx + _fx.shake_offset.x, ly + 28.0), Vector2(px, ly + 28.0), Palette.NAVY, 6.0)

	var font: Font = Palette.get_display_font()
	draw_string(font, Vector2(chasm.position.x + 22.0, chasm.get_center().y), "CLIFF DROP", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Palette.MUSTARD)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	var cx: float = _runway_rect.get_center().x + _fx.shake_offset.x
	var badge := Rect2(cx - 190.0, _runway_rect.position.y + _fx.shake_offset.y - 54.0, 380.0, 40.0)
	_fx.draw_rect(badge, Palette.RED if _heat_index == HEATS_PER_ROUND - 1 else Palette.PAPER)
	_fx.draw_rect(badge, Palette.NAVY, false, 3.0)
	var txt: String = "HEAT %d / %d" % [_heat_index + 1, HEATS_PER_ROUND]
	if _heat_index == HEATS_PER_ROUND - 1:
		txt += "  (x%d)" % FINAL_HEAT_MULT
	_fx.draw_string(font, Vector2(badge.position.x, badge.position.y + 29.0), txt, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 26, Palette.PAPER if _heat_index == HEATS_PER_ROUND - 1 else Palette.NAVY)
