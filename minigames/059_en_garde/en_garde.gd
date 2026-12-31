extends MinigameBase
class_name MinigameEnGarde
## #59 En Garde!
## Spec: docs/games/059_en_garde.md
## Side-view fencing tug-of-war on a stone bridge. Win a clash to claim Right of Way,
## sprint past territory lines before rivals respawn, or hurl your sword for a clutch steal.

enum FencerState {
	DUELING,
	LUNGING,
	RESPAWNING,
}

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 45.0
const FINAL_PRESS_SEC: float = 12.0
const MAIN_DUEL_DURATION: float = ROUND_DURATION - FINAL_PRESS_SEC

const BRIDGE_LENGTH: float = 1520.0
const BRIDGE_HEIGHT: float = 660.0
const WALL_PAD: float = 20.0
const ZONE_COUNT: int = 6
const DUEL_WIN_ZONES: int = 3

const PLAYER_HALF_W: float = 32.0
const MOVE_SPEED: float = 340.0
const ADVANCE_SPEED_MULT: float = 1.14
const LUNGE_SPEED: float = 640.0
const LUNGE_DURATION: float = 0.22
const LUNGE_COOLDOWN: float = 0.55
const FINAL_LUNGE_CD_MULT: float = 0.75
const FOIL_REACH: float = 96.0
const SWORD_LENGTH: float = 68.0
const THROW_SPEED: float = 760.0
const SWORD_REGEN_SEC: float = 2.4
const RESPAWN_DURATION: float = 1.4
const SPAWN_SHIELD_SEC: float = 0.6
const ZONE_POINTS: int = 1
const FINAL_ZONE_POINTS: int = 2

var _bridge_rect: Rect2 = Rect2(200, 190, BRIDGE_LENGTH, BRIDGE_HEIGHT)
var _deck_y: float = 690.0
var _elapsed: float = 0.0
var _is_duel_mode: bool = false
var _row_holder: int = -1 # seat holding Right of Way
var _row_dir: float = 1.0 # +1 moving right, -1 moving left
var _next_gate_x: float = 960.0
var _duel_win_hold: float = -1.0
var _win_banner: String = ""

var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _thrown_swords: Array[Dictionary] = [] # [{owner, pos, dir, guard}]

var _fx_layer: Node2D
var _shake_timer: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _bursts: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x59E96A
	_elapsed = 0.0
	_row_holder = -1
	_row_dir = 1.0
	_duel_win_hold = -1.0
	_win_banner = ""
	_shake_timer = 0.0
	_shake_offset = Vector2.ZERO
	_seat_order.clear()
	_players.clear()
	_thrown_swords.clear()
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
		play.position.x + (play.size.x - BRIDGE_LENGTH) * 0.5,
		play.position.y + (play.size.y - BRIDGE_HEIGHT) * 0.5
	)
	_bridge_rect = Rect2(origin, Vector2(BRIDGE_LENGTH, BRIDGE_HEIGHT))
	_deck_y = _bridge_rect.end.y - 124.0
	_next_gate_x = _bridge_rect.get_center().x

	_is_duel_mode = active_seats.size() == MIN_PLAYERS
	var n: int = maxi(MIN_PLAYERS, active_seats.size())
	var mid_x: float = _bridge_rect.get_center().x

	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var sx: float
		var face: float
		if _is_duel_mode:
			sx = mid_x - 240.0 if i == 0 else mid_x + 240.0
			face = 1.0 if i == 0 else -1.0
		else:
			sx = _bridge_rect.position.x + 120.0 + (BRIDGE_LENGTH - 240.0) * (float(i) + 0.5) / float(n)
			face = 1.0 if sx < mid_x else -1.0

		var spos := Vector2(sx, _deck_y - 54.0)
		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96

		_players[sidx] = {
			"seat_index": sidx,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"state": FencerState.DUELING,
			"pos": spos,
			"facing": face,
			"guard": 0 if (i % 2 == 0) else 1, # 0 = HIGH, 1 = LOW
			"has_sword": true,
			"sword_regen": 0.0,
			"lunge_timer": 0.0,
			"lunge_cd": 0.0,
			"respawn_timer": 0.0,
			"shield": 0.35,
			"kills": 0,
			"duel_dir": 1.0 if i == 0 else -1.0,
			"bot_guard_timer": rng.randf_range(0.5, 1.4),
		}

	_sync_rigs()
	queue_redraw()
	_fx_layer.queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	_thrown_swords.assign(_thrown_swords.filter(func(sw: Dictionary) -> bool: return int(sw["owner"]) != seat_index))
	if _row_holder == seat_index:
		_row_holder = -1

func _on_minigame_start() -> void:
	for sidx in _seat_order:
		(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_step_fx(delta)

	if _duel_win_hold >= 0.0:
		_duel_win_hold -= delta
		queue_redraw()
		_fx_layer.queue_redraw()
		if _duel_win_hold <= 0.0:
			_finish_round()
		return

	var in_final: bool = _elapsed >= MAIN_DUEL_DURATION
	_step_players(delta, in_final)
	_resolve_blade_clashes()
	_step_thrown_swords(delta)
	_check_territory_gates(in_final)
	_sync_rigs()

	queue_redraw()
	_fx_layer.queue_redraw()


func _on_minigame_time_up() -> void:
	_finish_round()


func _step_players(delta: float, in_final: bool) -> void:
	var cd_mult: float = FINAL_LUNGE_CD_MULT if in_final else 1.0
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		p["lunge_cd"] = maxf(0.0, float(p["lunge_cd"]) - delta)
		p["shield"] = maxf(0.0, float(p["shield"]) - delta)

		if not bool(p["has_sword"]):
			p["sword_regen"] = float(p["sword_regen"]) - delta
			if float(p["sword_regen"]) <= 0.0:
				p["has_sword"] = true

		var st: int = int(p["state"])
		if st == FencerState.RESPAWNING:
			p["respawn_timer"] = float(p["respawn_timer"]) - delta
			if float(p["respawn_timer"]) <= 0.0:
				p["state"] = FencerState.DUELING
				p["has_sword"] = true
				p["shield"] = SPAWN_SHIELD_SEC
				p["pos"] = Vector2(_respawn_x_for(sidx), _deck_y - 54.0)
				(p["rig"] as CharacterRig).visible = true
				(p["rig"] as CharacterRig).set_pose("idle")
				(p["rig"] as CharacterRig).trigger_squash(Vector2(0.86, 1.18))
			continue

		if st == FencerState.LUNGING:
			p["lunge_timer"] = float(p["lunge_timer"]) - delta
			var pos: Vector2 = p["pos"]
			pos.x = clampf(pos.x + float(p["facing"]) * LUNGE_SPEED * delta, _bridge_rect.position.x + PLAYER_HALF_W, _bridge_rect.end.x - PLAYER_HALF_W)
			p["pos"] = pos
			if float(p["lunge_timer"]) <= 0.0:
				p["state"] = FencerState.DUELING
			continue

		var inp: Dictionary = _read_player_input(p, delta)
		var mv: Vector2 = inp["move"]
		if absf(mv.x) > 0.15:
			p["facing"] = 1.0 if mv.x > 0.0 else -1.0
		if mv.y < -0.35:
			p["guard"] = 0
		elif mv.y > 0.35:
			p["guard"] = 1

		var spd: float = MOVE_SPEED * (ADVANCE_SPEED_MULT if sidx == _row_holder else 1.0)
		var pos: Vector2 = p["pos"]
		pos.x = clampf(pos.x + mv.x * spd * delta, _bridge_rect.position.x + PLAYER_HALF_W, _bridge_rect.end.x - PLAYER_HALF_W)
		p["pos"] = pos

		if bool(inp["lunge"]) and bool(p["has_sword"]) and float(p["lunge_cd"]) <= 0.0:
			p["state"] = FencerState.LUNGING
			p["lunge_timer"] = LUNGE_DURATION
			p["lunge_cd"] = LUNGE_COOLDOWN * cd_mult
			(p["rig"] as CharacterRig).trigger_squash(Vector2(1.30, 0.74))
		elif bool(inp["throw"]) and bool(p["has_sword"]):
			p["has_sword"] = false
			p["sword_regen"] = SWORD_REGEN_SEC
			var dir: float = float(p["facing"])
			_thrown_swords.append({
				"owner": sidx,
				"pos": pos + Vector2(dir * 42.0, -10.0),
				"dir": dir,
				"guard": int(p["guard"]),
			})
			(p["rig"] as CharacterRig).trigger_squash(Vector2(1.24, 0.78))


func _read_player_input(p: Dictionary, delta: float) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return {
			"move": get_seat_move_vector(sidx),
			"lunge": is_seat_just_pressed(sidx, "confirm"),
			"throw": is_seat_just_pressed(sidx, "cancel"),
		}
	return bot_play(sidx, _compute_bot_input(p, delta))


func _compute_bot_input(p: Dictionary, delta: float) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	var pos: Vector2 = p["pos"]

	p["bot_guard_timer"] = float(p["bot_guard_timer"]) - delta
	if float(p["bot_guard_timer"]) <= 0.0:
		p["bot_guard_timer"] = rng.randf_range(0.45, 1.25)
		p["guard"] = 1 - int(p["guard"])

	# Nearest active rival
	var nearest_dx: float = 99999.0
	var rival_guard: int = 0
	for other_idx in _seat_order:
		if other_idx == sidx:
			continue
		var o: Dictionary = _players[other_idx]
		if int(o["state"]) == FencerState.RESPAWNING:
			continue
		var dx: float = float((o["pos"] as Vector2).x) - pos.x
		if absf(dx) < absf(nearest_dx):
			nearest_dx = dx
			rival_guard = int(o["guard"])

	# If holding Right of Way, sprint toward the target gate and lunge through blockers!
	if sidx == _row_holder:
		var gx_dir: float = _row_dir
		var want_lunge: bool = absf(nearest_dx) < FOIL_REACH * 1.15 and signf(nearest_dx) == gx_dir and bool(p["has_sword"])
		var want_throw: bool = absf(nearest_dx) > 170.0 and absf(nearest_dx) < 330.0 and signf(nearest_dx) == gx_dir and rng.randf() < 0.025
		if want_lunge and int(p["guard"]) == rival_guard:
			p["guard"] = 1 - rival_guard
		return {"move": Vector2(gx_dir, 0.0), "lunge": want_lunge, "throw": want_throw}

	# Otherwise close in on Right-of-Way holder (or nearest rival)
	var target_x: float = float((_players[_row_holder]["pos"] as Vector2).x) if (_row_holder >= 0 and int(_players[_row_holder]["state"]) != FencerState.RESPAWNING) else pos.x + nearest_dx
	var dx_t: float = target_x - pos.x
	var dir_x: float = signf(dx_t) if absf(dx_t) > 12.0 else float(p["facing"])
	var lunge_now: bool = absf(nearest_dx) < FOIL_REACH * 1.18 and bool(p["has_sword"])
	if lunge_now and int(p["guard"]) == rival_guard and rng.randf() < 0.65:
		p["guard"] = 1 - rival_guard
	var throw_now: bool = absf(nearest_dx) > 190.0 and absf(nearest_dx) < 380.0 and rng.randf() < 0.018 and bool(p["has_sword"])
	return {"move": Vector2(dir_x, 0.0), "lunge": lunge_now, "throw": throw_now}


func _resolve_blade_clashes() -> void:
	for i in range(_seat_order.size()):
		var a_idx: int = _seat_order[i]
		var a: Dictionary = _players[a_idx]
		if int(a["state"]) == FencerState.RESPAWNING:
			continue
		for j in range(i + 1, _seat_order.size()):
			var b_idx: int = _seat_order[j]
			var b: Dictionary = _players[b_idx]
			if int(b["state"]) == FencerState.RESPAWNING:
				continue
			var a_pos: Vector2 = a["pos"]
			var b_pos: Vector2 = b["pos"]
			var dx: float = b_pos.x - a_pos.x
			var dist: float = absf(dx)
			if dist > FOIL_REACH:
				continue

			var a_lunging: bool = int(a["state"]) == FencerState.LUNGING and signf(dx) == float(a["facing"])
			var b_lunging: bool = int(b["state"]) == FencerState.LUNGING and signf(-dx) == float(b["facing"])
			if not a_lunging and not b_lunging:
				continue

			if a_lunging and b_lunging and int(a["guard"]) == int(b["guard"]):
				# Crisp parry spark + mutual bounce!
				var push: float = 52.0
				a["pos"] = Vector2(clampf(a_pos.x - signf(dx) * push, _bridge_rect.position.x + PLAYER_HALF_W, _bridge_rect.end.x - PLAYER_HALF_W), a_pos.y)
				b["pos"] = Vector2(clampf(b_pos.x + signf(dx) * push, _bridge_rect.position.x + PLAYER_HALF_W, _bridge_rect.end.x - PLAYER_HALF_W), b_pos.y)
				a["state"] = FencerState.DUELING
				b["state"] = FencerState.DUELING
				var mid: Vector2 = (a_pos + b_pos) * 0.5
				_bursts.append({"pos": mid, "radius": 44.0, "age": 0.0, "max_age": 0.24, "color": Palette.MUSTARD})
				_callouts.append({"pos": mid - Vector2(0.0, 44.0), "text": "PARRY!", "color": Palette.MUSTARD, "age": 0.0, "max_age": 0.65})
				continue

			if a_lunging and float(b["shield"]) <= 0.0:
				var blocked: bool = bool(b["has_sword"]) and signf(-dx) == float(b["facing"]) and int(b["guard"]) == int(a["guard"]) and int(b["state"]) == FencerState.DUELING
				if blocked:
					a["state"] = FencerState.DUELING
					a["pos"] = Vector2(clampf(a_pos.x - signf(dx) * 38.0, _bridge_rect.position.x + PLAYER_HALF_W, _bridge_rect.end.x - PLAYER_HALF_W), a_pos.y)
					_bursts.append({"pos": (a_pos + b_pos) * 0.5, "radius": 36.0, "age": 0.0, "max_age": 0.22, "color": Palette.MUSTARD})
				else:
					_defeat_fencer(a_idx, b_idx)
			elif b_lunging and float(a["shield"]) <= 0.0:
				var blocked: bool = bool(a["has_sword"]) and signf(dx) == float(a["facing"]) and int(a["guard"]) == int(b["guard"]) and int(a["state"]) == FencerState.DUELING
				if blocked:
					b["state"] = FencerState.DUELING
					b["pos"] = Vector2(clampf(b_pos.x + signf(dx) * 38.0, _bridge_rect.position.x + PLAYER_HALF_W, _bridge_rect.end.x - PLAYER_HALF_W), b_pos.y)
					_bursts.append({"pos": (a_pos + b_pos) * 0.5, "radius": 36.0, "age": 0.0, "max_age": 0.22, "color": Palette.MUSTARD})
				else:
					_defeat_fencer(b_idx, a_idx)


func _step_thrown_swords(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for sw in _thrown_swords:
		var pos: Vector2 = (sw["pos"] as Vector2) + Vector2(float(sw["dir"]) * THROW_SPEED * delta, 0.0)
		sw["pos"] = pos
		if pos.x < _bridge_rect.position.x or pos.x > _bridge_rect.end.x:
			continue
		var hit: bool = false
		var owner_idx: int = int(sw["owner"])
		for sidx in _seat_order:
			if sidx == owner_idx:
				continue
			var p: Dictionary = _players[sidx]
			if int(p["state"]) == FencerState.RESPAWNING or float(p["shield"]) > 0.0:
				continue
			if absf(pos.x - float((p["pos"] as Vector2).x)) <= PLAYER_HALF_W + 18.0:
				_defeat_fencer(owner_idx, sidx)
				hit = true
				break
		if not hit:
			kept.append(sw)
	_thrown_swords = kept


func _defeat_fencer(winner_idx: int, loser_idx: int) -> void:
	var loser: Dictionary = _players[loser_idx]
	loser["state"] = FencerState.RESPAWNING
	loser["respawn_timer"] = RESPAWN_DURATION
	(loser["rig"] as CharacterRig).visible = false

	var winner: Dictionary = _players[winner_idx]
	winner["kills"] = int(winner["kills"]) + 1
	_grant_right_of_way(winner_idx)

	_shake_timer = 0.16
	_bursts.append({"pos": loser["pos"], "radius": 56.0, "age": 0.0, "max_age": 0.30, "color": Palette.RED})
	_callouts.append({"pos": (loser["pos"] as Vector2) - Vector2(0.0, 44.0), "text": "TOUCHE!", "color": Palette.RED, "age": 0.0, "max_age": 0.85})


func _grant_right_of_way(seat_idx: int) -> void:
	_row_holder = seat_idx
	var px: float = float((_players[seat_idx]["pos"] as Vector2).x)
	var zone_w: float = BRIDGE_LENGTH / float(ZONE_COUNT)
	if _is_duel_mode:
		_row_dir = float(_players[seat_idx]["duel_dir"])
	else:
		# Advance toward whichever bridge end is farther away so there's real ground to cover!
		_row_dir = 1.0 if px < _bridge_rect.get_center().x else -1.0
	_next_gate_x = clampf(px + _row_dir * zone_w, _bridge_rect.position.x + 80.0, _bridge_rect.end.x - 80.0)


func _check_territory_gates(in_final: bool) -> void:
	if _row_holder < 0 or int(_players[_row_holder]["state"]) == FencerState.RESPAWNING:
		return
	var px: float = float((_players[_row_holder]["pos"] as Vector2).x)
	var crossed: bool = (_row_dir > 0.0 and px >= _next_gate_x) or (_row_dir < 0.0 and px <= _next_gate_x)
	if not crossed:
		return

	var pts: int = FINAL_ZONE_POINTS if in_final else ZONE_POINTS
	add_seat_score(_row_holder, pts)
	(_players[_row_holder]["rig"] as CharacterRig).trigger_squash(Vector2(0.84, 1.24))
	_bursts.append({"pos": Vector2(_next_gate_x, _deck_y - 40.0), "radius": 52.0, "age": 0.0, "max_age": 0.30, "color": Palette.DARK_TEAL})
	_callouts.append({"pos": Vector2(_next_gate_x, _deck_y - 110.0), "text": "+%d LINE!" % pts, "color": Palette.DARK_TEAL, "age": 0.0, "max_age": 0.90})

	var zone_w: float = BRIDGE_LENGTH / float(ZONE_COUNT)
	if _is_duel_mode and ((_row_dir > 0.0 and _next_gate_x >= _bridge_rect.end.x - 110.0) or (_row_dir < 0.0 and _next_gate_x <= _bridge_rect.position.x + 110.0)):
		add_seat_score(_row_holder, 2)
		_duel_win_hold = 1.0
		_win_banner = "P%d CLAIMS THE BRIDGE!" % (_row_holder + 1)
		return

	var next_x: float = _next_gate_x + _row_dir * zone_w
	if next_x > _bridge_rect.end.x - 80.0:
		_row_dir = -1.0
		_next_gate_x = _bridge_rect.end.x - 80.0 - zone_w
	elif next_x < _bridge_rect.position.x + 80.0:
		_row_dir = 1.0
		_next_gate_x = _bridge_rect.position.x + 80.0 + zone_w
	else:
		_next_gate_x = next_x


func _respawn_x_for(sidx: int) -> float:
	if _row_holder >= 0 and _row_holder != sidx:
		var rx: float = float((_players[_row_holder]["pos"] as Vector2).x)
		return clampf(rx + _row_dir * 320.0, _bridge_rect.position.x + 90.0, _bridge_rect.end.x - 90.0)
	return _bridge_rect.get_center().x + rng.randf_range(-340.0, 340.0)


func _finish_round() -> void:
	var sort_keys: Dictionary = {}
	for sidx in _seat_order:
		sort_keys[sidx] = [float(scores.get(sidx, 0)), float(_players[sidx]["kills"])]
	finish_with_sort_keys(sort_keys)


func _step_fx(delta: float) -> void:
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var mag: float = 6.0 * (_shake_timer / 0.16)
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
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var rig: CharacterRig = p["rig"]
		if int(p["state"]) == FencerState.RESPAWNING:
			rig.visible = false
			continue
		rig.visible = true
		var pos: Vector2 = (p["pos"] as Vector2) + _shake_offset
		rig.position = pos
		rig.z_index = ArenaController.character_z(pos.y) + (5 if sidx == _row_holder else 0)
		rig.modulate = Color(1.0, 1.0, 1.0, 0.80) if float(p["shield"]) > 0.0 else Color.WHITE


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var font: Font = Palette.get_display_font()
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var br := Rect2(_bridge_rect.position + _shake_offset, _bridge_rect.size)
	var dy: float = _deck_y + _shake_offset.y
	draw_rect(br.grow(WALL_PAD), Palette.NAVY, true)
	draw_rect(br, Palette.PAPER, true)

	# Bridge masonry deck & arches underneath
	var deck := Rect2(Vector2(br.position.x, dy), Vector2(br.size.x, br.end.y - dy))
	draw_rect(deck, Palette.DARK_TEAL, true)
	draw_rect(Rect2(Vector2(br.position.x, dy), Vector2(br.size.x, 16.0)), Palette.MUSTARD, true)
	for k in range(5):
		var ax: float = br.position.x + br.size.x * (float(k) + 0.5) / 5.0
		draw_circle(Vector2(ax, br.end.y + 8.0), 68.0, Palette.PAPER)
		draw_arc(Vector2(ax, br.end.y + 8.0), 68.0, PI, TAU, 24, Palette.NAVY, 4.0)
	draw_line(Vector2(br.position.x, dy), Vector2(br.end.x, dy), Palette.NAVY, 5.0)

	# Territory zone posts
	var zone_w: float = BRIDGE_LENGTH / float(ZONE_COUNT)
	for z in range(1, ZONE_COUNT):
		var zx: float = br.position.x + float(z) * zone_w
		draw_line(Vector2(zx, dy - 180.0), Vector2(zx, dy), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.22), 3.0)

	# Active target gate banner for Right-of-Way holder
	if _row_holder >= 0:
		var gx: float = _next_gate_x + _shake_offset.x
		draw_line(Vector2(gx, br.position.y + 40.0), Vector2(gx, dy), Palette.RED, 5.0)
		var gpill := Rect2(Vector2(gx - 58.0, br.position.y + 20.0), Vector2(116.0, 36.0))
		draw_rect(gpill, Palette.RED, true)
		draw_rect(gpill, Palette.NAVY, false, 3.0)
		draw_string(font, Vector2(gpill.position.x, gpill.position.y + 27.0), "GOAL LINE", HORIZONTAL_ALIGNMENT_CENTER, gpill.size.x, 22, Palette.PAPER)

	# Draw fencing foils for armed players
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		if int(p["state"]) == FencerState.RESPAWNING or not bool(p["has_sword"]):
			continue
		var pos: Vector2 = (p["pos"] as Vector2) + _shake_offset
		var face: float = float(p["facing"])
		var gy: float = -24.0 if int(p["guard"]) == 0 else 8.0
		var ext: float = FOIL_REACH if int(p["state"]) == FencerState.LUNGING else 66.0
		var hilt: Vector2 = pos + Vector2(face * 24.0, gy)
		var tip: Vector2 = pos + Vector2(face * ext, gy - (6.0 if int(p["guard"]) == 0 else -4.0))
		var blade_col: Color = Palette.MUSTARD if sidx == _row_holder else Palette.PAPER
		draw_line(hilt, tip, Palette.NAVY, 9.0)
		draw_line(hilt, tip, blade_col, 4.5)
		draw_circle(hilt, 9.0, Palette.MUSTARD if sidx == _row_holder else Palette.RED)
		draw_arc(hilt, 9.0, 0.0, TAU, 12, Palette.NAVY, 2.5)

	# Thrown swords
	for sw in _thrown_swords:
		var sp: Vector2 = (sw["pos"] as Vector2) + _shake_offset
		var d: float = float(sw["dir"])
		draw_line(sp - Vector2(d * 34.0, 0.0), sp + Vector2(d * 34.0, 0.0), Palette.NAVY, 9.0)
		draw_line(sp - Vector2(d * 32.0, 0.0), sp + Vector2(d * 32.0, 0.0), Palette.RED, 4.5)

	draw_rect(br, Palette.NAVY, false, 4.5)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	# Right-of-Way ADVANCE banner + drawn directional triangle above leader
	if _row_holder >= 0 and int(_players[_row_holder]["state"]) != FencerState.RESPAWNING:
		var lp: Vector2 = (_players[_row_holder]["pos"] as Vector2) + _shake_offset
		var box := Rect2(lp + Vector2(-72.0, -142.0), Vector2(144.0, 32.0))
		_fx_layer.draw_rect(box, Palette.MUSTARD, true)
		_fx_layer.draw_rect(box, Palette.NAVY, false, 3.0)
		_fx_layer.draw_string(font, Vector2(box.position.x, box.position.y + 24.0), "ADVANCE!", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 24, Palette.NAVY)
		var tri_c := Vector2(box.end.x + 18.0, box.get_center().y) if _row_dir > 0.0 else Vector2(box.position.x - 18.0, box.get_center().y)
		var tri := PackedVector2Array([
			tri_c + Vector2(_row_dir * 12.0, 0.0),
			tri_c + Vector2(-_row_dir * 10.0, -11.0),
			tri_c + Vector2(-_row_dir * 10.0, 11.0),
		])
		_fx_layer.draw_colored_polygon(tri, Palette.RED)

	for b in _bursts:
		var t: float = clampf(float(b["age"]) / float(b["max_age"]), 0.0, 1.0)
		var col: Color = b["color"]
		col.a = 1.0 - t
		_fx_layer.draw_arc(b["pos"], lerpf(12.0, float(b["radius"]) * 1.4, t), 0.0, TAU, 20, col, 5.0 * (1.0 - t))
	for c in _callouts:
		var t: float = clampf(float(c["age"]) / float(c["max_age"]), 0.0, 1.0)
		var col: Color = c["color"]
		col.a = 1.0 - smoothstep(0.6, 1.0, t)
		var pos: Vector2 = (c["pos"] as Vector2) + Vector2(0.0, -44.0 * t)
		_fx_layer.draw_string(font, pos - Vector2(85.0, 0.0), str(c["text"]), HORIZONTAL_ALIGNMENT_CENTER, 170.0, 32, col)

	if not _win_banner.is_empty():
		var wbox := Rect2(_bridge_rect.get_center() - Vector2(300.0, 52.0), Vector2(600.0, 104.0))
		_fx_layer.draw_rect(wbox.grow(6.0), Palette.PAPER, true)
		_fx_layer.draw_rect(wbox, Palette.RED, true)
		_fx_layer.draw_rect(wbox, Palette.NAVY, false, 5.0)
		_fx_layer.draw_string(font, Vector2(wbox.position.x, wbox.position.y + 68.0), _win_banner, HORIZONTAL_ALIGNMENT_CENTER, wbox.size.x, 44, Palette.PAPER)
