extends MinigameBase
class_name MinigameRoyalFreight
## #12 Royal Freight!
## Spec: docs/games/012_royal_freight.md
## Fixed Teams (4/6/8p) strategy: deliver 3 crates, push the freight cart home,
## or (at 6/8p) win 2 captain duels. Timeout compares each team's highest progress bar.

enum UnitRole {
	CAPTAIN,
	RUNNER,
}

const MIN_PLAYERS: int = 4
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 90.0
const FINAL_PUSH_SEC: float = 20.0
const MAIN_OPS_DURATION: float = ROUND_DURATION - FINAL_PUSH_SEC
const WIN_HOLD_SEC: float = 1.3

const YARD_INNER_WIDTH: float = 1520.0
const YARD_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const DEPOT_WIDTH: float = 175.0
const PLAYER_RADIUS: float = 36.0
const RUNNER_SPEED: float = 345.0
const CARRY_SPEED_MULT: float = 0.82
const CAPTAIN_SPEED: float = 365.0
const STRIKE_RANGE: float = 96.0
const STRIKE_COOLDOWN: float = 0.75
const STUN_DURATION: float = 1.8
const INVULN_DURATION: float = 1.4

const CRATES_TO_WIN: int = 3
const DUELS_TO_WIN: int = 2
const MAX_BAR_PERCENT: int = 100
const CRATE_SPAWN_COUNT: int = 3
const CRATE_SIZE: float = 40.0
const CART_WIDTH: float = 104.0
const CART_HEIGHT: float = 64.0
const CART_PUSH_RADIUS: float = 118.0
const CART_PUSH_SPEED: float = 86.0
const FINAL_CART_MULT: float = 1.4
const DUEL_MIN_PLAYERS: int = 6

var _yard_rect: Rect2 = Rect2(200, 160, YARD_INNER_WIDTH, YARD_INNER_HEIGHT)
var _hud_bar_h: float = 72.0
var _cart_track_y: float = 740.0
var _crate_lane_y: float = 330.0
var _duel_enabled: bool = false
var _elapsed: float = 0.0
var _cart_pos_t: float = 0.5 # 0.0 = Red (left) win, 1.0 = Teal (right) win
var _extra_crate_spawned: bool = false
var _winner_team: int = -1
var _win_hold_timer: float = -1.0

var _crates_delivered: Dictionary = {0: 0, 1: 0}
var _duels_won: Dictionary = {0: 0, 1: 0}
var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _crates: Array[Dictionary] = [] # [{pos, carrier_seat}]

var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x012F8E1
	_elapsed = 0.0
	_cart_pos_t = 0.5
	_extra_crate_spawned = false
	_winner_team = -1
	_win_hold_timer = -1.0
	_crates_delivered = {0: 0, 1: 0}
	_duels_won = {0: 0, 1: 0}
	_seat_order.clear()
	_players.clear()
	_crates.clear()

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
		play.position.x + (play.size.x - YARD_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - YARD_INNER_HEIGHT) * 0.5
	)
	_yard_rect = Rect2(origin, Vector2(YARD_INNER_WIDTH, YARD_INNER_HEIGHT))
	_crate_lane_y = _yard_rect.position.y + _hud_bar_h + 108.0
	_cart_track_y = _yard_rect.end.y - 110.0
	_duel_enabled = active_seats.size() >= DUEL_MIN_PLAYERS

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
		var slot_in_team: int = int(team_placed[tid])
		team_placed[tid] = slot_in_team + 1
		var total_t: int = maxi(1, int(team_counts[tid]))

		var role: int = UnitRole.CAPTAIN if slot_in_team == 0 else UnitRole.RUNNER
		var sx: float = _yard_rect.position.x + DEPOT_WIDTH * 0.55 if tid == 0 else _yard_rect.end.x - DEPOT_WIDTH * 0.55
		var sy: float = _yard_rect.position.y + _hud_bar_h + 64.0 + (_yard_rect.size.y - _hud_bar_h - 128.0) * (float(slot_in_team) + 0.5) / float(total_t)
		var spos := Vector2(sx, sy)
		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96

		_players[sidx] = {
			"seat_index": sidx,
			"team": tid,
			"role": role,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"pos": spos,
			"facing": Vector2.RIGHT if tid == 0 else Vector2.LEFT,
			"stun_timer": 0.0,
			"invuln": 0.6,
			"strike_cd": 0.0,
			"strike_fx": 0.0,
			"drop_cd": 0.0,
			"carrying_crate": -1,
			"bot_job": "CART" if (role == UnitRole.RUNNER and slot_in_team % 2 == 0) else "CRATE",
		}

	for i in range(CRATE_SPAWN_COUNT):
		var cx: float = _yard_rect.get_center().x + (float(i) - 1.0) * 165.0
		_crates.append({"pos": Vector2(cx, _crate_lane_y), "carrier": -1})

	_sync_rigs()
	_sync_seat_plate_bars()
	queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	var left: Dictionary = _players[seat_index]
	for cr in _crates:
		if int(cr["carrier"]) == seat_index:
			cr["carrier"] = -1
			cr["pos"] = left["pos"]
	if int(left["role"]) != UnitRole.CAPTAIN:
		return
	for sidx in _seat_order: # every team needs a Captain, so a Runner takes the crown
		var p: Dictionary = _players[sidx]
		if sidx != seat_index and int(p["team"]) == int(left["team"]):
			if int(p["carrying_crate"]) >= 0:
				var ci: int = int(p["carrying_crate"])
				_crates[ci]["carrier"] = -1
				_crates[ci]["pos"] = p["pos"]
				p["carrying_crate"] = -1
			p["role"] = UnitRole.CAPTAIN
			return

func _on_minigame_start() -> void:
	for sidx in _seat_order:
		(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_fx.step(delta)

	if _win_hold_timer >= 0.0:
		_win_hold_timer -= delta
		queue_redraw()
		if _win_hold_timer <= 0.0:
			_finish_with_winner()
		return

	var in_final: bool = _elapsed >= MAIN_OPS_DURATION
	if in_final and not _extra_crate_spawned:
		_extra_crate_spawned = true
		_crates.append({"pos": Vector2(_yard_rect.get_center().x, _crate_lane_y + 72.0), "carrier": -1})
		_fx.callout(_yard_rect.get_center(), "FINAL PUSH!", Palette.RED, 1.2)

	_step_players(delta)
	if _win_hold_timer < 0.0:
		_step_crates()
	if _win_hold_timer < 0.0:
		_step_cart(delta, in_final)
	_sync_seat_plate_bars()
	_sync_rigs()

	queue_redraw()


func _on_minigame_time_up() -> void:
	if _winner_team >= 0 or _winner_team == -2:
		_finish_with_winner()
		return
	var b0: int = int(round(_team_best_bar(0) * 100.0))
	var b1: int = int(round(_team_best_bar(1) * 100.0))
	var s0: int = int(round(_team_second_bar(0) * 100.0))
	var s1: int = int(round(_team_second_bar(1) * 100.0))
	finish_with_team_totals({0: b0 * 101 + s0, 1: b1 * 101 + s1})


func _trigger_victory(team_id: int, reason: String) -> void:
	if _winner_team >= 0 or _winner_team == -2:
		return
	_winner_team = team_id
	_win_hold_timer = WIN_HOLD_SEC
	var tname: String = "RED TEAM" if team_id == 0 else "TEAL TEAM"
	_fx.banner("%s WINS - %s!" % [tname, reason], _yard_rect.get_center(), Palette.RED if _winner_team == 0 else Palette.DARK_TEAL)
	_fx.shake(0.28, 8.3)
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		(p["rig"] as CharacterRig).set_pose("win" if int(p["team"]) == team_id else "loss")


func _trigger_tie_victory(reason: String) -> void:
	if _winner_team >= 0 or _winner_team == -2:
		return
	_winner_team = -2
	_win_hold_timer = WIN_HOLD_SEC
	_fx.banner("PHOTO FINISH - %s!" % reason, _yard_rect.get_center(), Palette.MUSTARD)
	_fx.shake(0.24, 7.0)
	for sidx in _seat_order:
		(_players[sidx]["rig"] as CharacterRig).set_pose("win")


func _finish_with_winner() -> void:
	if _winner_team == -2:
		for sidx in _seat_order:
			set_seat_score(sidx, MAX_BAR_PERCENT)
		finish_with_team_totals({0: 1, 1: 1})
		return
	for sidx in _seat_order:
		var tid: int = int(_players[sidx]["team"])
		set_seat_score(sidx, MAX_BAR_PERCENT if tid == _winner_team else mini(99, int(round(_team_best_bar(tid) * 100.0))))
	finish_with_team_totals({_winner_team: 1, 1 - _winner_team: 0})


func _step_players(delta: float) -> void:
	var pending_strikes: Array[int] = []
	var min_y: float = _yard_rect.position.y + _hud_bar_h + 44.0
	var max_y: float = _yard_rect.end.y - 44.0

	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		p["invuln"] = maxf(0.0, float(p["invuln"]) - delta)
		p["strike_cd"] = maxf(0.0, float(p["strike_cd"]) - delta)
		p["strike_fx"] = maxf(0.0, float(p["strike_fx"]) - delta)
		p["drop_cd"] = maxf(0.0, float(p["drop_cd"]) - delta)

		if float(p["stun_timer"]) > 0.0:
			p["stun_timer"] = float(p["stun_timer"]) - delta
			if float(p["stun_timer"]) <= 0.0:
				p["invuln"] = INVULN_DURATION
				(p["rig"] as CharacterRig).set_pose("idle")
			continue

		var inp: Dictionary = _read_player_input(p)
		var mv: Vector2 = inp["move"]
		if mv.length() > 0.12:
			p["facing"] = mv.normalized()

		var spd: float = CAPTAIN_SPEED if int(p["role"]) == UnitRole.CAPTAIN else RUNNER_SPEED
		if int(p["carrying_crate"]) >= 0:
			spd *= CARRY_SPEED_MULT

		var pos: Vector2 = (p["pos"] as Vector2) + mv.limit_length(1.0) * spd * delta
		pos.x = clampf(pos.x, _yard_rect.position.x + PLAYER_RADIUS, _yard_rect.end.x - PLAYER_RADIUS)
		pos.y = clampf(pos.y, min_y, max_y)
		p["pos"] = pos

		if bool(inp["action"]):
			if int(p["role"]) == UnitRole.CAPTAIN:
				if float(p["strike_cd"]) <= 0.0:
					p["strike_cd"] = STRIKE_COOLDOWN
					p["strike_fx"] = 0.22
					pending_strikes.append(sidx)
					(p["rig"] as CharacterRig).trigger_squash(Vector2(1.26, 0.76))
			else:
				if int(p["carrying_crate"]) >= 0:
					# Drop carried crate cleanly with brief cooldown so auto-grab doesn't immediately re-grab it
					var ci: int = int(p["carrying_crate"])
					_crates[ci]["carrier"] = -1
					_crates[ci]["pos"] = pos
					p["carrying_crate"] = -1
					p["drop_cd"] = 0.35
				else:
					_try_grab_crate(sidx)

	# Soft player-to-player separation so clustered runners/captains stay distinct
	var min_sep: float = PLAYER_RADIUS * 1.55
	for i in range(_seat_order.size()):
		for j in range(i + 1, _seat_order.size()):
			var pa: Dictionary = _players[_seat_order[i]]
			var pb: Dictionary = _players[_seat_order[j]]
			var d: Vector2 = (pb["pos"] as Vector2) - (pa["pos"] as Vector2)
			var dist: float = d.length()
			if dist < min_sep:
				var nrm: Vector2 = d / dist if dist > 0.01 else Vector2(1.0, 0.0)
				var push: Vector2 = nrm * (min_sep - dist) * 0.5
				var pos_a: Vector2 = (pa["pos"] as Vector2) - push
				var pos_b: Vector2 = (pb["pos"] as Vector2) + push
				pos_a.x = clampf(pos_a.x, _yard_rect.position.x + PLAYER_RADIUS, _yard_rect.end.x - PLAYER_RADIUS)
				pos_a.y = clampf(pos_a.y, min_y, max_y)
				pos_b.x = clampf(pos_b.x, _yard_rect.position.x + PLAYER_RADIUS, _yard_rect.end.x - PLAYER_RADIUS)
				pos_b.y = clampf(pos_b.y, min_y, max_y)
				pa["pos"] = pos_a
				pb["pos"] = pos_b

	# Resolve Captain strikes simultaneously: mutual vulnerable Captain strikes parry each other
	# without cancelling swings against nearby Runners.
	var parried_captains: Dictionary = {}
	if pending_strikes.size() >= 2:
		for i in range(pending_strikes.size()):
			for j in range(i + 1, pending_strikes.size()):
				var a_idx: int = pending_strikes[i]
				var b_idx: int = pending_strikes[j]
				var a: Dictionary = _players[a_idx]
				var b: Dictionary = _players[b_idx]
				if int(a["team"]) == int(b["team"]) or float(a["invuln"]) > 0.0 or float(b["invuln"]) > 0.0:
					continue
				if (a["pos"] as Vector2).distance_to(b["pos"]) <= STRIKE_RANGE:
					var diff: Vector2 = (b["pos"] as Vector2) - (a["pos"] as Vector2)
					var nrm: Vector2 = diff.normalized() if diff.length() > 0.01 else Vector2.RIGHT
					var pos_a: Vector2 = (a["pos"] as Vector2) - nrm * 36.0
					var pos_b: Vector2 = (b["pos"] as Vector2) + nrm * 36.0
					pos_a.x = clampf(pos_a.x, _yard_rect.position.x + PLAYER_RADIUS, _yard_rect.end.x - PLAYER_RADIUS)
					pos_a.y = clampf(pos_a.y, min_y, max_y)
					pos_b.x = clampf(pos_b.x, _yard_rect.position.x + PLAYER_RADIUS, _yard_rect.end.x - PLAYER_RADIUS)
					pos_b.y = clampf(pos_b.y, min_y, max_y)
					a["pos"] = pos_a
					b["pos"] = pos_b
					parried_captains[a_idx] = true
					parried_captains[b_idx] = true
					var mid: Vector2 = (pos_a + pos_b) * 0.5
					_fx.ring(mid, 52.0, Palette.MUSTARD, 0.28)
					_fx.callout(mid - Vector2(0.0, 36.0), "PARRY!", Palette.MUSTARD, 0.75)

	var duel_winners: Array[int] = []
	for striker_idx in pending_strikes:
		var cap: Dictionary = _players[striker_idx]
		var cpos: Vector2 = cap["pos"]
		var cteam: int = int(cap["team"])
		for other_idx in _seat_order:
			if other_idx == striker_idx:
				continue
			if parried_captains.has(striker_idx) and parried_captains.has(other_idx):
				continue
			var o: Dictionary = _players[other_idx]
			if int(o["team"]) == cteam or float(o["stun_timer"]) > 0.0 or float(o["invuln"]) > 0.0:
				continue
			if cpos.distance_to(o["pos"]) <= STRIKE_RANGE:
				o["stun_timer"] = STUN_DURATION
				(o["rig"] as CharacterRig).set_pose("loss")
				(o["rig"] as CharacterRig).trigger_squash(Vector2(1.28, 0.74))
				if int(o["carrying_crate"]) >= 0:
					var ci: int = int(o["carrying_crate"])
					_crates[ci]["carrier"] = -1
					_crates[ci]["pos"] = o["pos"]
					o["carrying_crate"] = -1
				_fx.ring(o["pos"], 54.0, Palette.RED)
				if _duel_enabled and int(o["role"]) == UnitRole.CAPTAIN:
					_duels_won[cteam] = int(_duels_won[cteam]) + 1
					_fx.shake(0.22)
					_fx.callout((o["pos"] as Vector2) - Vector2(0.0, 44.0), "DUEL %d/%d!" % [int(_duels_won[cteam]), DUELS_TO_WIN], Palette.MUSTARD, 1.0)
					if int(_duels_won[cteam]) >= DUELS_TO_WIN and not duel_winners.has(cteam):
						duel_winners.append(cteam)
				else:
					_fx.callout((o["pos"] as Vector2) - Vector2(0.0, 44.0), "STUNNED!", Palette.RED, 0.8)

	if duel_winners.size() == 1:
		_trigger_victory(duel_winners[0], "CAPTAIN DUELS")
	elif duel_winners.size() >= 2:
		_trigger_tie_victory("CAPTAIN DUELS")


func _try_grab_crate(seat_idx: int) -> void:
	var p: Dictionary = _players[seat_idx]
	if int(p["role"]) != UnitRole.RUNNER or int(p["carrying_crate"]) >= 0:
		return
	var pos: Vector2 = p["pos"]
	for i in range(_crates.size()):
		if int(_crates[i]["carrier"]) >= 0:
			continue
		if pos.distance_to(_crates[i]["pos"]) <= PLAYER_RADIUS + CRATE_SIZE * 0.85:
			_crates[i]["carrier"] = seat_idx
			p["carrying_crate"] = i
			(p["rig"] as CharacterRig).trigger_squash(Vector2(0.86, 1.18))
			return


func _step_crates() -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		if int(p["role"]) == UnitRole.RUNNER and float(p["stun_timer"]) <= 0.0 and float(p["drop_cd"]) <= 0.0 and int(p["carrying_crate"]) < 0:
			_try_grab_crate(sidx)

	var crate_winners: Array[int] = []
	for i in range(_crates.size()):
		var cr: Dictionary = _crates[i]
		var cseat: int = int(cr["carrier"])
		if cseat < 0:
			continue
		var carrier: Dictionary = _players[cseat]
		var pos: Vector2 = carrier["pos"]
		cr["pos"] = pos + Vector2(0.0, -54.0)
		var tid: int = int(carrier["team"])
		var delivered: bool = (tid == 0 and pos.x <= _yard_rect.position.x + DEPOT_WIDTH) or (tid == 1 and pos.x >= _yard_rect.end.x - DEPOT_WIDTH)
		if delivered:
			carrier["carrying_crate"] = -1
			cr["carrier"] = -1
			cr["pos"] = Vector2(_yard_rect.get_center().x + rng.randf_range(-190.0, 190.0), _crate_lane_y)
			_crates_delivered[tid] = int(_crates_delivered[tid]) + 1
			_fx.shake(0.18, 5.3)
			_fx.ring(pos, 62.0, Palette.MUSTARD, 0.34)
			_fx.callout(pos - Vector2(0.0, 44.0), "CRATE %d/%d!" % [int(_crates_delivered[tid]), CRATES_TO_WIN], Palette.RED if tid == 0 else Palette.DARK_TEAL, 1.0)
			if int(_crates_delivered[tid]) >= CRATES_TO_WIN and not crate_winners.has(tid):
				crate_winners.append(tid)

	if crate_winners.size() == 1:
		_trigger_victory(crate_winners[0], "CRATES")
	elif crate_winners.size() >= 2:
		_trigger_tie_victory("CRATES")


func _step_cart(delta: float, in_final: bool) -> void:
	var cart_pos: Vector2 = _cart_world_pos()
	var red_pushers: int = 0
	var teal_pushers: int = 0
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		if float(p["stun_timer"]) > 0.0:
			continue
		if (p["pos"] as Vector2).distance_to(cart_pos) <= CART_PUSH_RADIUS:
			if int(p["team"]) == 0:
				red_pushers += 1
			else:
				teal_pushers += 1

	var net: int = teal_pushers - red_pushers # negative = moves left (Red wins), positive = moves right (Teal wins)
	if net != 0:
		var track_len: float = _yard_rect.size.x - DEPOT_WIDTH * 2.0
		var spd: float = CART_PUSH_SPEED * (FINAL_CART_MULT if in_final else 1.0) * float(clampi(net, -2, 2))
		_cart_pos_t = clampf(_cart_pos_t + (spd * delta) / maxf(1.0, track_len), 0.0, 1.0)
		if _cart_pos_t <= 0.0:
			_trigger_victory(0, "FREIGHT CART")
		elif _cart_pos_t >= 1.0:
			_trigger_victory(1, "FREIGHT CART")


func _cart_world_pos() -> Vector2:
	var left_x: float = _yard_rect.position.x + DEPOT_WIDTH
	var right_x: float = _yard_rect.end.x - DEPOT_WIDTH
	return Vector2(lerpf(left_x, right_x, _cart_pos_t), _cart_track_y)


func _team_bars(tid: int) -> Array[float]:
	var crate_p: float = clampf(float(_crates_delivered[tid]) / float(CRATES_TO_WIN), 0.0, 1.0)
	var cart_p: float = clampf((0.5 - _cart_pos_t) * 2.0, 0.0, 1.0) if tid == 0 else clampf((_cart_pos_t - 0.5) * 2.0, 0.0, 1.0)
	if _duel_enabled:
		var duel_p: float = clampf(float(_duels_won[tid]) / float(DUELS_TO_WIN), 0.0, 1.0)
		return [crate_p, cart_p, duel_p]
	return [crate_p, cart_p]


func _team_best_bar(tid: int) -> float:
	var best: float = 0.0
	for v in _team_bars(tid):
		best = maxf(best, v)
	return best


func _team_second_bar(tid: int) -> float:
	var bars: Array[float] = _team_bars(tid)
	bars.sort()
	return bars[bars.size() - 2] if bars.size() >= 2 else 0.0


func _sync_seat_plate_bars() -> void:
	var p0: int = clampi(int(round(_team_best_bar(0) * 100.0)), 0, MAX_BAR_PERCENT)
	var p1: int = clampi(int(round(_team_best_bar(1) * 100.0)), 0, MAX_BAR_PERCENT)
	for sidx in _seat_order:
		var v: int = p0 if int(_players[sidx]["team"]) == 0 else p1
		if v != int(scores.get(sidx, 0)):
			set_seat_score(sidx, v)


func _read_player_input(p: Dictionary) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return {
			"move": get_seat_move_vector(sidx),
			"action": is_seat_just_pressed(sidx, "confirm"),
		}
	return bot_play(sidx, _compute_bot_input(p))


func _compute_bot_input(p: Dictionary) -> Dictionary:
	var pos: Vector2 = p["pos"]
	var tid: int = int(p["team"])
	var home_x: float = _yard_rect.position.x + DEPOT_WIDTH * 0.55 if tid == 0 else _yard_rect.end.x - DEPOT_WIDTH * 0.55

	if int(p["role"]) == UnitRole.CAPTAIN:
		# Prioritize striking nearby enemy crate carriers or enemy captain
		var best_target: Vector2 = _cart_world_pos()
		var best_prio: float = -99999.0
		var close_enemy: bool = false
		for other_idx in _seat_order:
			var o: Dictionary = _players[other_idx]
			if int(o["team"]) == tid or float(o["stun_timer"]) > 0.0 or float(o["invuln"]) > 0.0:
				continue
			var d: float = pos.distance_to(o["pos"])
			if d <= STRIKE_RANGE * 0.92:
				close_enemy = true
			var prio: float = 200.0 - d
			if int(o["carrying_crate"]) >= 0:
				prio += 320.0
			elif _duel_enabled and int(o["role"]) == UnitRole.CAPTAIN:
				prio += 260.0
			if prio > best_prio:
				best_prio = prio
				best_target = o["pos"]
		var to_t: Vector2 = best_target - pos
		return {"move": to_t.normalized() if to_t.length() > 14.0 else Vector2.ZERO, "action": close_enemy}

	# RUNNER bot
	if int(p["carrying_crate"]) >= 0:
		var home_pt := Vector2(home_x, pos.y)
		return {"move": (home_pt - pos).normalized(), "action": false}

	if str(p["bot_job"]) == "CART":
		var cpos: Vector2 = _cart_world_pos()
		var to_c: Vector2 = cpos - pos
		return {"move": to_c.normalized() if to_c.length() > 24.0 else Vector2.ZERO, "action": false}

	# Seek nearest loose crate
	var best_cr: Vector2 = _cart_world_pos()
	var best_d: float = 99999.0
	for cr in _crates:
		if int(cr["carrier"]) >= 0:
			continue
		var d: float = pos.distance_to(cr["pos"])
		if d < best_d:
			best_d = d
			best_cr = cr["pos"]
	var to_cr: Vector2 = best_cr - pos
	return {"move": to_cr.normalized() if to_cr.length() > 10.0 else Vector2.ZERO, "action": false}


func _sync_rigs() -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var rig: CharacterRig = p["rig"]
		var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
		rig.position = pos
		rig.z_index = ArenaController.character_z(pos.y)
		rig.modulate = Color(1.0, 1.0, 1.0, 0.78) if float(p["invuln"]) > 0.0 else Color.WHITE


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var font: Font = Palette.get_display_font()
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var inner := Rect2(_yard_rect.position + _fx.shake_offset, _yard_rect.size)
	draw_rect(inner.grow(WALL_PAD), Palette.NAVY, true)
	draw_rect(inner, Palette.PAPER, true)

	# Top team win-condition progress bar strip
	var hud := Rect2(inner.position, Vector2(inner.size.x, _hud_bar_h))
	draw_rect(hud, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.06), true)
	draw_line(Vector2(inner.position.x, hud.end.y), Vector2(inner.end.x, hud.end.y), Palette.NAVY, 3.5)
	_draw_team_win_bars(hud, 0, font)
	_draw_team_win_bars(hud, 1, font)

	# Left Red Depot & Right Teal Depot
	var dep_y: float = hud.end.y
	var dep_h: float = inner.end.y - dep_y
	var red_dep := Rect2(Vector2(inner.position.x, dep_y), Vector2(DEPOT_WIDTH, dep_h))
	var teal_dep := Rect2(Vector2(inner.end.x - DEPOT_WIDTH, dep_y), Vector2(DEPOT_WIDTH, dep_h))
	draw_rect(red_dep, Color(Palette.RED.r, Palette.RED.g, Palette.RED.b, 0.14), true)
	draw_rect(teal_dep, Color(Palette.DARK_TEAL.r, Palette.DARK_TEAL.g, Palette.DARK_TEAL.b, 0.14), true)
	draw_line(Vector2(red_dep.end.x, dep_y), Vector2(red_dep.end.x, inner.end.y), Palette.RED, 4.0)
	draw_line(Vector2(teal_dep.position.x, dep_y), Vector2(teal_dep.position.x, inner.end.y), Palette.DARK_TEAL, 4.0)
	draw_string(font, Vector2(red_dep.position.x, dep_y + 32.0), "RED DEPOT", HORIZONTAL_ALIGNMENT_CENTER, DEPOT_WIDTH, 24, Palette.RED)
	draw_string(font, Vector2(teal_dep.position.x, dep_y + 32.0), "TEAL DEPOT", HORIZONTAL_ALIGNMENT_CENTER, DEPOT_WIDTH, 24, Palette.DARK_TEAL)

	# Optional midfield Captain Duel Ring (6p / 8p)
	if _duel_enabled:
		var dc := Vector2(inner.get_center().x, lerpf(_crate_lane_y, _cart_track_y, 0.5) + _fx.shake_offset.y)
		draw_circle(dc, 78.0, Color(Palette.MUSTARD.r, Palette.MUSTARD.g, Palette.MUSTARD.b, 0.12))
		draw_arc(dc, 78.0, 0.0, TAU, 32, Palette.MUSTARD, 3.5)
		draw_string(font, Vector2(dc.x - 64.0, dc.y + 8.0), "DUEL RING", HORIZONTAL_ALIGNMENT_CENTER, 128.0, 22, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.45))

	# Freight Cart horizontal rail + cart car
	var rail_y: float = _cart_track_y + _fx.shake_offset.y
	draw_line(Vector2(red_dep.end.x, rail_y - 14.0), Vector2(teal_dep.position.x, rail_y - 14.0), Palette.NAVY, 4.0)
	draw_line(Vector2(red_dep.end.x, rail_y + 14.0), Vector2(teal_dep.position.x, rail_y + 14.0), Palette.NAVY, 4.0)
	var cpos: Vector2 = _cart_world_pos() + _fx.shake_offset
	draw_arc(cpos, CART_PUSH_RADIUS, 0.0, TAU, 32, Color(Palette.MUSTARD.r, Palette.MUSTARD.g, Palette.MUSTARD.b, 0.45), 4.0)
	var crect := Rect2(cpos - Vector2(CART_WIDTH * 0.5, CART_HEIGHT * 0.5), Vector2(CART_WIDTH, CART_HEIGHT))
	draw_rect(crect, Palette.MUSTARD, true)
	draw_rect(crect, Palette.NAVY, false, 4.5)
	draw_string(font, Vector2(crect.position.x, crect.position.y + 42.0), "CART", HORIZONTAL_ALIGNMENT_CENTER, crect.size.x, 28, Palette.NAVY)

	# Team rings & Captain sword arcs
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
		var tid: int = int(p["team"])
		var tcol: Color = Palette.RED if tid == 0 else Palette.DARK_TEAL
		draw_arc(pos + Vector2(0.0, 36.0), 44.0, 0.0, TAU, 24, tcol, 5.5)
		if SessionManager.pattern_markers:
			var mp: Vector2 = pos + Vector2(0.0, 62.0)
			if tid == 0:
				var dia := PackedVector2Array([mp + Vector2(0, -7), mp + Vector2(7, 0), mp + Vector2(0, 7), mp + Vector2(-7, 0)])
				draw_colored_polygon(dia, tcol)
				dia.append(dia[0])
				draw_polyline(dia, Palette.NAVY, 2.0)
			else:
				draw_circle(mp, 6.5, tcol)
				draw_arc(mp, 6.5, 0.0, TAU, 16, Palette.NAVY, 2.0)
		if int(p["role"]) == UnitRole.CAPTAIN and float(p["strike_fx"]) > 0.0:
			draw_arc(pos, STRIKE_RANGE, 0.0, TAU, 24, Palette.MUSTARD, 6.0)

	# Loose supply crates on floor (carried crates draw on _fx above characters)
	for cr in _crates:
		if int(cr["carrier"]) >= 0:
			continue
		_draw_crate(self, (cr["pos"] as Vector2) + _fx.shake_offset)

	draw_rect(inner, Palette.NAVY, false, 4.5)


func _draw_crate(canvas: CanvasItem, cp: Vector2) -> void:
	var box := Rect2(cp - Vector2(CRATE_SIZE * 0.5, CRATE_SIZE * 0.5), Vector2(CRATE_SIZE, CRATE_SIZE))
	canvas.draw_rect(box, Palette.MUSTARD, true)
	canvas.draw_rect(box, Palette.NAVY, false, 3.5)
	canvas.draw_line(box.position, box.end, Palette.NAVY, 2.5)
	canvas.draw_line(Vector2(box.end.x, box.position.y), Vector2(box.position.x, box.end.y), Palette.NAVY, 2.5)


func _draw_team_win_bars(hud: Rect2, tid: int, font: Font) -> void:
	var half_w: float = hud.size.x * 0.5 - 24.0
	var base_x: float = hud.position.x + 14.0 if tid == 0 else hud.get_center().x + 10.0
	var col: Color = Palette.RED if tid == 0 else Palette.DARK_TEAL
	var tname: String = "RED" if tid == 0 else "TEAL"
	var bars: Array[float] = _team_bars(tid)
	var labels: Array[String] = [
		"CRATES %d/%d" % [int(_crates_delivered[tid]), CRATES_TO_WIN],
		"CART %d%%" % int(round(bars[1] * 100.0)),
	]
	if _duel_enabled:
		labels.append("DUELS %d/%d" % [int(_duels_won[tid]), DUELS_TO_WIN])

	var pill_w: float = (half_w - 76.0 - float(labels.size() - 1) * 10.0) / float(labels.size())
	draw_string(font, Vector2(base_x, hud.position.y + 48.0), tname, HORIZONTAL_ALIGNMENT_LEFT, 70.0, 32, col)
	for i in range(labels.size()):
		var bx: float = base_x + 74.0 + float(i) * (pill_w + 10.0)
		var br := Rect2(Vector2(bx, hud.position.y + 14.0), Vector2(pill_w, 44.0))
		draw_rect(br, Palette.PAPER, true)
		draw_rect(Rect2(br.position, Vector2(br.size.x * clampf(bars[i], 0.0, 1.0), br.size.y)), col, true)
		draw_rect(br, Palette.NAVY, false, 3.0)
		var fg: Color = Palette.PAPER if bars[i] > 0.55 else Palette.NAVY
		draw_string(font, Vector2(br.position.x, br.position.y + 31.0), labels[i], HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 22, fg)


func _draw_fx() -> void:
	# Carried crates render above character sprites
	for cr in _crates:
		if int(cr["carrier"]) >= 0:
			_draw_crate(_fx, (cr["pos"] as Vector2) + _fx.shake_offset)

	# Crown on each Captain's seat tag
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		if int(p["role"]) == UnitRole.CAPTAIN:
			var base: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset + Vector2(0.0, (p["rig"] as CharacterRig).get_tag_top())
			var crown := PackedVector2Array([
				base + Vector2(-30.0, 0.0), base + Vector2(-38.0, -34.0), base + Vector2(-17.0, -18.0), base + Vector2(0.0, -42.0),
				base + Vector2(17.0, -18.0), base + Vector2(38.0, -34.0), base + Vector2(30.0, 0.0),
			])
			_fx.draw_colored_polygon(crown, Palette.MUSTARD)
			crown.append(crown[0])
			_fx.draw_polyline(crown, Palette.NAVY, 4.0)
