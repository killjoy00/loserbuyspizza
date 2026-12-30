extends MinigameBase
class_name MinigameRecruitRush
## #61 Recruit Rush!
## Spec: docs/games/061_recruit_rush.md
## Auto-fire up a 3-lane road. Shoot squad gates & risky weapon barrels for 20s,
## then unload full squads into the Pizza Truck Boss for the final 10s.

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 30.0
const GATE_PHASE_DURATION: float = 20.0
const BOSS_PHASE_DURATION: float = ROUND_DURATION - GATE_PHASE_DURATION

const LANE_COUNT: int = 3
const LANE_WIDTH: float = 340.0
const SHOULDER_WIDTH: float = 40.0
const ROAD_INNER_HEIGHT: float = 720.0
const ROAD_BORDER_PAD: float = 20.0
const ARENA_WIDTH: float = float(LANE_COUNT) * LANE_WIDTH + 2.0 * SHOULDER_WIDTH

const PLAYER_RADIUS: float = 36.0
const PLAYER_SPEED: float = 430.0
const BASE_SQUAD_SIZE: int = 1
const MAX_SQUAD_SIZE: int = 30
const RECRUIT_MIN: int = 2
const RECRUIT_MAX: int = 6
const BASE_FIRE_RATE: float = 5.0
const WEAPON_TIER_BONUS: float = 2.6
const BULLET_SPEED: float = 940.0
const BULLET_RADIUS: float = 8.0
const SCROLL_SPEED: float = 135.0
const WAVE_INTERVAL: float = 3.3
const GATE_WIDTH: float = 290.0
const GATE_HEIGHT: float = 68.0
const GATE_HP: float = 18.0
const BARREL_RADIUS: float = 38.0
const BOSS_WIDTH: float = 520.0
const BOSS_HEIGHT: float = 148.0
const BOSS_SWEEP_SPEED: float = 210.0
const BOSS_HIT_POINTS: int = 1
const WEAKSPOT_MULT: int = 2

var _road_rect: Rect2 = Rect2(450, 160, float(LANE_COUNT) * LANE_WIDTH, ROAD_INNER_HEIGHT)
var _elapsed: float = 0.0
var _scroll_offset: float = 0.0
var _wave_timer: float = 0.4
var _wave_num: int = 0
var _boss_active: bool = false
var _boss_pos: Vector2 = Vector2.ZERO
var _boss_dir: float = 1.0
var _boss_flash: float = 0.0

var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _bullets: Array[Dictionary] = [] # [{owner, pos, col, power}]
var _gates: Array[Dictionary] = [] # [{lane, pos, hp, max_hp, bonus, dmg_by_seat}]
var _barrels: Array[Dictionary] = [] # [{lane, pos, kind, hp, max_hp, dmg_by_seat}]

var _fx_layer: Node2D
var _shake_timer: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _bursts: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x618EC8
	_elapsed = 0.0
	_scroll_offset = 0.0
	_wave_timer = 0.35
	_wave_num = 0
	_boss_active = false
	_boss_dir = 1.0
	_boss_flash = 0.0
	_shake_timer = 0.0
	_shake_offset = Vector2.ZERO
	_seat_order.clear()
	_players.clear()
	_bullets.clear()
	_gates.clear()
	_barrels.clear()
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
	var rw: float = float(LANE_COUNT) * LANE_WIDTH
	var origin := Vector2(
		play.position.x + (play.size.x - rw) * 0.5,
		play.position.y + (play.size.y - ROAD_INNER_HEIGHT) * 0.5
	)
	_road_rect = Rect2(origin, Vector2(rw, ROAD_INNER_HEIGHT))
	_boss_pos = Vector2(_road_rect.get_center().x, _road_rect.position.y + 104.0)

	var n: int = maxi(MIN_PLAYERS, active_seats.size())
	var fire_y: float = _road_rect.end.y - 104.0
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var seat_idx: int = int(seat["seat_index"])
		_seat_order.append(seat_idx)
		var sx: float = _road_rect.position.x + rw * (float(i) + 0.5) / float(n)
		var spos := Vector2(sx, fire_y)
		var cid: String = str(seat.get("character_id", "bolt"))
		var col: Color = Palette.get_character(cid).color

		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96

		_players[seat_idx] = {
			"seat_index": seat_idx,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"color": col,
			"pos": spos,
			"squad": BASE_SQUAD_SIZE,
			"weapon_tier": 0,
			"fire_cd": rng.randf_range(0.0, 0.12),
			"boss_damage": 0,
			"bot_pref": rng.randf_range(-0.2, 0.2),
			"bot_jitter": rng.randf_range(-40.0, 40.0),
		}
		set_seat_score(seat_idx, BASE_SQUAD_SIZE)

	_sync_rigs()
	queue_redraw()
	_fx_layer.queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	_bullets.assign(_bullets.filter(func(b: Dictionary) -> bool: return int(b["owner"]) != seat_index))
	for target in _gates + _barrels:
		(target["dmg_by_seat"] as Dictionary).erase(seat_index)

func _on_minigame_start() -> void:
	_spawn_wave()


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_scroll_offset = fposmod(_scroll_offset + SCROLL_SPEED * delta, 84.0)
	_boss_flash = maxf(0.0, _boss_flash - delta * 4.0)
	_step_fx(delta)

	if not _boss_active and _elapsed >= GATE_PHASE_DURATION:
		_enter_boss_phase()

	if not _boss_active:
		_wave_timer -= delta
		if _wave_timer <= 0.0 and _elapsed < GATE_PHASE_DURATION - 2.2:
			_wave_timer = WAVE_INTERVAL
			_spawn_wave()
	else:
		_step_boss(delta)

	_step_players(delta)
	_step_gates_and_barrels(delta)
	_step_bullets(delta)
	_sync_rigs()

	queue_redraw()
	_fx_layer.queue_redraw()


func _on_minigame_time_up() -> void:
	var sort_keys: Dictionary = {}
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		sort_keys[seat_idx] = [float(p["boss_damage"]), float(p["squad"])]
	finish_with_sort_keys(sort_keys)


func _enter_boss_phase() -> void:
	_boss_active = true
	_gates.clear()
	_barrels.clear()
	_boss_pos = Vector2(_road_rect.get_center().x, _road_rect.position.y + 104.0)
	_shake_timer = 0.25
	_callouts.append({"pos": _boss_pos + Vector2(0.0, 60.0), "text": "BOSS ARRIVES!", "color": Palette.RED, "age": 0.0, "max_age": 1.3})
	for seat_idx in _seat_order:
		set_seat_score(seat_idx, 0)


func _spawn_wave() -> void:
	_wave_num += 1
	var barrel_lane: int = rng.randi_range(0, LANE_COUNT - 1)
	var is_weapon_barrel: bool = (_wave_num % 2 == 1) or rng.randf() < 0.6
	for lane in range(LANE_COUNT):
		var lx: float = _lane_center_x(lane)
		if lane == barrel_lane and _wave_num >= 2:
			_barrels.append({
				"lane": lane,
				"pos": Vector2(lx, _road_rect.position.y + 42.0),
				"kind": "WEAPON" if is_weapon_barrel else "HAZARD",
				"hp": 14.0 if is_weapon_barrel else 999.0,
				"max_hp": 14.0,
				"dmg_by_seat": {},
			})
		else:
			var bonus: int = rng.randi_range(RECRUIT_MIN, RECRUIT_MAX)
			var hp: float = GATE_HP + float(bonus) * 2.2
			_gates.append({
				"lane": lane,
				"pos": Vector2(lx, _road_rect.position.y + 44.0),
				"hp": hp,
				"max_hp": hp,
				"bonus": bonus,
				"dmg_by_seat": {},
			})


func _step_boss(delta: float) -> void:
	var min_x: float = _road_rect.position.x + BOSS_WIDTH * 0.5 + 16.0
	var max_x: float = _road_rect.end.x - BOSS_WIDTH * 0.5 - 16.0
	_boss_pos.x += _boss_dir * BOSS_SWEEP_SPEED * delta
	if _boss_pos.x >= max_x:
		_boss_pos.x = max_x
		_boss_dir = -1.0
	elif _boss_pos.x <= min_x:
		_boss_pos.x = min_x
		_boss_dir = 1.0


func _step_players(delta: float) -> void:
	var min_y: float = _road_rect.end.y - 160.0
	var max_y: float = _road_rect.end.y - 68.0
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		var move_vec: Vector2 = _read_move_input(p)
		var pos: Vector2 = (p["pos"] as Vector2) + move_vec.limit_length(1.0) * PLAYER_SPEED * delta
		pos.x = clampf(pos.x, _road_rect.position.x + PLAYER_RADIUS, _road_rect.end.x - PLAYER_RADIUS)
		pos.y = clampf(pos.y, min_y, max_y)
		p["pos"] = pos

		# Auto-fire upward scaled by weapon tier and squad size
		var rate: float = BASE_FIRE_RATE + float(p["weapon_tier"]) * WEAPON_TIER_BONUS
		p["fire_cd"] = float(p["fire_cd"]) - delta
		if float(p["fire_cd"]) <= 0.0:
			p["fire_cd"] = 1.0 / maxf(1.0, rate)
			var sq: int = int(p["squad"])
			var shots_n: int = clampi(1 + int(sq / 6), 1, 4)
			var per_shot_dmg: float = float(sq) / float(shots_n)
			for s_i in range(shots_n):
				var spread: float = (float(s_i) - float(shots_n - 1) * 0.5) * 18.0
				_bullets.append({
					"owner": seat_idx,
					"pos": pos + Vector2(spread, -48.0),
					"color": p["color"],
					"power": per_shot_dmg,
				})

	# Soft player-to-player separation so 8 seats remain clearly readable
	var min_sep: float = PLAYER_RADIUS * 1.65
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
				pos_a.x = clampf(pos_a.x, _road_rect.position.x + PLAYER_RADIUS, _road_rect.end.x - PLAYER_RADIUS)
				pos_a.y = clampf(pos_a.y, min_y, max_y)
				pos_b.x = clampf(pos_b.x, _road_rect.position.x + PLAYER_RADIUS, _road_rect.end.x - PLAYER_RADIUS)
				pos_b.y = clampf(pos_b.y, min_y, max_y)
				pa["pos"] = pos_a
				pb["pos"] = pos_b


func _read_move_input(p: Dictionary) -> Vector2:
	var seat_idx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return get_seat_move_vector(seat_idx)
	return bot_play(seat_idx, _bot_move(p))


func _bot_move(p: Dictionary) -> Vector2:
	var seat_idx: int = int(p["seat_index"])
	var pos: Vector2 = p["pos"]
	if _boss_active:
		var target_x: float = _boss_pos.x + float(p["bot_jitter"]) * 1.4 * sin(_elapsed * 2.2 + float(seat_idx))
		var dx: float = target_x - pos.x
		return Vector2(clampf(dx / 45.0, -1.0, 1.0), 0.0)

	# Avoid incoming hazard barrels in current lane first
	for b in _barrels:
		if str(b["kind"]) == "HAZARD" and absf((b["pos"] as Vector2).x - pos.x) < 110.0 and (b["pos"] as Vector2).y > _road_rect.end.y - 310.0:
			var safe_lane: int = (int(b["lane"]) + 1) % LANE_COUNT
			var sx: float = _lane_center_x(safe_lane) + float(p["bot_jitter"]) * 0.9
			return Vector2(clampf((sx - pos.x) / 60.0, -1.0, 1.0), 0.0)

	# Pick highest-value shootable gate or weapon barrel
	var best_x: float = pos.x
	var best_val: float = -99999.0
	for g in _gates:
		var gpos: Vector2 = g["pos"]
		if gpos.y > pos.y - 30.0:
			continue
		var val: float = float(g["bonus"]) * 90.0 - absf(gpos.x - pos.x) * 0.35 + gpos.y * 0.25 + float(p["bot_pref"]) * 80.0
		if val > best_val:
			best_val = val
			best_x = gpos.x + float(p["bot_jitter"]) * 1.1
	for b in _barrels:
		if str(b["kind"]) != "WEAPON":
			continue
		var bpos: Vector2 = b["pos"]
		if bpos.y > pos.y - 30.0:
			continue
		var val: float = 520.0 - absf(bpos.x - pos.x) * 0.35 + bpos.y * 0.25
		if val > best_val:
			best_val = val
			best_x = bpos.x + float(p["bot_jitter"]) * 1.1

	return Vector2(clampf((best_x - pos.x) / 48.0, -1.0, 1.0), 0.0)


func _step_gates_and_barrels(delta: float) -> void:
	var kept_gates: Array[Dictionary] = []
	for g in _gates:
		g["pos"] = (g["pos"] as Vector2) + Vector2(0.0, SCROLL_SPEED * delta)
		if (g["pos"] as Vector2).y < _road_rect.end.y + 40.0 and float(g["hp"]) > 0.0:
			kept_gates.append(g)
	_gates = kept_gates

	var kept_barrels: Array[Dictionary] = []
	for b in _barrels:
		b["pos"] = (b["pos"] as Vector2) + Vector2(0.0, SCROLL_SPEED * delta)
		var bpos: Vector2 = b["pos"]
		var consumed: bool = false
		if str(b["kind"]) == "HAZARD":
			for seat_idx in _seat_order:
				var p: Dictionary = _players[seat_idx]
				if bpos.distance_to(p["pos"]) <= BARREL_RADIUS + PLAYER_RADIUS:
					var old_sq: int = int(p["squad"])
					var new_sq: int = maxi(BASE_SQUAD_SIZE, old_sq - 3)
					p["squad"] = new_sq
					if not _boss_active:
						set_seat_score(seat_idx, new_sq)
					(p["rig"] as CharacterRig).trigger_squash(Vector2(1.26, 0.74))
					_bursts.append({"pos": bpos, "radius": 46.0, "age": 0.0, "max_age": 0.28, "color": Palette.RED})
					_callouts.append({"pos": bpos - Vector2(0.0, 20.0), "text": "-3!", "color": Palette.RED, "age": 0.0, "max_age": 0.8})
					consumed = true
					break
		if not consumed and bpos.y < _road_rect.end.y + 40.0 and float(b["hp"]) > 0.0:
			kept_barrels.append(b)
	_barrels = kept_barrels


func _step_bullets(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for bul in _bullets:
		var bpos: Vector2 = (bul["pos"] as Vector2) + Vector2(0.0, -BULLET_SPEED * delta)
		bul["pos"] = bpos
		if bpos.y < _road_rect.position.y - 10.0:
			continue
		var owner_idx: int = int(bul["owner"])
		var power: float = float(bul["power"])
		var hit: bool = false

		if _boss_active:
			var boss_rect := Rect2(_boss_pos - Vector2(BOSS_WIDTH * 0.5, BOSS_HEIGHT * 0.5), Vector2(BOSS_WIDTH, BOSS_HEIGHT))
			if boss_rect.has_point(bpos):
				hit = true
				_boss_flash = 1.0
				var is_weak: bool = absf(bpos.x - _boss_pos.x) <= 74.0
				var dmg_pts: int = maxi(1, int(round(power))) * (WEAKSPOT_MULT if is_weak else BOSS_HIT_POINTS)
				_players[owner_idx]["boss_damage"] = int(_players[owner_idx]["boss_damage"]) + dmg_pts
				set_seat_score(owner_idx, int(_players[owner_idx]["boss_damage"]))
				if is_weak:
					_bursts.append({"pos": bpos, "radius": 20.0, "age": 0.0, "max_age": 0.16, "color": Palette.MUSTARD})
		else:
			for g in _gates:
				if float(g["hp"]) <= 0.0:
					continue
				var gr := Rect2((g["pos"] as Vector2) - Vector2(GATE_WIDTH * 0.5, GATE_HEIGHT * 0.5), Vector2(GATE_WIDTH, GATE_HEIGHT))
				if gr.has_point(bpos):
					hit = true
					g["hp"] = float(g["hp"]) - power
					var dmap: Dictionary = g["dmg_by_seat"]
					dmap[owner_idx] = float(dmap.get(owner_idx, 0.0)) + power
					if float(g["hp"]) <= 0.0:
						var winner: int = _top_damager(dmap, owner_idx)
						var new_sq: int = mini(MAX_SQUAD_SIZE, int(_players[winner]["squad"]) + int(g["bonus"]))
						_players[winner]["squad"] = new_sq
						set_seat_score(winner, new_sq)
						(_players[winner]["rig"] as CharacterRig).trigger_squash(Vector2(0.84, 1.24))
						_bursts.append({"pos": g["pos"], "radius": 58.0, "age": 0.0, "max_age": 0.30, "color": Palette.DARK_TEAL})
						_callouts.append({"pos": g["pos"], "text": "P%d +%d!" % [winner + 1, int(g["bonus"])], "color": Palette.DARK_TEAL, "age": 0.0, "max_age": 0.95})
					break
			if not hit:
				for b in _barrels:
					if str(b["kind"]) != "WEAPON" or float(b["hp"]) <= 0.0:
						continue
					if bpos.distance_to(b["pos"]) <= BARREL_RADIUS + BULLET_RADIUS:
						hit = true
						b["hp"] = float(b["hp"]) - power
						var dmap: Dictionary = b["dmg_by_seat"]
						dmap[owner_idx] = float(dmap.get(owner_idx, 0.0)) + power
						if float(b["hp"]) <= 0.0:
							var winner: int = _top_damager(dmap, owner_idx)
							_players[winner]["weapon_tier"] = mini(3, int(_players[winner]["weapon_tier"]) + 1)
							(_players[winner]["rig"] as CharacterRig).trigger_squash(Vector2(0.84, 1.24))
							_bursts.append({"pos": b["pos"], "radius": 52.0, "age": 0.0, "max_age": 0.30, "color": Palette.MUSTARD})
							_callouts.append({"pos": b["pos"], "text": "P%d 2X RATE!" % (winner + 1), "color": Palette.MUSTARD, "age": 0.0, "max_age": 1.0})
						break

		if not hit:
			kept.append(bul)
	_bullets = kept


func _top_damager(dmap: Dictionary, fallback: int) -> int:
	var best_seat: int = fallback
	var best_dmg: float = -1.0
	for s in dmap.keys():
		var v: float = float(dmap[s])
		if v > best_dmg:
			best_dmg = v
			best_seat = int(s)
	return best_seat


func _lane_center_x(lane: int) -> float:
	return _road_rect.position.x + (float(lane) + 0.5) * LANE_WIDTH


func _step_fx(delta: float) -> void:
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var mag: float = 6.0 * (_shake_timer / 0.25)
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
		var pos: Vector2 = (p["pos"] as Vector2) + _shake_offset
		rig.position = pos
		rig.z_index = ArenaController.character_z(pos.y)


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var font: Font = Palette.get_display_font()
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var road := Rect2(_road_rect.position + _shake_offset, _road_rect.size)
	var shoulder_l := Rect2(Vector2(road.position.x - SHOULDER_WIDTH, road.position.y), Vector2(SHOULDER_WIDTH, road.size.y))
	var shoulder_r := Rect2(Vector2(road.end.x, road.position.y), Vector2(SHOULDER_WIDTH, road.size.y))
	draw_rect(shoulder_l, Palette.DARK_TEAL, true)
	draw_rect(shoulder_r, Palette.DARK_TEAL, true)
	draw_rect(road, Palette.PAPER, true)

	# Scrolling lane dashes
	for l in range(1, LANE_COUNT):
		var lx: float = road.position.x + float(l) * LANE_WIDTH
		var y: float = road.position.y - 84.0 + _scroll_offset
		while y < road.end.y:
			var y0: float = maxf(y, road.position.y)
			var y1: float = minf(y + 42.0, road.end.y)
			if y1 > y0:
				draw_line(Vector2(lx, y0), Vector2(lx, y1), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.28), 5.0)
			y += 84.0

	# Squad Gates
	for g in _gates:
		var gp: Vector2 = (g["pos"] as Vector2) + _shake_offset
		var gr := Rect2(gp - Vector2(GATE_WIDTH * 0.5, GATE_HEIGHT * 0.5), Vector2(GATE_WIDTH, GATE_HEIGHT))
		var frac: float = clampf(float(g["hp"]) / maxf(1.0, float(g["max_hp"])), 0.0, 1.0)
		draw_rect(gr, Palette.DARK_TEAL, true)
		draw_rect(Rect2(gr.position, Vector2(gr.size.x * frac, 12.0)), Palette.MUSTARD, true)
		draw_rect(gr, Palette.NAVY, false, 4.0)
		var lead_idx: int = _top_damager(g["dmg_by_seat"], -1)
		var lead_txt: String = "  (P%d)" % (lead_idx + 1) if lead_idx >= 0 else ""
		draw_string(font, Vector2(gr.position.x, gr.position.y + 48.0), "+%d SQUAD%s" % [int(g["bonus"]), lead_txt], HORIZONTAL_ALIGNMENT_CENTER, gr.size.x, 30, Palette.PAPER)

	# Barrels
	for b in _barrels:
		var bp: Vector2 = (b["pos"] as Vector2) + _shake_offset
		var is_w: bool = str(b["kind"]) == "WEAPON"
		draw_circle(bp, BARREL_RADIUS, Palette.MUSTARD if is_w else Palette.RED)
		draw_arc(bp, BARREL_RADIUS, 0.0, TAU, 20, Palette.NAVY, 4.0)
		draw_string(font, Vector2(bp.x - 36.0, bp.y + 9.0), "2X" if is_w else "-3", HORIZONTAL_ALIGNMENT_CENTER, 72.0, 30, Palette.NAVY if is_w else Palette.PAPER)

	# Pizza Truck Boss
	if _boss_active:
		var bp: Vector2 = _boss_pos + _shake_offset
		var br := Rect2(bp - Vector2(BOSS_WIDTH * 0.5, BOSS_HEIGHT * 0.5), Vector2(BOSS_WIDTH, BOSS_HEIGHT))
		var bcol: Color = Palette.PAPER.lerp(Palette.RED, 1.0 - _boss_flash * 0.45)
		draw_rect(br, bcol, true)
		draw_rect(br, Palette.NAVY, false, 6.0)
		# Center glowing 2X weakspot hatch
		var wr := Rect2(bp - Vector2(74.0, 44.0), Vector2(148.0, 88.0))
		draw_rect(wr, Palette.MUSTARD, true)
		draw_rect(wr, Palette.NAVY, false, 4.0)
		draw_string(font, Vector2(wr.position.x, wr.position.y + 56.0), "2X HIT!", HORIZONTAL_ALIGNMENT_CENTER, wr.size.x, 34, Palette.NAVY)
		draw_string(font, Vector2(br.position.x, br.position.y + 34.0), "PIZZA BOSS", HORIZONTAL_ALIGNMENT_LEFT, 180.0, 26, Palette.PAPER)

	# Auto-fire bullets
	for bul in _bullets:
		var p: Vector2 = (bul["pos"] as Vector2) + _shake_offset
		draw_circle(p, BULLET_RADIUS, bul["color"])
		draw_arc(p, BULLET_RADIUS, 0.0, TAU, 10, Palette.NAVY, 2.0)

	# Outer road frame + phase header badge
	var outer := Rect2(Vector2(road.position.x - SHOULDER_WIDTH, road.position.y), Vector2(road.size.x + SHOULDER_WIDTH * 2.0, road.size.y))
	draw_rect(outer, Palette.NAVY, false, 5.0)
	var badge := Rect2(Vector2(outer.position.x - 210.0, outer.position.y + 12.0), Vector2(190.0, 52.0))
	draw_rect(badge, Palette.RED if _boss_active else Palette.DARK_TEAL, true)
	draw_rect(badge, Palette.NAVY, false, 3.5)
	draw_string(font, Vector2(badge.position.x, badge.position.y + 36.0), "BOSS FIGHT!" if _boss_active else "GATE RUSH", HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 28, Palette.PAPER)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	# Large squad count pill next to each player so 8p reads cleanly
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		var pos: Vector2 = (p["pos"] as Vector2) + _shake_offset
		var sq_box := Rect2(pos + Vector2(-34.0, 44.0), Vector2(68.0, 30.0))
		_fx_layer.draw_rect(sq_box, Palette.MUSTARD, true)
		_fx_layer.draw_rect(sq_box, Palette.NAVY, false, 2.5)
		_fx_layer.draw_string(font, Vector2(sq_box.position.x, sq_box.position.y + 23.0), "x%d" % int(p["squad"]), HORIZONTAL_ALIGNMENT_CENTER, sq_box.size.x, 24, Palette.NAVY)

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
		_fx_layer.draw_string(font, pos - Vector2(90.0, 0.0), str(c["text"]), HORIZONTAL_ALIGNMENT_CENTER, 180.0, 32, col)
