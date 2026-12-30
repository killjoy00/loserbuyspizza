extends MinigameBase
class_name MinigameTrueColors
## #9 True Colors!
## Spec: docs/games/009_true_colors.md
## Side-view tower platformer. A light sweeps the screen switching matching patterned
## platforms off and on. Climb for summit flags; fall off and reset at the ground floor.

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 60.0
const FINAL_SPRINT_SEC: float = 15.0
const CLIMB_PHASE_DURATION: float = ROUND_DURATION - FINAL_SPRINT_SEC

const TOWER_INNER_WIDTH: float = 1520.0
const TOWER_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const TIER_COUNT: int = 4
const PLAT_WIDTH: float = 230.0
const PLAT_HEIGHT: float = 28.0

const PLAYER_HALF_W: float = 28.0
const PLAYER_HEIGHT: float = 96.0
const RUN_SPEED: float = 380.0
const GRAVITY: float = 1750.0
const JUMP_VELOCITY: float = -680.0
const MAX_JUMPS: int = 2

const SWEEP_INTERVAL: float = 3.6
const FINAL_SWEEP_INTERVAL: float = 2.5
const SWEEP_BAR_DURATION: float = 0.85
const FLAG_RADIUS: float = 42.0
const FLAG_POINTS: int = 1
const FINAL_FLAG_POINTS: int = 2
const FALL_RESET_Y: float = TOWER_INNER_HEIGHT + 20.0

const COLOR_RED: int = 0
const COLOR_TEAL: int = 1
const COLOR_MUSTARD: int = 2
const COLOR_NAMES: Array[String] = ["RED", "TEAL", "GOLD"]

var _tower_rect: Rect2 = Rect2(200, 160, TOWER_INNER_WIDTH, TOWER_INNER_HEIGHT)
var _elapsed: float = 0.0
var _active_color: int = COLOR_RED
var _next_color: int = COLOR_TEAL
var _sweep_timer: float = SWEEP_INTERVAL
var _sweeping: bool = false
var _sweep_x: float = 0.0

# [{rect: Rect2, color_id: int, tier: int, neutral: bool}]
var _platforms: Array[Dictionary] = []
var _flag_perches: Array[Vector2] = []
var _flag_perch_idx: int = 0
var _flag_pos: Vector2 = Vector2.ZERO

var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict

var _fx_layer: Node2D
var _bursts: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x009C010
	_elapsed = 0.0
	_active_color = rng.randi_range(0, 2)
	_next_color = (_active_color + 1) % 3
	_sweep_timer = SWEEP_INTERVAL
	_sweeping = false
	_seat_order.clear()
	_players.clear()
	_platforms.clear()
	_flag_perches.clear()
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
		play.position.x + (play.size.x - TOWER_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - TOWER_INNER_HEIGHT) * 0.5
	)
	_tower_rect = Rect2(origin, Vector2(TOWER_INNER_WIDTH, TOWER_INNER_HEIGHT))
	_sweep_x = _tower_rect.position.x

	# Neutral ground floor with two small side gaps so missed jumps reset cleanly
	var floor_y: float = _tower_rect.end.y - 34.0
	_platforms.append({"rect": Rect2(Vector2(_tower_rect.position.x + 120.0, floor_y), Vector2(TOWER_INNER_WIDTH - 240.0, 34.0)), "color_id": -1, "tier": 0, "neutral": true})

	# Four climbing tiers of color-coded patterned platforms (every tier has all 3 colors!)
	var tier_ys: Array[float] = [
		floor_y - 135.0,
		floor_y - 270.0,
		floor_y - 405.0,
		floor_y - 540.0,
	]
	var tier_xs: Array = [
		[0.14, 0.38, 0.62, 0.86],
		[0.24, 0.50, 0.76],
		[0.14, 0.38, 0.62, 0.86],
		[0.22, 0.50, 0.78],
	]
	var color_seq: int = 0
	for t_i in range(TIER_COUNT):
		var xs: Array = tier_xs[t_i]
		for x_frac in xs:
			var px: float = _tower_rect.position.x + TOWER_INNER_WIDTH * float(x_frac) - PLAT_WIDTH * 0.5
			var py: float = tier_ys[t_i]
			_platforms.append({
				"rect": Rect2(Vector2(px, py), Vector2(PLAT_WIDTH, PLAT_HEIGHT)),
				"color_id": color_seq % 3,
				"tier": t_i + 1,
				"neutral": false,
			})
			color_seq += 1

	# Three summit flag perches above the top tier
	for x_frac in [0.22, 0.50, 0.78]:
		_flag_perches.append(Vector2(_tower_rect.position.x + TOWER_INNER_WIDTH * float(x_frac), tier_ys[3] - 58.0))
	_flag_perch_idx = rng.randi_range(0, _flag_perches.size() - 1)
	_flag_pos = _flag_perches[_flag_perch_idx]

	var n: int = maxi(MIN_PLAYERS, active_seats.size())
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var sx: float = _tower_rect.position.x + 260.0 + (TOWER_INNER_WIDTH - 520.0) * (float(i) + 0.5) / float(n)
		var spos := Vector2(sx, floor_y - 54.0)
		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96

		_players[sidx] = {
			"seat_index": sidx,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"pos": spos,
			"vel": Vector2.ZERO,
			"jumps_left": MAX_JUMPS,
			"on_ground": true,
			"spawn_x": sx,
			"bot_jump_cd": 0.0,
		}

	_sync_rigs()
	queue_redraw()
	_fx_layer.queue_redraw()


func _on_minigame_start() -> void:
	for sidx in _seat_order:
		(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.14, 0.88))


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_step_fx(delta)

	var in_final: bool = _elapsed >= CLIMB_PHASE_DURATION
	_step_color_sweep(delta, in_final)
	_step_players(delta)
	_check_flag_captures(in_final)
	_sync_rigs()

	queue_redraw()
	_fx_layer.queue_redraw()


func _on_minigame_time_up() -> void:
	var sort_keys: Dictionary = {}
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var elev: float = _tower_rect.end.y - float((p["pos"] as Vector2).y)
		sort_keys[sidx] = [float(scores.get(sidx, 0)), elev]
	finish_with_sort_keys(sort_keys)


func _step_color_sweep(delta: float, in_final: bool) -> void:
	if _sweeping:
		_sweep_x += (TOWER_INNER_WIDTH / SWEEP_BAR_DURATION) * delta
		if _sweep_x >= _tower_rect.end.x:
			_sweeping = false
			_active_color = _next_color
			_next_color = (_active_color + rng.randi_range(1, 2)) % 3
			_sweep_timer = FINAL_SWEEP_INTERVAL if in_final else SWEEP_INTERVAL
	else:
		_sweep_timer -= delta
		if _sweep_timer <= 0.0:
			_sweeping = true
			_sweep_x = _tower_rect.position.x


func _is_platform_solid(plat: Dictionary) -> bool:
	if bool(plat["neutral"]):
		return true
	var r: Rect2 = plat["rect"]
	var hidden_color: int = _active_color
	if _sweeping and r.get_center().x <= _sweep_x:
		hidden_color = _next_color
	return int(plat["color_id"]) != hidden_color


func _step_players(delta: float) -> void:
	var floor_y: float = _tower_rect.end.y - 34.0
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		p["bot_jump_cd"] = maxf(0.0, float(p["bot_jump_cd"]) - delta)

		var inp: Dictionary = _read_player_input(p)
		var move_x: float = clampf(float(inp["mx"]), -1.0, 1.0)
		var want_jump: bool = bool(inp["jump"])

		var vel: Vector2 = p["vel"]
		vel.x = move_x * RUN_SPEED
		if want_jump and int(p["jumps_left"]) > 0:
			vel.y = JUMP_VELOCITY
			p["jumps_left"] = int(p["jumps_left"]) - 1
			p["on_ground"] = false
			(p["rig"] as CharacterRig).trigger_squash(Vector2(0.82, 1.24))

		vel.y = minf(980.0, vel.y + GRAVITY * delta)
		var pos: Vector2 = p["pos"]
		var prev_feet_y: float = pos.y + 54.0
		pos += vel * delta
		pos.x = clampf(pos.x, _tower_rect.position.x + PLAYER_HALF_W, _tower_rect.end.x - PLAYER_HALF_W)

		# One-way landing on solid platforms
		var landed: bool = false
		var new_feet_y: float = pos.y + 54.0
		if vel.y >= 0.0:
			for plat in _platforms:
				if not _is_platform_solid(plat):
					continue
				var r: Rect2 = plat["rect"]
				if pos.x + PLAYER_HALF_W > r.position.x and pos.x - PLAYER_HALF_W < r.end.x:
					if prev_feet_y <= r.position.y + 12.0 and new_feet_y >= r.position.y:
						pos.y = r.position.y - 54.0
						vel.y = 0.0
						p["jumps_left"] = MAX_JUMPS
						landed = true
						break
		p["on_ground"] = landed

		# Fall below tower -> clean reset onto bottom neutral floor
		if pos.y > _tower_rect.position.y + FALL_RESET_Y:
			pos = Vector2(float(p["spawn_x"]), floor_y - 54.0)
			vel = Vector2.ZERO
			p["jumps_left"] = MAX_JUMPS
			p["on_ground"] = true
			(p["rig"] as CharacterRig).trigger_squash(Vector2(1.24, 0.78))

		p["pos"] = pos
		p["vel"] = vel


func _read_player_input(p: Dictionary) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return {
			"mx": get_seat_move_vector(sidx).x,
			"jump": is_seat_just_pressed(sidx, "confirm"),
		}
	return bot_play(sidx, _compute_bot_input(p))


func _compute_bot_input(p: Dictionary) -> Dictionary:
	var pos: Vector2 = p["pos"]
	var vel: Vector2 = p["vel"]

	# If near top tier, sprint straight toward the active summit flag!
	if pos.y < _flag_pos.y + 150.0:
		var dx_f: float = _flag_pos.x - pos.x
		var want_j: bool = (pos.y > _flag_pos.y + 20.0 and float(p["bot_jump_cd"]) <= 0.0 and (bool(p["on_ground"]) or vel.y > 40.0))
		if want_j:
			p["bot_jump_cd"] = 0.34
		return {"mx": clampf(dx_f / 40.0, -1.0, 1.0), "jump": want_j}

	# Otherwise target the best solid platform one tier above us (avoiding _next_color when sweep is near)
	var avoid_next: bool = _sweeping or _sweep_timer < 1.1
	var best_pt: Vector2 = _flag_pos
	var best_val: float = -99999.0
	for plat in _platforms:
		if bool(plat["neutral"]) or not _is_platform_solid(plat):
			continue
		var r: Rect2 = plat["rect"]
		var py: float = r.position.y - 54.0
		if py < pos.y - 25.0 and py > pos.y - 210.0:
			var dist_x: float = absf(r.get_center().x - pos.x)
			var val: float = 360.0 - dist_x - absf(r.get_center().x - _flag_pos.x) * 0.25
			if avoid_next and int(plat["color_id"]) == _next_color:
				val -= 240.0
			if val > best_val:
				best_val = val
				best_pt = Vector2(r.get_center().x, py)

	var dx: float = best_pt.x - pos.x
	var jump_now: bool = false
	if float(p["bot_jump_cd"]) <= 0.0:
		if bool(p["on_ground"]) and absf(dx) < 230.0:
			jump_now = true
			p["bot_jump_cd"] = 0.36
		elif not bool(p["on_ground"]) and vel.y > 60.0 and int(p["jumps_left"]) > 0:
			jump_now = true
			p["bot_jump_cd"] = 0.36

	return {"mx": clampf(dx / 45.0, -1.0, 1.0), "jump": jump_now}


func _check_flag_captures(in_final: bool) -> void:
	var winners: Array[int] = []
	for sidx in _seat_order:
		var pos: Vector2 = _players[sidx]["pos"]
		if pos.distance_to(_flag_pos) <= FLAG_RADIUS + 34.0:
			winners.append(sidx)

	if winners.is_empty():
		return

	var pts: int = FINAL_FLAG_POINTS if in_final else FLAG_POINTS
	for sidx in winners:
		add_seat_score(sidx, pts)
		(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(0.84, 1.24))
		_callouts.append({"pos": _flag_pos - Vector2(0.0, 20.0), "text": "P%d +%d!" % [sidx + 1, pts], "color": Palette.DARK_TEAL, "age": 0.0, "max_age": 1.0})

	_bursts.append({"pos": _flag_pos, "radius": 62.0, "age": 0.0, "max_age": 0.34, "color": Palette.MUSTARD})
	_flag_perch_idx = (_flag_perch_idx + rng.randi_range(1, _flag_perches.size() - 1)) % _flag_perches.size()
	_flag_pos = _flag_perches[_flag_perch_idx]


func _color_for_id(cid: int) -> Color:
	match cid:
		COLOR_RED:
			return Palette.RED
		COLOR_TEAL:
			return Palette.DARK_TEAL
		_:
			return Palette.MUSTARD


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
		rig.z_index = ArenaController.character_z(pos.y)


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var font: Font = Palette.get_display_font()
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var outer: Rect2 = _tower_rect.grow(WALL_PAD)
	draw_rect(outer, Palette.NAVY, true)

	# Soft background light wash matching active (and sweeping next) color
	var cur_col: Color = _color_for_id(_active_color)
	var nxt_col: Color = _color_for_id(_next_color)
	if _sweeping:
		var left_w: float = clampf(_sweep_x - _tower_rect.position.x, 0.0, TOWER_INNER_WIDTH)
		draw_rect(Rect2(_tower_rect.position, Vector2(left_w, TOWER_INNER_HEIGHT)), Palette.PAPER.lerp(nxt_col, 0.16), true)
		draw_rect(Rect2(Vector2(_tower_rect.position.x + left_w, _tower_rect.position.y), Vector2(TOWER_INNER_WIDTH - left_w, TOWER_INNER_HEIGHT)), Palette.PAPER.lerp(cur_col, 0.16), true)
	else:
		draw_rect(_tower_rect, Palette.PAPER.lerp(cur_col, 0.16), true)

	# Draw platforms with distinct color + geometric pattern (stripes / dots / chevrons)
	for plat in _platforms:
		var r: Rect2 = plat["rect"]
		if bool(plat["neutral"]):
			draw_rect(r, Palette.NAVY, true)
			draw_rect(Rect2(r.position, Vector2(r.size.x, 6.0)), Palette.MUSTARD, true)
			continue
		var cid: int = int(plat["color_id"])
		var col: Color = _color_for_id(cid)
		if _is_platform_solid(plat):
			draw_rect(r, col, true)
			_draw_platform_pattern(r, cid)
			draw_rect(r, Palette.NAVY, false, 3.5)
		else:
			draw_rect(r, Color(col.r, col.g, col.b, 0.12), true)
			draw_rect(r, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.28), false, 2.0)

	# Vertical sweeping light bar
	if _sweeping:
		draw_line(Vector2(_sweep_x, _tower_rect.position.y), Vector2(_sweep_x, _tower_rect.end.y), nxt_col, 14.0)
		draw_line(Vector2(_sweep_x, _tower_rect.position.y), Vector2(_sweep_x, _tower_rect.end.y), Palette.PAPER, 4.0)

	# Active Summit Flag
	draw_line(_flag_pos + Vector2(0.0, 42.0), _flag_pos + Vector2(0.0, -34.0), Palette.NAVY, 6.0)
	var flag_pts := PackedVector2Array([
		_flag_pos + Vector2(2.0, -34.0),
		_flag_pos + Vector2(54.0, -16.0),
		_flag_pos + Vector2(2.0, 2.0),
	])
	draw_colored_polygon(flag_pts, Palette.RED if _elapsed >= CLIMB_PHASE_DURATION else Palette.MUSTARD)
	draw_polyline(PackedVector2Array([flag_pts[0], flag_pts[1], flag_pts[2], flag_pts[0]]), Palette.NAVY, 3.5)

	# Upper-left NEXT light color preview pill
	var hud := Rect2(Vector2(_tower_rect.position.x + 14.0, _tower_rect.position.y + 10.0), Vector2(210.0, 46.0))
	draw_rect(hud, nxt_col, true)
	draw_rect(hud, Palette.NAVY, false, 3.5)
	var hud_fg: Color = Palette.NAVY if _next_color == COLOR_MUSTARD else Palette.PAPER
	draw_string(font, Vector2(hud.position.x, hud.position.y + 33.0), "NEXT OUT: %s" % COLOR_NAMES[_next_color], HORIZONTAL_ALIGNMENT_CENTER, hud.size.x, 26, hud_fg)

	draw_rect(_tower_rect, Palette.NAVY, false, 4.0)


func _draw_platform_pattern(r: Rect2, cid: int) -> void:
	var ink := Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.55) if cid != COLOR_MUSTARD else Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.35)
	if cid == COLOR_RED:
		# Diagonal stripes
		var x: float = r.position.x + 16.0
		while x < r.end.x - 10.0:
			draw_line(Vector2(x, r.position.y + 4.0), Vector2(x - 10.0, r.end.y - 4.0), ink, 3.5)
			x += 24.0
	elif cid == COLOR_TEAL:
		# Polka dots
		var x: float = r.position.x + 22.0
		while x < r.end.x - 14.0:
			draw_circle(Vector2(x, r.get_center().y), 5.0, ink)
			x += 28.0
	else:
		# Chevrons
		var x: float = r.position.x + 20.0
		while x < r.end.x - 16.0:
			var cy: float = r.get_center().y
			draw_polyline(PackedVector2Array([Vector2(x - 8.0, cy + 5.0), Vector2(x, cy - 5.0), Vector2(x + 8.0, cy + 5.0)]), ink, 3.0)
			x += 28.0


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	for b in _bursts:
		var t: float = clampf(float(b["age"]) / float(b["max_age"]), 0.0, 1.0)
		var col: Color = b["color"]
		col.a = 1.0 - t
		_fx_layer.draw_arc(b["pos"], lerpf(14.0, float(b["radius"]) * 1.4, t), 0.0, TAU, 24, col, 5.0 * (1.0 - t))
	for c in _callouts:
		var t: float = clampf(float(c["age"]) / float(c["max_age"]), 0.0, 1.0)
		var col: Color = c["color"]
		col.a = 1.0 - smoothstep(0.6, 1.0, t)
		var pos: Vector2 = (c["pos"] as Vector2) + Vector2(0.0, -44.0 * t)
		_fx_layer.draw_string(font, pos - Vector2(85.0, 0.0), str(c["text"]), HORIZONTAL_ALIGNMENT_CENTER, 170.0, 34, col)
