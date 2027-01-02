extends MinigameBase
class_name MinigamePullYourWeight
## #102 Pull Your Weight!
## Spec: docs/games/102_pull_your_weight.md
## Teams (2/4/6/8p) rhythm tug-of-war: press A in sync with the accelerating shared
## visual Beat Bar to pull the rope knot past your team's chalk line.

enum TugState {
	GRIPPING,
	SLIPPED,
}

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 45.0
const RESET_HOLD_SEC: float = 1.1

const PIT_INNER_WIDTH: float = 1520.0
const PIT_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const BEAT_BAR_WIDTH: float = 680.0
const BEAT_BAR_HEIGHT: float = 68.0
const WIN_PULL_DIST: float = 240.0
const TIEBREAK_MARGIN_PX: float = 36.0

const BASE_BEAT_HZ: float = 1.35
const MAX_BEAT_HZ: float = 2.25
const PERFECT_WINDOW_SEC: float = 0.11
const GOOD_WINDOW_SEC: float = 0.22
const PERFECT_PULL: float = 58.0
const GOOD_PULL: float = 34.0
const SYNC_SURGE_MULT: float = 1.35
const SLIP_PENALTY: float = 22.0
const SLIP_STAGGER_SEC: float = 0.55
const PULL_WIN_POINTS: int = 1

var _pit_rect: Rect2 = Rect2(200, 160, PIT_INNER_WIDTH, PIT_INNER_HEIGHT)
var _elapsed: float = 0.0
var _beat_phase: float = 0.0
var _last_beat_pulse: int = -1
var _beat_ring_flash: float = 0.0
var _reset_hold: float = 0.0

var _knot_x: float = 0.0
var _knot_target: float = 0.0
var _team_scores: Dictionary = {0: 0, 1: 0}
var _beat_team_hits: Dictionary = {} # beat_idx -> {0: int, 1: int}

var _seat_order: Array[int] = []
var _players: Dictionary = {}
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x1027060
	_elapsed = 0.0
	_beat_phase = 0.0
	_last_beat_pulse = -1
	_beat_ring_flash = 0.0
	_reset_hold = 0.0
	_knot_x = 0.0
	_knot_target = 0.0
	_team_scores = {0: 0, 1: 0}
	_beat_team_hits.clear()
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
		play.position.x + (play.size.x - PIT_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - PIT_INNER_HEIGHT) * 0.5
	)
	_pit_rect = Rect2(origin, Vector2(PIT_INNER_WIDTH, PIT_INNER_HEIGHT))

	var team_placed := {0: 0, 1: 0}
	for seat in active_seats:
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var tid: int = int(seat_teams.get(sidx, 0)) % 2
		seat_teams[sidx] = tid
		var slot_i: int = int(team_placed[tid])
		team_placed[tid] = slot_i + 1

		var spos: Vector2 = _seat_rope_pos(tid, slot_i, 0.0)
		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96
		rig.z_index = ArenaController.character_z(spos.y)

		_players[sidx] = {
			"seat_index": sidx,
			"team": tid,
			"slot_in_team": slot_i,
			"is_bot": bool(seat.get("is_bot", false)),
			"state": TugState.GRIPPING,
			"slip_timer": 0.0,
			"last_beat_hit": -99,
			"bot_next_beat": 1,
			"bot_offset": rng.randf_range(-0.08, 0.08),
			"rig": rig,
		}
		scores[sidx] = 0
		set_seat_score(sidx, 0)

	queue_redraw()


func _seat_rope_pos(tid: int, slot_i: int, knot_x: float) -> Vector2:
	var center: Vector2 = _pit_rect.get_center()
	var rope_y: float = center.y + 115.0
	var dist_from_knot: float = 165.0 + float(slot_i) * 96.0
	var sx: float = center.x + knot_x + (-dist_from_knot if tid == 0 else dist_from_knot)
	var sy: float = rope_y + (float(slot_i % 2) * 14.0 - 7.0)
	sx = clampf(sx, _pit_rect.position.x + 64.0, _pit_rect.end.x - 64.0)
	return Vector2(sx, sy)


func _current_beat_hz() -> float:
	var t: float = clampf(_elapsed / ROUND_DURATION, 0.0, 1.0)
	return lerpf(flash_hz(BASE_BEAT_HZ), flash_hz(MAX_BEAT_HZ), t)


func _on_minigame_start() -> void:
	_elapsed = 0.0
	_beat_phase = 0.0
	for sidx in _seat_order:
		if _players.has(sidx):
			(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))
	queue_redraw()


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_fx.step(delta)
	_beat_ring_flash = maxf(0.0, _beat_ring_flash - delta * 4.0)

	var cur_hz: float = _current_beat_hz()
	_beat_phase += cur_hz * delta
	var cur_floor: int = int(floor(_beat_phase))
	if cur_floor > _last_beat_pulse:
		_last_beat_pulse = cur_floor
		_beat_ring_flash = 1.0

	# Smooth spring motion for the rope knot.
	_knot_x = lerpf(_knot_x, _knot_target, clampf(10.0 * delta, 0.0, 1.0))

	if _reset_hold > 0.0:
		_reset_hold = maxf(0.0, _reset_hold - delta)
		if _reset_hold <= 0.0:
			_knot_x = 0.0
			_knot_target = 0.0
			for sidx in _seat_order:
				if _players.has(sidx):
					var pr: Dictionary = _players[sidx]
					pr["state"] = TugState.GRIPPING
					pr["slip_timer"] = 0.0
					(pr["rig"] as CharacterRig).set_pose("idle")
		_sync_rigs()
		queue_redraw()
		return

	var team_counts := {0: 0, 1: 0}
	for sidx in _seat_order:
		if _players.has(sidx):
			var tid: int = int(_players[sidx]["team"])
			team_counts[tid] = int(team_counts[tid]) + 1

	var nearest_beat: int = int(round(_beat_phase))
	var time_err: float = absf(_beat_phase - float(nearest_beat)) / maxf(cur_hz, 0.5)

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		var rig: CharacterRig = p["rig"]
		if int(p["state"]) == TugState.SLIPPED:
			p["slip_timer"] = maxf(0.0, float(p["slip_timer"]) - delta)
			rig.modulate = Color(1.0, 0.72, 0.72, 1.0)
			if float(p["slip_timer"]) <= 0.0:
				p["state"] = TugState.GRIPPING
				rig.modulate = Color.WHITE
			continue

		var pressed := false
		if bool(p["is_bot"]):
			var want: bool = false
			var nb: int = int(p["bot_next_beat"])
			if _beat_phase >= float(nb) + float(p["bot_offset"]):
				want = true
				var skill: float = float(BOT_SKILL.get(bot_level, 0.8))
				p["bot_next_beat"] = nb + 1
				var spread: float = lerpf(0.18, 0.04, skill)
				p["bot_offset"] = rng.randf_range(-spread, spread)
			var filtered: Dictionary = bot_play(sidx, {"pull": want})
			pressed = bool(filtered.get("pull", false))
		else:
			pressed = is_seat_just_pressed(sidx, "confirm")

		if not pressed:
			continue

		stats[sidx]["presses"] += 1
		var tid: int = int(p["team"])
		var tsize: float = float(maxi(1, int(team_counts[tid])))
		var pull_dir: float = -1.0 if tid == 0 else 1.0
		var rig_pos: Vector2 = rig.position

		var already_hit: bool = (int(p["last_beat_hit"]) == nearest_beat)
		if (not already_hit) and time_err <= GOOD_WINDOW_SEC:
			p["last_beat_hit"] = nearest_beat
			var is_perfect: bool = time_err <= PERFECT_WINDOW_SEC
			var base_imp: float = PERFECT_PULL if is_perfect else GOOD_PULL

			if not _beat_team_hits.has(nearest_beat):
				_beat_team_hits[nearest_beat] = {0: 0, 1: 0}
			var hits: Dictionary = _beat_team_hits[nearest_beat]
			hits[tid] = int(hits[tid]) + 1
			var surge: float = SYNC_SURGE_MULT if int(hits[tid]) >= 2 else 1.0

			_knot_target += pull_dir * (base_imp / tsize) * surge
			rig.trigger_squash(Vector2(1.22, 0.8))
			var col: Color = Palette.MUSTARD if is_perfect else Palette.DARK_TEAL
			_fx.ring(rig_pos, 42.0, col, 0.25)
			if surge > 1.0:
				_fx.callout(rig_pos + Vector2(0, -44), "TEAM SURGE!", Palette.MUSTARD, 0.65, true)
			elif is_perfect:
				_fx.callout(rig_pos + Vector2(0, -38), "PERFECT!", Palette.MUSTARD, 0.55, false)
		else:
			# Off-beat mash or double press on same beat -> slip!
			p["state"] = TugState.SLIPPED
			p["slip_timer"] = SLIP_STAGGER_SEC
			_knot_target -= pull_dir * (SLIP_PENALTY / tsize)
			rig.trigger_squash(Vector2(0.76, 1.24))
			_fx.callout(rig_pos + Vector2(0, -38), "SLIP!", Palette.RED, 0.6, true)

	_knot_target = clampf(_knot_target, -WIN_PULL_DIST, WIN_PULL_DIST)
	if _knot_target <= -WIN_PULL_DIST:
		_award_pull(0)
	elif _knot_target >= WIN_PULL_DIST:
		_award_pull(1)

	_sync_rigs()
	queue_redraw()


func _award_pull(winning_team: int) -> void:
	_team_scores[winning_team] = int(_team_scores.get(winning_team, 0)) + PULL_WIN_POINTS
	for sidx in _seat_order:
		if int(seat_teams.get(sidx, 0)) == winning_team:
			scores[sidx] = int(_team_scores[winning_team])
			set_seat_score(sidx, int(_team_scores[winning_team]))
			if _players.has(sidx):
				(_players[sidx]["rig"] as CharacterRig).set_pose("win")
	_reset_hold = RESET_HOLD_SEC
	var col: Color = Palette.RED if winning_team == 0 else Palette.DARK_TEAL
	var lbl: String = "RED PULL!" if winning_team == 0 else "TEAL PULL!"
	_fx.ring(_pit_rect.get_center() + Vector2(_knot_x, 115.0), 96.0, col, 0.5)
	_fx.callout(_pit_rect.get_center() + Vector2(0, 10.0), lbl, col, 1.0, true)
	_fx.shake(0.26, 10.0)


func _sync_rigs() -> void:
	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		var pos: Vector2 = _seat_rope_pos(int(p["team"]), int(p["slot_in_team"]), _knot_x)
		var rig: CharacterRig = p["rig"]
		rig.position = pos + _fx.shake_offset
		rig.z_index = ArenaController.character_z(pos.y)


func _on_minigame_time_up() -> void:
	if int(_team_scores[0]) == int(_team_scores[1]) and absf(_knot_x) >= TIEBREAK_MARGIN_PX:
		var lead_team: int = 0 if _knot_x < 0.0 else 1
		_team_scores[lead_team] = int(_team_scores[lead_team]) + 1
		for sidx in _seat_order:
			if int(seat_teams.get(sidx, 0)) == lead_team:
				scores[sidx] = int(_team_scores[lead_team])
				set_seat_score(sidx, int(_team_scores[lead_team]))
	finish_with_team_totals(_team_scores)


func _on_seat_leaving(_seat_index: int) -> void:
	pass


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var pit := Rect2(_pit_rect.position + _fx.shake_offset, _pit_rect.size)
	draw_rect(pit.grow(WALL_PAD), Palette.NAVY)
	draw_rect(pit, Palette.PAPER)

	var center: Vector2 = pit.get_center()
	var rope_y: float = center.y + 115.0

	# Central chalk pit + Red (left) / Teal (right) victory chalk lines.
	var chasm := Rect2(center.x - WIN_PULL_DIST, rope_y - 120.0, WIN_PULL_DIST * 2.0, 220.0)
	draw_rect(chasm, Color(Palette.NAVY, 0.07))
	for hx in range(int(chasm.position.x + 24.0), int(chasm.end.x - 16.0), 38):
		draw_line(Vector2(float(hx), chasm.position.y + 12.0), Vector2(float(hx) - 18.0, chasm.end.y - 12.0), Color(Palette.NAVY, 0.10), 2.5)

	draw_line(Vector2(center.x - WIN_PULL_DIST, rope_y - 135.0), Vector2(center.x - WIN_PULL_DIST, rope_y + 115.0), Palette.RED, 8.0)
	draw_line(Vector2(center.x + WIN_PULL_DIST, rope_y - 135.0), Vector2(center.x + WIN_PULL_DIST, rope_y + 115.0), Palette.DARK_TEAL, 8.0)
	draw_line(Vector2(center.x, rope_y - 135.0), Vector2(center.x, rope_y + 115.0), Color(Palette.NAVY, 0.35), 3.0)

	# Braided rope & center ribbon knot.
	var rope_l: float = pit.position.x + 56.0
	var rope_r: float = pit.end.x - 56.0
	draw_line(Vector2(rope_l, rope_y), Vector2(rope_r, rope_y), Palette.NAVY, 18.0)
	draw_line(Vector2(rope_l, rope_y), Vector2(rope_r, rope_y), Palette.MUSTARD, 11.0)
	var knot := Vector2(center.x + _knot_x, rope_y)
	var ribbon := Rect2(knot.x - 14.0, knot.y - 26.0, 28.0, 52.0)
	draw_rect(ribbon, Palette.RED)
	draw_rect(ribbon, Palette.NAVY, false, 3.5)
	draw_circle(knot, 12.0, Palette.PAPER)
	draw_arc(knot, 12.0, 0.0, TAU, 20, Palette.NAVY, 3.0)

	# Optional pattern markers under players.
	if SessionManager.pattern_markers:
		for sidx in _seat_order:
			if not _players.has(sidx):
				continue
			var p: Dictionary = _players[sidx]
			var pos: Vector2 = _seat_rope_pos(int(p["team"]), int(p["slot_in_team"]), _knot_x) + _fx.shake_offset
			var tcol: Color = Palette.RED if int(p["team"]) == 0 else Palette.DARK_TEAL
			if int(p["team"]) == 0:
				var dia := PackedVector2Array([pos + Vector2(0, 48), pos + Vector2(10, 58), pos + Vector2(0, 68), pos + Vector2(-10, 58)])
				draw_colored_polygon(dia, tcol)
			else:
				draw_circle(pos + Vector2(0, 58), 9.0, tcol)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	var center: Vector2 = _pit_rect.get_center() + _fx.shake_offset

	# Shared Beat Bar centered above the rope knot.
	var bar := Rect2(center.x - BEAT_BAR_WIDTH * 0.5, _pit_rect.position.y + _fx.shake_offset.y + 44.0, BEAT_BAR_WIDTH, BEAT_BAR_HEIGHT)
	_fx.draw_rect(bar, Palette.NAVY)
	_fx.draw_rect(bar, Palette.MUSTARD, false, 4.0)

	var bar_mid := bar.get_center()
	var half_w: float = BEAT_BAR_WIDTH * 0.5 - 24.0
	# Strike ring in center of beat bar.
	var ring_r: float = lerpf(24.0, 32.0, _beat_ring_flash)
	_fx.draw_circle(bar_mid, ring_r, Color(Palette.DARK_TEAL, 0.45 + _beat_ring_flash * 0.35))
	_fx.draw_arc(bar_mid, ring_r, 0.0, TAU, 32, Palette.PAPER, 4.5)

	# Gliding paired Mustard beat pips from both ends into the strike ring.
	var first_b: int = int(floor(_beat_phase))
	for b in range(first_b, first_b + 4):
		var beats_away: float = float(b) - _beat_phase
		if beats_away < -0.15 or beats_away > 2.2:
			continue
		var frac: float = clampf(beats_away / 2.2, 0.0, 1.0)
		var dx: float = frac * half_w
		var pip_r: float = lerpf(15.0, 9.0, frac)
		_fx.draw_circle(Vector2(bar_mid.x - dx, bar_mid.y), pip_r, Palette.MUSTARD)
		_fx.draw_arc(Vector2(bar_mid.x - dx, bar_mid.y), pip_r, 0.0, TAU, 20, Palette.PAPER, 2.0)
		_fx.draw_circle(Vector2(bar_mid.x + dx, bar_mid.y), pip_r, Palette.MUSTARD)
		_fx.draw_arc(Vector2(bar_mid.x + dx, bar_mid.y), pip_r, 0.0, TAU, 20, Palette.PAPER, 2.0)

	_fx.draw_string(font, Vector2(bar.position.x, bar.end.y + 30.0), "PRESS A ON THE BEAT!", HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 24, Palette.NAVY)

	# Score badge above arena.
	var sb := Rect2(center.x - 190.0, _pit_rect.position.y + _fx.shake_offset.y - 54.0, 380.0, 40.0)
	_fx.draw_rect(sb, Palette.PAPER)
	_fx.draw_rect(sb, Palette.NAVY, false, 3.0)
	_fx.draw_string(font, Vector2(sb.position.x + 22.0, sb.position.y + 29.0), "RED %d" % int(_team_scores[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Palette.RED)
	_fx.draw_string(font, Vector2(center.x - 14.0, sb.position.y + 29.0), "vs", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Palette.NAVY)
	_fx.draw_string(font, Vector2(sb.end.x - 122.0, sb.position.y + 29.0), "TEAL %d" % int(_team_scores[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Palette.DARK_TEAL)
