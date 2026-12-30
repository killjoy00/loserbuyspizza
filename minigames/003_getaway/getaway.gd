extends MinigameBase
class_name MinigameGetaway
## #3 Getaway!
## Spec: docs/games/003_getaway.md
## One vs. the rest maze chase. Only the thief scores by running through lit doors.
## Tag the thief to steal the loot bag and get 2s of wall-phasing escape.

enum RoleState {
	THIEF,
	THIEF_PHASE,
	CHASER,
	CHASER_STUNNED,
}

const MIN_PLAYERS: int = 3
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 75.0
const FINAL_ESCALATION_SEC: float = 15.0
const CHASE_PHASE_DURATION: float = ROUND_DURATION - FINAL_ESCALATION_SEC

const MAZE_COLS: int = 9
const MAZE_ROWS: int = 5
const TILE_SIZE: float = 148.0
const WALL_BORDER: float = 24.0
const ARENA_WIDTH: float = float(MAZE_COLS) * TILE_SIZE + 2.0 * WALL_BORDER
const ARENA_HEIGHT: float = float(MAZE_ROWS) * TILE_SIZE + 2.0 * WALL_BORDER

const PLAYER_RADIUS: float = 40.0
const TAG_RADIUS: float = PLAYER_RADIUS * 1.75
const THIEF_SPEED: float = 340.0
const THIEF_STALL_MIN_SPEED: float = 265.0
const THIEF_STALL_WINDOW_SEC: float = 9.0
const THIEF_PHASE_SPEED: float = THIEF_SPEED * 1.15
const CHASER_SPEED_BASE: float = 322.0
const CHASER_SPEED_STEP_PER_PLAYER: float = -6.0
const FINAL_THIEF_SPEED_MULT: float = 1.08

const PHASE_ESCAPE_DURATION: float = 2.0
const PHASE_EXIT_GRACE_SEC: float = 0.4
const STUN_AFTER_TAG_DURATION: float = 0.65

const DOOR_POINTS: int = 1
const DOOR_RADIUS: float = 46.0
const DOOR_TIMEOUT_SEC: float = 6.0
const LIT_DOOR_COUNT: int = 2
const FINAL_LIT_DOOR_COUNT: int = 3
const DOOR_MIN_START_DIST: float = 320.0
const DOOR_MIN_RELOCATE_DIST: float = 420.0
const DOOR_PULSE_HZ: float = 2.0

const VENT_RADIUS: float = 42.0
const VENT_COOLDOWN: float = 3.0
const INITIAL_CHASE_MIN_DIST: float = 360.0
const THIEF_DISCONNECT_TIMEOUT: float = 4.0
const BOT_REPATH_INTERVAL: float = 0.25
const BOT_FLANK_SPREAD_TILES: int = 2

const MAZE_LAYOUT: Array[String] = [
	".........",
	".##.#.##.",
	".........",
	".##.#.##.",
	".........",
]

# Fixed symmetrical perimeter vent pairs: (left <-> right) and (top <-> bottom)
const VENT_PAIRS: Array = [
	[Vector2i(0, 2), Vector2i(8, 2)],
	[Vector2i(4, 0), Vector2i(4, 4)],
]

var _maze := GridMaze.new()
var _elapsed: float = 0.0
var _chaser_speed: float = CHASER_SPEED_BASE
var _thief_seat: int = -1
var _thief_stall_timer: float = 0.0
var _thief_disconnect_timer: float = 0.0

var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _lit_doors: Array[Dictionary] = [] # [{cell: Vector2i, pos: Vector2, ttl: float}]
var _vent_cells: Dictionary = {} # Vector2i -> partner Vector2i

var _fx_layer: Node2D
var _shake_timer: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _bursts: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x0036EA7
	_elapsed = 0.0
	_thief_stall_timer = 0.0
	_thief_disconnect_timer = 0.0
	_shake_timer = 0.0
	_shake_offset = Vector2.ZERO
	_seat_order.clear()
	_players.clear()
	_lit_doors.clear()
	_vent_cells.clear()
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
	var total_w: float = float(MAZE_COLS) * TILE_SIZE
	var total_h: float = float(MAZE_ROWS) * TILE_SIZE
	var origin := Vector2(
		play.position.x + (play.size.x - total_w) * 0.5,
		play.position.y + (play.size.y - total_h) * 0.5
	)
	_maze.configure(MAZE_LAYOUT, TILE_SIZE, origin)

	for pair in VENT_PAIRS:
		var a: Vector2i = pair[0]
		var b: Vector2i = pair[1]
		_vent_cells[a] = b
		_vent_cells[b] = a

	var count: int = maxi(MIN_PLAYERS, active_seats.size())
	_chaser_speed = CHASER_SPEED_BASE + float(count - MIN_PLAYERS) * CHASER_SPEED_STEP_PER_PLAYER

	for seat in active_seats:
		_seat_order.append(int(seat["seat_index"]))

	_thief_seat = _seat_order[rng.randi_range(0, _seat_order.size() - 1)]

	var center_cell := Vector2i(4, 2)
	var chaser_spawns: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(8, 0), Vector2i(0, 4), Vector2i(8, 4),
		Vector2i(2, 0), Vector2i(6, 0), Vector2i(2, 4), Vector2i(6, 4),
	]
	var chaser_i: int = 0

	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var seat_idx: int = int(seat["seat_index"])
		var is_thief: bool = seat_idx == _thief_seat
		var spawn_cell: Vector2i = center_cell if is_thief else chaser_spawns[chaser_i % chaser_spawns.size()]
		if not is_thief:
			chaser_i += 1
		var spawn_pos: Vector2 = _maze.tile_center(spawn_cell)

		var rig: CharacterRig = spawn_character_rig(seat, spawn_pos)
		rig.visual_scale = 0.96

		_players[seat_idx] = {
			"seat_index": seat_idx,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"role": RoleState.THIEF if is_thief else RoleState.CHASER,
			"pos": spawn_pos,
			"vel": Vector2.ZERO,
			"state_timer": 0.0,
			"exit_grace": 0.0,
			"vent_cd": 0.0,
			"thief_sec": 0.0,
			"bot_repath": 0.0,
			"bot_target_pos": spawn_pos,
			"flanker": (i % 2) == 1,
		}

	for _d in range(LIT_DOOR_COUNT):
		_spawn_lit_door(_maze.tile_center(center_cell), DOOR_MIN_START_DIST)

	_sync_rigs()
	queue_redraw()
	_fx_layer.queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	if seat_index == _thief_seat:
		_pass_bag()

func _on_minigame_start() -> void:
	for seat_idx in _seat_order:
		(_players[seat_idx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_step_fx(delta)

	var in_final: bool = _elapsed >= CHASE_PHASE_DURATION
	var desired_doors: int = FINAL_LIT_DOOR_COUNT if in_final else LIT_DOOR_COUNT
	while _lit_doors.size() < desired_doors:
		var ref_pos: Vector2 = _players[_thief_seat]["pos"] if _players.has(_thief_seat) else _maze.tile_center(Vector2i(4, 2))
		_spawn_lit_door(ref_pos, DOOR_MIN_START_DIST)

	_step_doors(delta)
	_step_players(delta, in_final)
	_check_thief_doors_and_vents()
	_check_tags()
	_check_thief_disconnect(delta)
	_sync_rigs()

	queue_redraw()
	_fx_layer.queue_redraw()


func _on_minigame_time_up() -> void:
	var sort_keys: Dictionary = {}
	for seat_idx in _seat_order:
		sort_keys[seat_idx] = [
			float(scores.get(seat_idx, 0)),
			float(_players[seat_idx]["thief_sec"]),
		]
	finish_with_sort_keys(sort_keys)


func _step_doors(delta: float) -> void:
	for i in range(_lit_doors.size()):
		var d: Dictionary = _lit_doors[i]
		d["ttl"] = float(d["ttl"]) - delta
		if float(d["ttl"]) <= 0.0:
			var old_pos: Vector2 = d["pos"]
			_lit_doors[i] = _make_lit_door(old_pos, DOOR_MIN_RELOCATE_DIST)


func _step_players(delta: float, in_final: bool) -> void:
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		p["vent_cd"] = maxf(0.0, float(p["vent_cd"]) - delta)
		p["exit_grace"] = maxf(0.0, float(p["exit_grace"]) - delta)

		var role: int = int(p["role"])
		if role == RoleState.THIEF or role == RoleState.THIEF_PHASE:
			p["thief_sec"] = float(p["thief_sec"]) + delta
			if role == RoleState.THIEF:
				_thief_stall_timer += delta

		if role == RoleState.THIEF_PHASE:
			p["state_timer"] = float(p["state_timer"]) - delta
			if float(p["state_timer"]) <= 0.0:
				p["role"] = RoleState.THIEF
				p["exit_grace"] = PHASE_EXIT_GRACE_SEC
				# Single consistent phase-exit rule: if overlapping a wall, snap to nearest open corridor center
				var cur_cell: Vector2i = _maze.world_to_tile(p["pos"])
				if _maze.is_wall(cur_cell):
					p["pos"] = _maze.nearest_open_center(p["pos"])
				else:
					p["pos"] = _maze.move_circle(p["pos"], Vector2.ZERO, PLAYER_RADIUS, false)
				role = RoleState.THIEF
		elif role == RoleState.CHASER_STUNNED:
			p["state_timer"] = float(p["state_timer"]) - delta
			if float(p["state_timer"]) <= 0.0:
				p["role"] = RoleState.CHASER
				(p["rig"] as CharacterRig).set_pose("idle")
				role = RoleState.CHASER

		if role == RoleState.CHASER_STUNNED:
			p["vel"] = Vector2.ZERO
			continue

		var move_vec: Vector2 = _read_move_vector(p, delta)
		var speed: float = _chaser_speed
		if role == RoleState.THIEF_PHASE:
			speed = THIEF_PHASE_SPEED
		elif role == RoleState.THIEF:
			var stall_t: float = clampf(_thief_stall_timer / THIEF_STALL_WINDOW_SEC, 0.0, 1.0)
			speed = lerpf(THIEF_SPEED, THIEF_STALL_MIN_SPEED, stall_t)
			if in_final:
				speed *= FINAL_THIEF_SPEED_MULT

		var vel: Vector2 = move_vec.limit_length(1.0) * speed
		p["vel"] = vel
		var ignore_walls: bool = role == RoleState.THIEF_PHASE
		p["pos"] = _maze.move_circle(p["pos"], vel * delta, PLAYER_RADIUS, ignore_walls)


func _read_move_vector(p: Dictionary, delta: float) -> Vector2:
	var seat_idx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return get_seat_move_vector(seat_idx)

	p["bot_repath"] = float(p["bot_repath"]) - delta
	if float(p["bot_repath"]) <= 0.0:
		p["bot_repath"] = BOT_REPATH_INTERVAL
		p["bot_target_pos"] = _compute_bot_target(p)

	var diff: Vector2 = (p["bot_target_pos"] as Vector2) - (p["pos"] as Vector2)
	return bot_play(seat_idx, Vector2.ZERO if diff.length() < 10.0 else diff.normalized())


func _compute_bot_target(p: Dictionary) -> Vector2:
	var role: int = int(p["role"])
	var my_pos: Vector2 = p["pos"]
	var my_cell: Vector2i = _maze.world_to_tile(my_pos)

	if role == RoleState.THIEF_PHASE:
		# Move straight across walls toward the open cell farthest from chaser centroid
		var centroid := Vector2.ZERO
		var n_c: int = 0
		for sidx in _seat_order:
			if sidx != int(p["seat_index"]):
				centroid += _players[sidx]["pos"] as Vector2
				n_c += 1
		if n_c > 0:
			centroid /= float(n_c)
		var best_pt: Vector2 = my_pos
		var best_d: float = -1.0
		for cell in _maze.open_cells():
			var cpos: Vector2 = _maze.tile_center(cell)
			var d: float = cpos.distance_to(centroid)
			if d > best_d:
				best_d = d
				best_pt = cpos
		return best_pt

	if role == RoleState.THIEF:
		# Check nearest chaser distance
		var min_chaser_d: float = 99999.0
		for sidx in _seat_order:
			if sidx != int(p["seat_index"]):
				min_chaser_d = minf(min_chaser_d, my_pos.distance_to(_players[sidx]["pos"]))

		# Use a nearby vent if chasers close in
		if float(p["vent_cd"]) <= 0.0 and min_chaser_d < INITIAL_CHASE_MIN_DIST * 0.72:
			var best_vent := Vector2i(-1, -1)
			var best_vd: float = 99999.0
			for vcell in _vent_cells.keys():
				var vd: float = my_pos.distance_to(_maze.tile_center(vcell))
				if vd < best_vd and vd < 260.0:
					best_vd = vd
					best_vent = vcell
			if best_vent.x >= 0:
				return _maze.tile_center(_maze.bfs_next_step(my_cell, best_vent))

		# Otherwise head to the safest Lit Door
		var best_door_cell: Vector2i = my_cell
		var best_score: float = -999999.0
		for d in _lit_doors:
			var dpos: Vector2 = d["pos"]
			var dcell: Vector2i = d["cell"]
			var chaser_clear: float = 99999.0
			for sidx in _seat_order:
				if sidx != int(p["seat_index"]):
					chaser_clear = minf(chaser_clear, dpos.distance_to(_players[sidx]["pos"]))
			var score: float = chaser_clear * 0.85 - my_pos.distance_to(dpos)
			if score > best_score:
				best_score = score
				best_door_cell = dcell
		return _maze.tile_center(_maze.bfs_next_step(my_cell, best_door_cell))

	# CHASER bot
	var thief: Dictionary = _players[_thief_seat]
	var thief_pos: Vector2 = thief["pos"]
	var target_cell: Vector2i = _maze.world_to_tile(thief_pos)
	if bool(p["flanker"]):
		var tvel: Vector2 = thief["vel"]
		if tvel.length() > 20.0:
			var lead_pos: Vector2 = thief_pos + tvel.normalized() * (TILE_SIZE * float(BOT_FLANK_SPREAD_TILES))
			var cand_cell: Vector2i = _maze.world_to_tile(lead_pos)
			if not _maze.is_wall(cand_cell):
				target_cell = cand_cell
	var next_cell: Vector2i = _maze.bfs_next_step(my_cell, target_cell)
	return _maze.tile_center(next_cell)


func _check_thief_doors_and_vents() -> void:
	if not _players.has(_thief_seat):
		return
	var thief: Dictionary = _players[_thief_seat]
	if int(thief["role"]) != RoleState.THIEF:
		return
	var tpos: Vector2 = thief["pos"]

	# Score Lit Doors (same-frame resolution awards doors BEFORE tags)
	for i in range(_lit_doors.size()):
		var d: Dictionary = _lit_doors[i]
		if tpos.distance_to(d["pos"]) <= DOOR_RADIUS + PLAYER_RADIUS * 0.55:
			add_seat_score(_thief_seat, DOOR_POINTS)
			_thief_stall_timer = 0.0
			(thief["rig"] as CharacterRig).trigger_squash(Vector2(0.84, 1.24))
			_bursts.append({
				"pos": d["pos"],
				"radius": 58.0,
				"age": 0.0,
				"max_age": 0.34,
				"color": Palette.MUSTARD,
			})
			_callouts.append({
				"pos": (d["pos"] as Vector2) - Vector2(0.0, 24.0),
				"text": "+%d" % DOOR_POINTS,
				"color": Palette.DARK_TEAL,
				"age": 0.0,
				"max_age": 0.85,
			})
			_lit_doors[i] = _make_lit_door(d["pos"], DOOR_MIN_RELOCATE_DIST)
			break

	# Thief-only Vent teleport
	if float(thief["vent_cd"]) <= 0.0:
		for vcell in _vent_cells.keys():
			var vpos: Vector2 = _maze.tile_center(vcell)
			if tpos.distance_to(vpos) <= VENT_RADIUS:
				var dest_cell: Vector2i = _vent_cells[vcell]
				var dest_pos: Vector2 = _maze.tile_center(dest_cell)
				thief["pos"] = dest_pos
				thief["vent_cd"] = VENT_COOLDOWN
				_bursts.append({"pos": vpos, "radius": 44.0, "age": 0.0, "max_age": 0.30, "color": Palette.NAVY})
				_bursts.append({"pos": dest_pos, "radius": 44.0, "age": 0.0, "max_age": 0.30, "color": Palette.MUSTARD})
				break


func _check_tags() -> void:
	if not _players.has(_thief_seat):
		return
	var thief: Dictionary = _players[_thief_seat]
	if int(thief["role"]) != RoleState.THIEF or float(thief["exit_grace"]) > 0.0:
		return

	var tpos: Vector2 = thief["pos"]
	var best_chaser: int = -1
	var best_dist: float = TAG_RADIUS
	for sidx in _seat_order:
		if sidx == _thief_seat:
			continue
		var c: Dictionary = _players[sidx]
		if int(c["role"]) != RoleState.CHASER:
			continue
		var d: float = tpos.distance_to(c["pos"])
		if d < best_dist:
			best_dist = d
			best_chaser = sidx
		elif is_equal_approx(d, best_dist) and best_chaser >= 0 and rng.randf() < 0.5:
			best_chaser = sidx

	if best_chaser >= 0:
		_transfer_thief(_thief_seat, best_chaser, "TAGGED!")


func _check_thief_disconnect(delta: float) -> void:
	if not _players.has(_thief_seat):
		return
	if is_seat_connected(_thief_seat):
		_thief_disconnect_timer = 0.0
		return
	_thief_disconnect_timer += delta
	if _thief_disconnect_timer < THIEF_DISCONNECT_TIMEOUT:
		return
	_pass_bag()


## The thief is gone: the nearest chaser who is still playing takes the bag.
func _pass_bag() -> void:
	_thief_disconnect_timer = 0.0
	var tpos: Vector2 = _players[_thief_seat]["pos"]
	var best_chaser: int = -1
	var best_d: float = 999999.0
	var anyone_here: bool = _seat_order.any(func(s: int) -> bool: return s != _thief_seat and is_seat_connected(s))
	for sidx in _seat_order:
		if sidx == _thief_seat or (anyone_here and not is_seat_connected(sidx)): # every pad out: one of them holds it until a pad is back
			continue
		var d: float = tpos.distance_to(_players[sidx]["pos"])
		if d < best_d:
			best_d = d
			best_chaser = sidx
	if best_chaser >= 0:
		_transfer_thief(_thief_seat, best_chaser, "BAG PASSED!")


func _transfer_thief(old_seat: int, new_seat: int, label_txt: String) -> void:
	var old_p: Dictionary = _players[old_seat]
	var new_p: Dictionary = _players[new_seat]
	old_p["role"] = RoleState.CHASER_STUNNED
	old_p["state_timer"] = STUN_AFTER_TAG_DURATION
	(old_p["rig"] as CharacterRig).set_pose("loss")

	new_p["role"] = RoleState.THIEF_PHASE
	new_p["state_timer"] = PHASE_ESCAPE_DURATION
	new_p["exit_grace"] = 0.0
	(new_p["rig"] as CharacterRig).set_pose("idle")
	(new_p["rig"] as CharacterRig).trigger_squash(Vector2(1.28, 0.76))

	_thief_seat = new_seat
	_thief_stall_timer = 0.0
	_thief_disconnect_timer = 0.0
	_shake_timer = 0.20
	_bursts.append({"pos": new_p["pos"], "radius": 68.0, "age": 0.0, "max_age": 0.34, "color": Palette.RED})
	_callouts.append({"pos": (new_p["pos"] as Vector2) - Vector2(0.0, 40.0), "text": label_txt, "color": Palette.RED, "age": 0.0, "max_age": 0.95})


func _spawn_lit_door(ref_pos: Vector2, min_dist: float) -> void:
	_lit_doors.append(_make_lit_door(ref_pos, min_dist))


func _make_lit_door(ref_pos: Vector2, min_dist: float) -> Dictionary:
	var candidates: Array[Vector2i] = []
	var fallback: Array[Vector2i] = []
	for cell in _maze.open_cells():
		if _vent_cells.has(cell):
			continue
		var occupied: bool = false
		for d in _lit_doors:
			if d["cell"] == cell:
				occupied = true
				break
		if occupied:
			continue
		fallback.append(cell)
		if _maze.tile_center(cell).distance_to(ref_pos) >= min_dist:
			candidates.append(cell)

	var pool: Array[Vector2i] = candidates if not candidates.is_empty() else fallback
	var chosen: Vector2i = pool[rng.randi_range(0, pool.size() - 1)] if not pool.is_empty() else Vector2i(4, 2)
	return {
		"cell": chosen,
		"pos": _maze.tile_center(chosen),
		"ttl": DOOR_TIMEOUT_SEC,
	}


func _step_fx(delta: float) -> void:
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var mag: float = 6.5 * (_shake_timer / 0.20)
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
		var wpos: Vector2 = (p["pos"] as Vector2) + _shake_offset
		rig.position = wpos
		var role: int = int(p["role"])
		if role == RoleState.THIEF_PHASE:
			rig.z_index = ArenaController.Z_AIRBORNE
			rig.modulate = Color(1.0, 1.0, 1.0, 0.80)
		else:
			rig.z_index = ArenaController.character_z(wpos.y)
			rig.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var mrect: Rect2 = _maze.maze_rect()
	var outer := Rect2(mrect.position - Vector2(WALL_BORDER, WALL_BORDER) + _shake_offset, mrect.size + Vector2(WALL_BORDER * 2.0, WALL_BORDER * 2.0))
	var inner := Rect2(mrect.position + _shake_offset, mrect.size)

	# Outer wall frame
	draw_rect(outer, Palette.DARK_TEAL, true)
	draw_rect(outer, Palette.NAVY, false, 5.0)
	draw_rect(inner, Palette.PAPER, true)

	# Subtle corridor grid seams
	var seam_col := Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.09)
	for c in range(1, MAZE_COLS):
		var x: float = inner.position.x + float(c) * TILE_SIZE
		draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), seam_col, 2.0)
	for r in range(1, MAZE_ROWS):
		var y: float = inner.position.y + float(r) * TILE_SIZE
		draw_line(Vector2(inner.position.x, y), Vector2(inner.end.x, y), seam_col, 2.0)

	# Interior low teal wall blocks
	for r in range(MAZE_ROWS):
		for c in range(MAZE_COLS):
			var cell := Vector2i(c, r)
			if not _maze.is_wall(cell):
				continue
			var wr: Rect2 = _maze.tile_rect(cell)
			wr.position += _shake_offset
			var pad_r: Rect2 = wr.grow(-6.0)
			draw_rect(Rect2(pad_r.position + Vector2(5.0, 5.0), pad_r.size), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.16), true)
			draw_rect(pad_r, Palette.LIGHT_TEAL, true)
			draw_rect(Rect2(pad_r.position, Vector2(pad_r.size.x, pad_r.size.y * 0.22)), Palette.DARK_TEAL, true)
			draw_rect(pad_r, Palette.NAVY, false, 4.0)

	# Thief-only paired vents
	var font: Font = Palette.get_display_font()
	var thief_vent_ready: bool = _players.has(_thief_seat) and float(_players[_thief_seat]["vent_cd"]) <= 0.0
	for vcell in _vent_cells.keys():
		var vpos: Vector2 = _maze.tile_center(vcell) + _shake_offset
		var vrect := Rect2(vpos - Vector2(36.0, 36.0), Vector2(72.0, 72.0))
		draw_rect(vrect, Palette.NAVY, true)
		var bar_col: Color = Palette.MUSTARD if thief_vent_ready else Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.35)
		for k in range(3):
			var ly: float = vrect.position.y + 18.0 + float(k) * 18.0
			draw_line(Vector2(vrect.position.x + 12.0, ly), Vector2(vrect.end.x - 12.0, ly), bar_col, 4.0)
		draw_rect(vrect, Palette.MUSTARD if thief_vent_ready else Palette.NAVY, false, 3.0)
		draw_string(font, Vector2(vrect.position.x, vrect.end.y + 18.0), "VENT", HORIZONTAL_ALIGNMENT_CENTER, vrect.size.x, 18, Palette.NAVY)

	# Lit Doors (with draining relocation arc)
	var in_final: bool = _elapsed >= CHASE_PHASE_DURATION
	var pulse_red: bool = in_final and sin(_elapsed * TAU * flash_hz(DOOR_PULSE_HZ)) >= 0.0
	for d in _lit_doors:
		var dpos: Vector2 = (d["pos"] as Vector2) + _shake_offset
		var d_col: Color = Palette.RED if pulse_red else Palette.MUSTARD
		draw_circle(dpos, DOOR_RADIUS, d_col)
		draw_arc(dpos, DOOR_RADIUS, 0.0, TAU, 28, Palette.NAVY, 4.5)
		var ttl_frac: float = clampf(float(d["ttl"]) / DOOR_TIMEOUT_SEC, 0.0, 1.0)
		draw_arc(dpos, DOOR_RADIUS + 8.0, -PI * 0.5, -PI * 0.5 + TAU * ttl_frac, 28, Palette.RED, 4.0)
		draw_string(font, Vector2(dpos.x - 40.0, dpos.y + 10.0), "DOOR", HORIZONTAL_ALIGNMENT_CENTER, 80.0, 26, Palette.PAPER if pulse_red else Palette.NAVY)

	# Floor role rings underneath players
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		var wpos: Vector2 = (p["pos"] as Vector2) + _shake_offset + Vector2(0.0, 38.0)
		var role: int = int(p["role"])
		if role == RoleState.THIEF or role == RoleState.THIEF_PHASE:
			var ring_col: Color = Palette.MUSTARD if role == RoleState.THIEF_PHASE else Palette.RED
			draw_arc(wpos, 48.0, 0.0, TAU, 28, ring_col, 6.0)
		else:
			draw_arc(wpos, 40.0, 0.0, TAU, 24, Color(Palette.DARK_TEAL.r, Palette.DARK_TEAL.g, Palette.DARK_TEAL.b, 0.55), 3.5)

	draw_rect(inner, Palette.NAVY, false, 4.0)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()

	# Draw THIEF crown & loot bag badge above the active thief
	if _players.has(_thief_seat):
		var tp: Dictionary = _players[_thief_seat]
		var wpos: Vector2 = (tp["pos"] as Vector2) + _shake_offset
		var is_phase: bool = int(tp["role"]) == RoleState.THIEF_PHASE
		var tag_txt: String = "PHASE!" if is_phase else "THIEF"
		var badge := Rect2(wpos + Vector2(-46.0, -138.0), Vector2(92.0, 26.0))
		_fx_layer.draw_rect(badge, Palette.MUSTARD if is_phase else Palette.RED, true)
		_fx_layer.draw_rect(badge, Palette.NAVY, false, 3.0)
		_fx_layer.draw_string(font, Vector2(badge.position.x, badge.position.y + 21.0), tag_txt, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 22, Palette.NAVY if is_phase else Palette.PAPER)
		# Mustard loot bag icon at hip
		_fx_layer.draw_circle(wpos + Vector2(36.0, 14.0), 16.0, Palette.MUSTARD)
		_fx_layer.draw_arc(wpos + Vector2(36.0, 14.0), 16.0, 0.0, TAU, 16, Palette.NAVY, 3.0)

	for b in _bursts:
		var t: float = clampf(float(b["age"]) / float(b["max_age"]), 0.0, 1.0)
		var col: Color = b["color"]
		col.a = 1.0 - t
		var r: float = lerpf(14.0, float(b["radius"]) * 1.4, t)
		_fx_layer.draw_arc(b["pos"], r, 0.0, TAU, 24, col, 5.5 * (1.0 - t))

	for c in _callouts:
		var t: float = clampf(float(c["age"]) / float(c["max_age"]), 0.0, 1.0)
		var col: Color = c["color"]
		col.a = 1.0 - smoothstep(0.6, 1.0, t)
		var pos: Vector2 = (c["pos"] as Vector2) + Vector2(0.0, -44.0 * t)
		_fx_layer.draw_string(font, pos - Vector2(80.0, 0.0), str(c["text"]), HORIZONTAL_ALIGNMENT_CENTER, 160.0, 34, col)
