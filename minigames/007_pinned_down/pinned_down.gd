extends MinigameBase
class_name MinigamePinnedDown
## #7 Pinned Down!
## Spec: docs/games/007_pinned_down.md
## Fixed Teams (4/6/8p) single-arrow archery. Pin rivals for 3s to score;
## teammates tug them free and claim the arrow as an instant reload.

enum ArcherState {
	ACTIVE,
	PINNED,
}

const MIN_PLAYERS: int = 4
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 60.0
const FINAL_VOLLEY_SEC: float = 15.0
const SKIRMISH_PHASE_DURATION: float = ROUND_DURATION - FINAL_VOLLEY_SEC

const ARENA_INNER_WIDTH: float = 1520.0
const ARENA_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const PILLAR_SIZE: float = 104.0

const PLAYER_RADIUS: float = 38.0
const PLAYER_SPEED: float = 355.0
const STARTING_ARROWS: int = 1
const MAX_ARROWS: int = 1
const ARROW_SPEED: float = 860.0
const ARROW_RADIUS: float = 14.0
const PIN_DURATION: float = 3.0
const RESCUE_RADIUS: float = 76.0
const INVULN_DURATION: float = 1.1
const PIN_POINTS: int = 1
const FINAL_PIN_POINTS: int = 2
const BOT_SHOOT_RANGE: float = 540.0

var _arena_rect: Rect2 = Rect2(200, 160, ARENA_INNER_WIDTH, ARENA_INNER_HEIGHT)
var _pillars: Array[Rect2] = []
var _elapsed: float = 0.0
var _final_arrows_dropped: bool = false
var _team_scores: Dictionary = {0: 0, 1: 0}

var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _arrows: Array[Dictionary] = [] # [{state: "FLYING"|"LODGED", owner, team, pos, dir, angle}]

var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x007A880
	_elapsed = 0.0
	_final_arrows_dropped = false
	_team_scores = {0: 0, 1: 0}
	_seat_order.clear()
	_players.clear()
	_arrows.clear()
	_pillars.clear()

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
		play.position.x + (play.size.x - ARENA_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - ARENA_INNER_HEIGHT) * 0.5
	)
	_arena_rect = Rect2(origin, Vector2(ARENA_INNER_WIDTH, ARENA_INNER_HEIGHT))

	# Four symmetrical cover pillars
	var cx: float = _arena_rect.get_center().x
	var cy: float = _arena_rect.get_center().y
	for ox in [-340.0, 340.0]:
		for oy in [-155.0, 155.0]:
			_pillars.append(Rect2(Vector2(cx + ox - PILLAR_SIZE * 0.5, cy + oy - PILLAR_SIZE * 0.5), Vector2(PILLAR_SIZE, PILLAR_SIZE)))

	var team_counts := {0: 0, 1: 0}
	for seat in active_seats:
		var sidx: int = int(seat["seat_index"])
		var tid: int = int(seat_teams.get(sidx, 0)) % 2
		seat_teams[sidx] = tid
		team_counts[tid] = int(team_counts[tid]) + 1

	var team_placed := {0: 0, 1: 0}
	for seat in active_seats:
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var tid: int = int(seat_teams[sidx])
		var idx_in_team: int = int(team_placed[tid])
		team_placed[tid] = idx_in_team + 1
		var total_in_team: int = maxi(1, int(team_counts[tid]))

		var sx: float = _arena_rect.position.x + 115.0 if tid == 0 else _arena_rect.end.x - 115.0
		var sy: float = _arena_rect.position.y + _arena_rect.size.y * (float(idx_in_team) + 0.5) / float(total_in_team)
		var spos := Vector2(sx, sy)
		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96

		_players[sidx] = {
			"seat_index": sidx,
			"team": tid,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"state": ArcherState.ACTIVE,
			"pos": spos,
			"facing": Vector2.RIGHT if tid == 0 else Vector2.LEFT,
			"ammo": STARTING_ARROWS,
			"pin_timer": 0.0,
			"pin_angle": 0.0,
			"invuln": 0.6,
			"shoot_cd": 0.0,
			"bot_strafe": 1.0 if (sidx % 2 == 0) else -1.0,
		}

	_sync_rigs()
	queue_redraw()


func _on_minigame_start() -> void:
	for sidx in _seat_order:
		(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_fx.step(delta)

	var in_final: bool = _elapsed >= SKIRMISH_PHASE_DURATION
	if in_final and not _final_arrows_dropped:
		_final_arrows_dropped = true
		var c: Vector2 = _arena_rect.get_center()
		_arrows.append({"state": "LODGED", "owner": -1, "team": -1, "pos": c + Vector2(0.0, -70.0), "dir": Vector2.RIGHT, "angle": 0.0})
		_arrows.append({"state": "LODGED", "owner": -1, "team": -1, "pos": c + Vector2(0.0, 70.0), "dir": Vector2.LEFT, "angle": PI})
		_fx.callout(c, "FINAL VOLLEY! 2X PINS", Palette.RED, 1.3)

	_step_players(delta)
	_step_arrows(delta, in_final)
	_check_rescues_and_pickups()
	_sync_rigs()

	queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	if _players.has(seat_index) and int(_players[seat_index]["state"]) == ArcherState.PINNED:
		var p: Dictionary = _players[seat_index]
		_arrows.append({
			"state": "LODGED",
			"owner": -1,
			"team": -1,
			"pos": p["pos"],
			"dir": Vector2.RIGHT,
			"angle": float(p["pin_angle"]),
		})


func _on_minigame_time_up() -> void:
	finish_with_team_totals(_team_scores)


func _step_players(delta: float) -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		p["invuln"] = maxf(0.0, float(p["invuln"]) - delta)
		p["shoot_cd"] = maxf(0.0, float(p["shoot_cd"]) - delta)

		if int(p["state"]) == ArcherState.PINNED:
			p["pin_timer"] = float(p["pin_timer"]) - delta
			if float(p["pin_timer"]) <= 0.0:
				p["state"] = ArcherState.ACTIVE
				p["invuln"] = INVULN_DURATION
				(p["rig"] as CharacterRig).set_pose("idle")
				# Drop arrow lodged cleanly so total arrow count never shrinks
				_arrows.append({
					"state": "LODGED",
					"owner": -1,
					"team": -1,
					"pos": p["pos"],
					"dir": Vector2.RIGHT,
					"angle": float(p["pin_angle"]),
				})
			continue

		var inp: Dictionary = _read_player_input(p)
		var mv: Vector2 = inp["move"]
		if mv.length() > 0.12:
			p["facing"] = mv.normalized()

		var next_pos: Vector2 = (p["pos"] as Vector2) + mv.limit_length(1.0) * PLAYER_SPEED * delta
		p["pos"] = _resolve_world_bounds(next_pos, PLAYER_RADIUS)

		if bool(inp["shoot"]) and int(p["ammo"]) > 0 and float(p["shoot_cd"]) <= 0.0:
			p["ammo"] = int(p["ammo"]) - 1
			p["shoot_cd"] = 0.25
			var fdir: Vector2 = (p["facing"] as Vector2).normalized()
			_arrows.append({
				"state": "FLYING",
				"owner": sidx,
				"team": int(p["team"]),
				"pos": (p["pos"] as Vector2) + fdir * (PLAYER_RADIUS + 8.0),
				"dir": fdir,
				"angle": fdir.angle(),
			})
			(p["rig"] as CharacterRig).trigger_squash(Vector2(1.24, 0.78))


func _read_player_input(p: Dictionary) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return {
			"move": get_seat_move_vector(sidx),
			"shoot": is_seat_just_pressed(sidx, "confirm"),
		}
	return bot_play(sidx, _compute_bot_input(p))


func _steer_around_pillars(pos: Vector2, target: Vector2, strafe_sign: float) -> Vector2:
	var to_t: Vector2 = target - pos
	if to_t.length() < 4.0:
		return Vector2.ZERO
	var dir: Vector2 = to_t.normalized()
	if _line_clear_of_pillars(pos, target):
		return dir
	var side := Vector2(-dir.y, dir.x) * strafe_sign
	return (dir * 0.45 + side).normalized()


func _compute_bot_input(p: Dictionary) -> Dictionary:
	var pos: Vector2 = p["pos"]
	var my_team: int = int(p["team"])
	var my_seat: int = int(p["seat_index"])
	var strafe: float = float(p["bot_strafe"])

	# Rescue pinned teammate first (especially if unarmed!)
	var best_ally_pos := Vector2.ZERO
	var best_ally_d: float = 99999.0
	for sidx in _seat_order:
		if sidx == my_seat:
			continue
		var o: Dictionary = _players[sidx]
		if int(o["team"]) == my_team and int(o["state"]) == ArcherState.PINNED:
			var d: float = pos.distance_to(o["pos"])
			if d < best_ally_d:
				best_ally_d = d
				best_ally_pos = o["pos"]
	if best_ally_d < 90000.0 and (int(p["ammo"]) == 0 or best_ally_d < 360.0):
		return {"move": _steer_around_pillars(pos, best_ally_pos, strafe), "shoot": false}

	# Reload from nearest lodged arrow if unarmed
	if int(p["ammo"]) <= 0:
		var best_arr := Vector2.ZERO
		var best_ad: float = 99999.0
		for a in _arrows:
			if str(a["state"]) != "LODGED":
				continue
			var d: float = pos.distance_to(a["pos"])
			if d < best_ad:
				best_ad = d
				best_arr = a["pos"]
		if best_ad < 90000.0:
			return {"move": _steer_around_pillars(pos, best_arr, strafe), "shoot": false}
		return {"move": _steer_around_pillars(pos, _arena_rect.get_center(), strafe), "shoot": false}

	# Hunt nearest active enemy
	var best_enemy_pos := Vector2.ZERO
	var best_ed: float = 99999.0
	for sidx in _seat_order:
		var o: Dictionary = _players[sidx]
		if int(o["team"]) != my_team and int(o["state"]) == ArcherState.ACTIVE and float(o["invuln"]) <= 0.0:
			var d: float = pos.distance_to(o["pos"])
			if d < best_ed:
				best_ed = d
				best_enemy_pos = o["pos"]
	if best_ed < 90000.0:
		var to_e: Vector2 = (best_enemy_pos - pos).normalized()
		var shoot_now: bool = best_ed < BOT_SHOOT_RANGE and _line_clear_of_pillars(pos, best_enemy_pos)
		if shoot_now:
			return {"move": to_e, "shoot": true}
		var side := Vector2(-to_e.y, to_e.x) * strafe * 0.45
		return {"move": (to_e + side).normalized(), "shoot": false}

	return {"move": Vector2.ZERO, "shoot": false}


func _line_clear_of_pillars(a: Vector2, b: Vector2) -> bool:
	for k in range(1, 8):
		var pt: Vector2 = a.lerp(b, float(k) / 8.0)
		for pr in _pillars:
			if pr.has_point(pt):
				return false
	return true


func _project_outside_pillar(pt: Vector2, pr: Rect2) -> Vector2:
	var left_d: float = absf(pt.x - pr.position.x)
	var right_d: float = absf(pr.end.x - pt.x)
	var top_d: float = absf(pt.y - pr.position.y)
	var bot_d: float = absf(pr.end.y - pt.y)
	var m: float = minf(minf(left_d, right_d), minf(top_d, bot_d))
	if m == left_d:
		return Vector2(pr.position.x - 4.0, clampf(pt.y, pr.position.y, pr.end.y))
	if m == right_d:
		return Vector2(pr.end.x + 4.0, clampf(pt.y, pr.position.y, pr.end.y))
	if m == top_d:
		return Vector2(clampf(pt.x, pr.position.x, pr.end.x), pr.position.y - 4.0)
	return Vector2(clampf(pt.x, pr.position.x, pr.end.x), pr.end.y + 4.0)


func _step_arrows(delta: float, in_final: bool) -> void:
	var kept: Array[Dictionary] = []
	for a in _arrows:
		if str(a["state"]) != "FLYING":
			kept.append(a)
			continue
		var nxt: Vector2 = (a["pos"] as Vector2) + (a["dir"] as Vector2) * ARROW_SPEED * delta
		var stuck: bool = false

		# Check wall or pillar lodge (project pillar hits onto exterior surface so arrows stay reachable!)
		if not _arena_rect.grow(-8.0).has_point(nxt):
			nxt.x = clampf(nxt.x, _arena_rect.position.x + 12.0, _arena_rect.end.x - 12.0)
			nxt.y = clampf(nxt.y, _arena_rect.position.y + 12.0, _arena_rect.end.y - 12.0)
			stuck = true
		else:
			for pr in _pillars:
				if pr.has_point(nxt):
					nxt = _project_outside_pillar(nxt, pr)
					stuck = true
					break

		if stuck:
			a["pos"] = nxt
			a["state"] = "LODGED"
			kept.append(a)
			continue

		a["pos"] = nxt
		var hit_enemy: bool = false
		var ateam: int = int(a["team"])
		var owner_idx: int = int(a["owner"])
		for sidx in _seat_order:
			var p: Dictionary = _players[sidx]
			if int(p["team"]) == ateam or int(p["state"]) != ArcherState.ACTIVE or float(p["invuln"]) > 0.0:
				continue
			if nxt.distance_to(p["pos"]) <= PLAYER_RADIUS + ARROW_RADIUS:
				hit_enemy = true
				p["state"] = ArcherState.PINNED
				p["pin_timer"] = PIN_DURATION
				p["pin_angle"] = float(a["angle"])
				(p["rig"] as CharacterRig).set_pose("loss")
				(p["rig"] as CharacterRig).trigger_squash(Vector2(1.30, 0.72))

				var pts: int = FINAL_PIN_POINTS if in_final else PIN_POINTS
				_team_scores[ateam] = int(_team_scores[ateam]) + pts # even if the archer has left since
				if _players.has(owner_idx):
					add_seat_score(owner_idx, pts)
				_fx.shake(0.16, 6.0)
				_fx.ring(p["pos"], 52.0, Palette.MUSTARD)
				_fx.callout((p["pos"] as Vector2) - Vector2(0.0, 46.0), "PINNED! +%d" % pts, Palette.RED if ateam == 0 else Palette.DARK_TEAL)
				break

		if not hit_enemy:
			kept.append(a)
	_arrows = kept


func _check_rescues_and_pickups() -> void:
	# Teammate rescues free pinned ally AND reload the rescuer!
	for rescuer_idx in _seat_order:
		var r: Dictionary = _players[rescuer_idx]
		if int(r["state"]) != ArcherState.ACTIVE:
			continue
		for target_idx in _seat_order:
			if target_idx == rescuer_idx:
				continue
			var t: Dictionary = _players[target_idx]
			if int(t["team"]) != int(r["team"]) or int(t["state"]) != ArcherState.PINNED:
				continue
			if (r["pos"] as Vector2).distance_to(t["pos"]) <= RESCUE_RADIUS:
				t["state"] = ArcherState.ACTIVE
				t["invuln"] = INVULN_DURATION
				(t["rig"] as CharacterRig).set_pose("idle")
				(t["rig"] as CharacterRig).trigger_squash(Vector2(0.84, 1.24))
				if int(r["ammo"]) < MAX_ARROWS:
					r["ammo"] = MAX_ARROWS
					_fx.callout((t["pos"] as Vector2) - Vector2(0.0, 44.0), "RESCUED +ARROW!", Palette.DARK_TEAL)
				else:
					_arrows.append({"state": "LODGED", "owner": -1, "team": -1, "pos": t["pos"], "dir": Vector2.RIGHT, "angle": 0.0})
					_fx.callout((t["pos"] as Vector2) - Vector2(0.0, 44.0), "RESCUED!", Palette.DARK_TEAL)

	# Pick up lodged arrows
	var remaining_arrows: Array[Dictionary] = []
	for a in _arrows:
		if str(a["state"]) != "LODGED":
			remaining_arrows.append(a)
			continue
		var picked: bool = false
		for sidx in _seat_order:
			var p: Dictionary = _players[sidx]
			if int(p["state"]) != ArcherState.ACTIVE or int(p["ammo"]) >= MAX_ARROWS:
				continue
			if (p["pos"] as Vector2).distance_to(a["pos"]) <= PLAYER_RADIUS + ARROW_RADIUS + 8.0:
				p["ammo"] = MAX_ARROWS
				(p["rig"] as CharacterRig).trigger_squash(Vector2(0.90, 1.14))
				picked = true
				break
		if not picked:
			remaining_arrows.append(a)
	_arrows = remaining_arrows


func _resolve_world_bounds(pos: Vector2, rad: float) -> Vector2:
	var out: Vector2 = pos
	out.x = clampf(out.x, _arena_rect.position.x + rad, _arena_rect.end.x - rad)
	out.y = clampf(out.y, _arena_rect.position.y + rad, _arena_rect.end.y - rad)
	for pr in _pillars:
		var closest := Vector2(clampf(out.x, pr.position.x, pr.end.x), clampf(out.y, pr.position.y, pr.end.y))
		var diff: Vector2 = out - closest
		var d2: float = diff.length_squared()
		if d2 < rad * rad and d2 > 0.0001:
			var d: float = sqrt(d2)
			out += (diff / d) * (rad - d)
	out.x = clampf(out.x, _arena_rect.position.x + rad, _arena_rect.end.x - rad)
	out.y = clampf(out.y, _arena_rect.position.y + rad, _arena_rect.end.y - rad)
	return out


func _sync_rigs() -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var rig: CharacterRig = p["rig"]
		var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
		rig.position = pos
		rig.z_index = ArenaController.character_z(pos.y)
		if float(p["invuln"]) > 0.0:
			rig.modulate = Color(1.0, 1.0, 1.0, 0.80)
		else:
			rig.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var outer: Rect2 = _arena_rect.grow(WALL_PAD)
	outer.position += _fx.shake_offset
	var inner := Rect2(_arena_rect.position + _fx.shake_offset, _arena_rect.size)
	draw_rect(outer, Palette.NAVY, true)
	draw_rect(inner, Palette.PAPER, true)

	# Midfield divider + subtle team half tints
	var mid_x: float = inner.get_center().x
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * 0.5, inner.size.y)), Color(Palette.RED.r, Palette.RED.g, Palette.RED.b, 0.05), true)
	draw_rect(Rect2(Vector2(mid_x, inner.position.y), Vector2(inner.size.x * 0.5, inner.size.y)), Color(Palette.DARK_TEAL.r, Palette.DARK_TEAL.g, Palette.DARK_TEAL.b, 0.05), true)
	draw_line(Vector2(mid_x, inner.position.y), Vector2(mid_x, inner.end.y), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.16), 3.0)

	# Cover pillars
	for pr in _pillars:
		var r := Rect2(pr.position + _fx.shake_offset, pr.size)
		draw_rect(Rect2(r.position + Vector2(6.0, 6.0), r.size), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.18), true)
		draw_rect(r, Palette.LIGHT_TEAL, true)
		draw_rect(r, Palette.NAVY, false, 4.5)

	# Team rings & armed aim indicator underneath archers
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
		var is_red: bool = int(p["team"]) == 0
		var tcol: Color = Palette.RED if is_red else Palette.DARK_TEAL
		draw_arc(pos + Vector2(0.0, 36.0), 46.0, 0.0, TAU, 24, tcol, 5.5)
		if SessionManager.pattern_markers:
			if is_red:
				draw_rect(Rect2(pos + Vector2(-50.0, 26.0), Vector2(18.0, 18.0)), Palette.RED, true)
				draw_rect(Rect2(pos + Vector2(-50.0, 26.0), Vector2(18.0, 18.0)), Palette.NAVY, false, 2.5)
			else:
				var dc := pos + Vector2(-41.0, 35.0)
				draw_colored_polygon(PackedVector2Array([dc + Vector2(0, -10), dc + Vector2(10, 0), dc + Vector2(0, 10), dc + Vector2(-10, 0)]), Palette.DARK_TEAL)
		if int(p["state"]) == ArcherState.ACTIVE and int(p["ammo"]) > 0:
			var fdir: Vector2 = (p["facing"] as Vector2).normalized()
			var tip: Vector2 = pos + fdir * 66.0
			draw_line(pos + fdir * 28.0, tip, tcol, 5.0)
			draw_circle(tip, 6.0, Palette.MUSTARD)

	draw_rect(inner, Palette.NAVY, false, 4.0)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	var inner := Rect2(_arena_rect.position + _fx.shake_offset, _arena_rect.size)
	var mid_x: float = inner.get_center().x

	# Flying & lodged arrows above characters so nothing hides them
	for a in _arrows:
		var ap: Vector2 = (a["pos"] as Vector2) + _fx.shake_offset
		var dir: Vector2 = Vector2.from_angle(float(a["angle"]))
		var col: Color = Palette.MUSTARD if str(a["state"]) == "LODGED" else (Palette.RED if int(a["team"]) == 0 else Palette.DARK_TEAL)
		_fx.draw_line(ap - dir * 24.0, ap + dir * 24.0, Palette.NAVY, 8.0)
		_fx.draw_line(ap - dir * 22.0, ap + dir * 22.0, col, 4.0)
		if str(a["state"]) == "LODGED":
			_fx.draw_arc(ap, 20.0, 0.0, TAU, 16, Palette.MUSTARD, 3.0)

	# Top team score pill inside arena (drawn above characters)
	var sb := Rect2(Vector2(mid_x - 210.0, inner.position.y + 10.0), Vector2(420.0, 44.0))
	_fx.draw_rect(Rect2(sb.position, Vector2(210.0, 44.0)), Palette.RED, true)
	_fx.draw_rect(Rect2(Vector2(mid_x, sb.position.y), Vector2(210.0, 44.0)), Palette.DARK_TEAL, true)
	_fx.draw_rect(sb, Palette.NAVY, false, 3.5)
	_fx.draw_string(font, Vector2(sb.position.x, sb.position.y + 33.0), "RED  %d" % int(_team_scores[0]), HORIZONTAL_ALIGNMENT_CENTER, 210.0, 30, Palette.PAPER)
	_fx.draw_string(font, Vector2(mid_x, sb.position.y + 33.0), "TEAL  %d" % int(_team_scores[1]), HORIZONTAL_ALIGNMENT_CENTER, 210.0, 30, Palette.PAPER)

	# Pin rings & countdown on pinned archers cleanly above P# tag
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		if int(p["state"]) == ArcherState.PINNED:
			var rig: CharacterRig = p["rig"]
			var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
			var frac: float = clampf(float(p["pin_timer"]) / PIN_DURATION, 0.0, 1.0)
			_fx.draw_arc(pos, 58.0, -PI * 0.5, -PI * 0.5 + TAU * frac, 24, Palette.MUSTARD, 7.0)
			var label_y: float = maxf(130.0, pos.y + rig.get_tag_top() - 8.0)
			_fx.draw_string(font, Vector2(pos.x - 60.0, label_y), "PINNED!", HORIZONTAL_ALIGNMENT_CENTER, 120.0, 26, Palette.RED)
