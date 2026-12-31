extends MinigameBase
class_name MinigameFuseBox
## #4 Fuse Box!
## Spec: docs/games/004_fuse_box.md
## Drop electrical charges on a 9x5 wire-junction grid and rotate intersections (B)
## to bend pulsing blasts around corners into rivals.

enum PlayerState {
	ACTIVE,
	RESPAWNING,
}

# Bitmask ports: 1=UP, 2=RIGHT, 4=DOWN, 8=LEFT
const PORT_UP: int = 1
const PORT_RIGHT: int = 2
const PORT_DOWN: int = 4
const PORT_LEFT: int = 8

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 75.0
const FINAL_VOLTAGE_SEC: float = 20.0
const MAIN_PHASE_DURATION: float = ROUND_DURATION - FINAL_VOLTAGE_SEC

const GRID_COLS: int = 9
const GRID_ROWS: int = 5
const TILE_SIZE: float = 144.0
const WALL_PAD: float = 24.0

const PLAYER_RADIUS: float = 36.0
const PLAYER_SPEED: float = 360.0
const MAX_ACTIVE_CHARGES: int = 1
const CHARGE_RADIUS: float = 24.0
const FUSE_DURATION: float = 2.1
const FINAL_FUSE_DURATION: float = 1.6
const BLAST_ACTIVE_SEC: float = 0.38
const BLAST_RANGE: int = 4
const FINAL_BLAST_RANGE: int = 6
const ROTATE_COOLDOWN: float = 0.25
const WIRE_PULSE_HZ: float = 2.5
const RESPAWN_DURATION: float = 1.4
const SHIELD_DURATION: float = 1.3
const KO_POINTS: int = 1
const FINAL_KO_POINTS: int = 2

var _board_origin: Vector2 = Vector2.ZERO
var _board_rect: Rect2 = Rect2(312, 180, float(GRID_COLS) * TILE_SIZE, float(GRID_ROWS) * TILE_SIZE)
var _elapsed: float = 0.0

# _grid[row][col] = port bitmask (1=UP, 2=RIGHT, 4=DOWN, 8=LEFT)
var _grid: Array = []
var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _charges: Array[Dictionary] = [] # [{owner, cell, fuse, max_fuse, range_hops, color}]
var _blasts: Array[Dictionary] = [] # [{owner, cells: Dictionary, timer, ko_pts, hit_seats}]
var _preview_cells: Dictionary = {} # Vector2i -> true

var _fx_layer: Node2D
var _shake_timer: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _bursts: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x004F05E
	_elapsed = 0.0
	_shake_timer = 0.0
	_shake_offset = Vector2.ZERO
	_grid.clear()
	_seat_order.clear()
	_players.clear()
	_charges.clear()
	_blasts.clear()
	_preview_cells.clear()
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
	var bw: float = float(GRID_COLS) * TILE_SIZE
	var bh: float = float(GRID_ROWS) * TILE_SIZE
	_board_origin = Vector2(play.position.x + (play.size.x - bw) * 0.5, play.position.y + (play.size.y - bh) * 0.5)
	_board_rect = Rect2(_board_origin, Vector2(bw, bh))

	# Seeded mix of T, CORNER, STRAIGHT, and CROSS junctions so rotations bend paths dramatically!
	var shapes: Array[int] = [
		PORT_UP | PORT_RIGHT, # corner
		PORT_UP | PORT_RIGHT | PORT_DOWN, # T
		PORT_UP | PORT_DOWN, # straight
		PORT_UP | PORT_RIGHT | PORT_DOWN | PORT_LEFT, # cross
		PORT_UP | PORT_RIGHT | PORT_DOWN, # extra T weight for lively circuits
		PORT_UP | PORT_RIGHT, # extra corner weight
	]
	for r in range(GRID_ROWS):
		var row_arr: Array[int] = []
		for c in range(GRID_COLS):
			var mask: int = shapes[rng.randi_range(0, shapes.size() - 1)]
			var rots: int = rng.randi_range(0, 3)
			for _k in range(rots):
				mask = _rotate_mask_cw(mask)
			row_arr.append(mask)
		_grid.append(row_arr)

	var perimeter_cells: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(8, 0), Vector2i(0, 4), Vector2i(8, 4),
		Vector2i(4, 0), Vector2i(4, 4), Vector2i(0, 2), Vector2i(8, 2),
	]
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var cell: Vector2i = perimeter_cells[i % perimeter_cells.size()]
		var spos: Vector2 = _tile_center(cell)
		var cid: String = str(seat.get("character_id", "bolt"))
		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96

		_players[sidx] = {
			"seat_index": sidx,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"color": Palette.get_character(cid).color,
			"state": PlayerState.ACTIVE,
			"pos": spos,
			"rotate_cd": 0.0,
			"respawn_timer": 0.0,
			"shield": SHIELD_DURATION,
			"bot_rot_cd": 0.4,
		}

	_sync_rigs()
	queue_redraw()
	_fx_layer.queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	for theirs: Array[Dictionary] in [_charges, _blasts]:
		theirs.assign(theirs.filter(func(c: Dictionary) -> bool: return int(c["owner"]) != seat_index))


func _on_minigame_start() -> void:
	for sidx in _seat_order:
		(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_step_fx(delta)

	var in_hv: bool = _elapsed >= MAIN_PHASE_DURATION
	_recompute_preview_cells()
	_step_players(delta, in_hv)
	_step_charges(delta, in_hv)
	_step_blasts(delta)
	_recompute_preview_cells()
	_sync_rigs()

	queue_redraw()
	_fx_layer.queue_redraw()


func _on_minigame_time_up() -> void:
	finish_with_current_scores()


func _rotate_mask_cw(mask: int) -> int:
	var out: int = 0
	if (mask & PORT_UP) != 0:
		out |= PORT_RIGHT
	if (mask & PORT_RIGHT) != 0:
		out |= PORT_DOWN
	if (mask & PORT_DOWN) != 0:
		out |= PORT_LEFT
	if (mask & PORT_LEFT) != 0:
		out |= PORT_UP
	return out


func _connected_wire_cells(start_cell: Vector2i, max_hops: int) -> Dictionary:
	var visited: Dictionary = {start_cell: 0}
	var queue: Array[Vector2i] = [start_cell]
	var head: int = 0
	var dirs: Array = [
		[Vector2i(0, -1), PORT_UP, PORT_DOWN],
		[Vector2i(1, 0), PORT_RIGHT, PORT_LEFT],
		[Vector2i(0, 1), PORT_DOWN, PORT_UP],
		[Vector2i(-1, 0), PORT_LEFT, PORT_RIGHT],
	]
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var hops: int = int(visited[cur])
		if hops >= max_hops:
			continue
		var cur_mask: int = int((_grid[cur.y] as Array)[cur.x])
		for d in dirs:
			var step_v: Vector2i = d[0]
			var out_p: int = int(d[1])
			var in_p: int = int(d[2])
			if (cur_mask & out_p) == 0:
				continue
			var nxt: Vector2i = cur + step_v
			if nxt.x < 0 or nxt.x >= GRID_COLS or nxt.y < 0 or nxt.y >= GRID_ROWS:
				continue
			if visited.has(nxt):
				continue
			var nxt_mask: int = int((_grid[nxt.y] as Array)[nxt.x])
			if (nxt_mask & in_p) != 0:
				visited[nxt] = hops + 1
				queue.append(nxt)
	return visited


func _recompute_preview_cells() -> void:
	_preview_cells.clear()
	for ch in _charges:
		var cells: Dictionary = _connected_wire_cells(ch["cell"], int(ch["range_hops"]))
		for cell in cells.keys():
			_preview_cells[cell] = true


func _step_players(delta: float, in_hv: bool) -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		p["rotate_cd"] = maxf(0.0, float(p["rotate_cd"]) - delta)
		p["shield"] = maxf(0.0, float(p["shield"]) - delta)
		p["bot_rot_cd"] = maxf(0.0, float(p["bot_rot_cd"]) - delta)

		if int(p["state"]) == PlayerState.RESPAWNING:
			p["respawn_timer"] = float(p["respawn_timer"]) - delta
			if float(p["respawn_timer"]) <= 0.0:
				p["state"] = PlayerState.ACTIVE
				p["shield"] = SHIELD_DURATION
				p["pos"] = _safest_perimeter_spawn(sidx)
				var rig: CharacterRig = p["rig"]
				rig.visible = true
				rig.set_pose("idle")
				rig.trigger_squash(Vector2(0.84, 1.22))
			continue

		var inp: Dictionary = _read_player_input(p)
		var mv: Vector2 = inp["move"]
		var pos: Vector2 = (p["pos"] as Vector2) + mv.limit_length(1.0) * PLAYER_SPEED * delta
		pos.x = clampf(pos.x, _board_rect.position.x + PLAYER_RADIUS, _board_rect.end.x - PLAYER_RADIUS)
		pos.y = clampf(pos.y, _board_rect.position.y + PLAYER_RADIUS, _board_rect.end.y - PLAYER_RADIUS)
		p["pos"] = pos

		var my_cell: Vector2i = _world_to_cell(pos)
		if bool(inp["charge"]) and _active_charges_for(sidx) < MAX_ACTIVE_CHARGES and not _cell_has_charge(my_cell):
			_charges.append({
				"owner": sidx,
				"cell": my_cell,
				"fuse": FINAL_FUSE_DURATION if in_hv else FUSE_DURATION,
				"max_fuse": FINAL_FUSE_DURATION if in_hv else FUSE_DURATION,
				"range_hops": FINAL_BLAST_RANGE if in_hv else BLAST_RANGE,
				"color": p["color"],
			})
			(p["rig"] as CharacterRig).trigger_squash(Vector2(1.22, 0.80))

		if bool(inp["rotate"]) and float(p["rotate_cd"]) <= 0.0:
			p["rotate_cd"] = ROTATE_COOLDOWN
			(_grid[my_cell.y] as Array)[my_cell.x] = _rotate_mask_cw(int((_grid[my_cell.y] as Array)[my_cell.x]))
			_bursts.append({"pos": _tile_center(my_cell), "radius": 38.0, "age": 0.0, "max_age": 0.22, "color": Palette.MUSTARD})


func _read_player_input(p: Dictionary) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return {
			"move": get_seat_move_vector(sidx),
			"charge": is_seat_just_pressed(sidx, "confirm"),
			"rotate": is_seat_just_pressed(sidx, "cancel"),
		}
	return bot_play(sidx, _compute_bot_input(p))


func _compute_bot_input(p: Dictionary) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	var pos: Vector2 = p["pos"]
	var my_cell: Vector2i = _world_to_cell(pos)

	# Escape danger immediately if standing on a pulsing wire preview!
	if _preview_cells.has(my_cell):
		var best_safe := my_cell
		var best_d: float = 99999.0
		for r in range(GRID_ROWS):
			for c in range(GRID_COLS):
				var cell := Vector2i(c, r)
				if not _preview_cells.has(cell):
					var d: float = pos.distance_to(_tile_center(cell))
					if d < best_d:
						best_d = d
						best_safe = cell
		var to_s: Vector2 = _tile_center(best_safe) - pos
		var try_rot: bool = best_d > TILE_SIZE * 1.4 and float(p["bot_rot_cd"]) <= 0.0
		if try_rot:
			p["bot_rot_cd"] = 0.6
		return {"move": to_s.normalized() if to_s.length() > 6.0 else Vector2.ZERO, "charge": false, "rotate": try_rot}

	# Move toward nearest rival to plant a charge or rotate a junction
	var rival_pos := _board_rect.get_center()
	var best_rd: float = 99999.0
	for other_idx in _seat_order:
		if other_idx == sidx:
			continue
		var o: Dictionary = _players[other_idx]
		if int(o["state"]) != PlayerState.ACTIVE:
			continue
		var d: float = pos.distance_to(o["pos"])
		if d < best_rd:
			best_rd = d
			rival_pos = o["pos"]

	var plant: bool = best_rd < TILE_SIZE * 2.2 and _active_charges_for(sidx) < MAX_ACTIVE_CHARGES
	var rot: bool = false
	if not plant and float(p["bot_rot_cd"]) <= 0.0 and not _charges.is_empty() and rng.randf() < 0.04:
		rot = true
		p["bot_rot_cd"] = 0.75
	var to_r: Vector2 = rival_pos - pos
	return {"move": to_r.normalized() if to_r.length() > 28.0 else Vector2.ZERO, "charge": plant, "rotate": rot}


func _step_charges(delta: float, in_hv: bool) -> void:
	var detonating: Array[Dictionary] = []
	var kept: Array[Dictionary] = []
	for ch in _charges:
		ch["fuse"] = float(ch["fuse"]) - delta
		if float(ch["fuse"]) <= 0.0:
			detonating.append(ch)
		else:
			kept.append(ch)
	_charges = kept

	var ko_pts: int = FINAL_KO_POINTS if in_hv else KO_POINTS
	var idx: int = 0
	while idx < detonating.size():
		var ch: Dictionary = detonating[idx]
		idx += 1
		var cells: Dictionary = _connected_wire_cells(ch["cell"], int(ch["range_hops"]))
		_blasts.append({
			"owner": int(ch["owner"]),
			"cells": cells,
			"timer": BLAST_ACTIVE_SEC,
			"ko_pts": ko_pts,
			"hit_seats": {},
		})
		_shake_timer = 0.18
		_bursts.append({"pos": _tile_center(ch["cell"]), "radius": 72.0, "age": 0.0, "max_age": 0.34, "color": Palette.RED})

		# Chain-detonate any other charges sitting on this live blast path!
		var still_kept: Array[Dictionary] = []
		for other_ch in _charges:
			if cells.has(other_ch["cell"]):
				detonating.append(other_ch)
			else:
				still_kept.append(other_ch)
		_charges = still_kept


func _step_blasts(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for bl in _blasts:
		var owner_idx: int = int(bl["owner"])
		var cells: Dictionary = bl["cells"]
		var hit_map: Dictionary = bl["hit_seats"]
		var ko_pts: int = int(bl["ko_pts"])

		for sidx in _seat_order:
			if hit_map.has(sidx):
				continue
			var p: Dictionary = _players[sidx]
			if int(p["state"]) != PlayerState.ACTIVE or float(p["shield"]) > 0.0:
				continue
			var cell: Vector2i = _world_to_cell(p["pos"])
			if cells.has(cell):
				hit_map[sidx] = true
				p["state"] = PlayerState.RESPAWNING
				p["respawn_timer"] = RESPAWN_DURATION
				(p["rig"] as CharacterRig).visible = false
				_bursts.append({"pos": p["pos"], "radius": 58.0, "age": 0.0, "max_age": 0.30, "color": Palette.MUSTARD})
				if owner_idx != sidx and _players.has(owner_idx):
					add_seat_score(owner_idx, ko_pts)
					(_players[owner_idx]["rig"] as CharacterRig).trigger_squash(Vector2(0.84, 1.24))
					_callouts.append({"pos": (p["pos"] as Vector2) - Vector2(0.0, 34.0), "text": "P%d +%d!" % [owner_idx + 1, ko_pts], "color": Palette.RED, "age": 0.0, "max_age": 0.95})
				else:
					_callouts.append({"pos": (p["pos"] as Vector2) - Vector2(0.0, 34.0), "text": "ZAPPED!", "color": Palette.NAVY, "age": 0.0, "max_age": 0.85})

		bl["timer"] = float(bl["timer"]) - delta
		if float(bl["timer"]) > 0.0:
			kept.append(bl)
	_blasts = kept


func _active_charges_for(seat_idx: int) -> int:
	var n: int = 0
	for ch in _charges:
		if int(ch["owner"]) == seat_idx:
			n += 1
	return n


func _cell_has_charge(cell: Vector2i) -> bool:
	for ch in _charges:
		if ch["cell"] == cell:
			return true
	return false


## The edge tile farthest from live wires. Free tiles come first, and rivals' distance settles a tie.
func _safest_perimeter_spawn(for_seat: int) -> Vector2:
	var edge_cells: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(8, 0), Vector2i(0, 4), Vector2i(8, 4),
		Vector2i(4, 0), Vector2i(4, 4), Vector2i(0, 2), Vector2i(8, 2),
	]
	var danger: Array = _preview_cells.keys()
	for bl in _blasts:
		danger.append_array((bl["cells"] as Dictionary).keys())

	var best_pos: Vector2 = _tile_center(edge_cells[0])
	var best_rank: Array = []
	for cell in edge_cells:
		var pos: Vector2 = _tile_center(cell)
		var danger_d: float = INF
		for d in danger:
			danger_d = minf(danger_d, pos.distance_to(_tile_center(d)))
		var rival_d: float = INF
		for sidx in _seat_order:
			if sidx != for_seat and int(_players[sidx]["state"]) == PlayerState.ACTIVE:
				rival_d = minf(rival_d, pos.distance_to(_players[sidx]["pos"]))
		var is_free: bool = danger_d > 0.0 and rival_d > PLAYER_RADIUS * 2.0
		var rank: Array = [float(is_free), danger_d, rival_d]
		if best_rank.is_empty() or best_rank < rank:
			best_rank = rank
			best_pos = pos
	return best_pos


func _tile_center(cell: Vector2i) -> Vector2:
	return _board_origin + Vector2((float(cell.x) + 0.5) * TILE_SIZE, (float(cell.y) + 0.5) * TILE_SIZE)


func _world_to_cell(pos: Vector2) -> Vector2i:
	var local: Vector2 = pos - _board_origin
	return Vector2i(
		clampi(int(floor(local.x / TILE_SIZE)), 0, GRID_COLS - 1),
		clampi(int(floor(local.y / TILE_SIZE)), 0, GRID_ROWS - 1)
	)


func _step_fx(delta: float) -> void:
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var mag: float = 6.5 * (_shake_timer / 0.18)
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
		if int(p["state"]) == PlayerState.RESPAWNING:
			rig.visible = false
			continue
		rig.visible = true
		var pos: Vector2 = (p["pos"] as Vector2) + _shake_offset
		rig.position = pos
		rig.z_index = ArenaController.character_z(pos.y)
		rig.modulate = Color(1.0, 1.0, 1.0, 0.80) if float(p["shield"]) > 0.0 else Color.WHITE


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var font: Font = Palette.get_display_font()
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var inner := Rect2(_board_origin + _shake_offset, _board_rect.size)
	draw_rect(inner.grow(WALL_PAD), Palette.NAVY, true)
	draw_rect(inner, Palette.PAPER, true)

	# Collect active blasting cells for bright lightning render
	var blasting_cells: Dictionary = {}
	for bl in _blasts:
		for cell in (bl["cells"] as Dictionary).keys():
			blasting_cells[cell] = true

	var pulse_on: bool = sin(_elapsed * TAU * flash_hz(WIRE_PULSE_HZ)) >= 0.0
	var half: float = TILE_SIZE * 0.5

	for r in range(GRID_ROWS):
		for c in range(GRID_COLS):
			var cell := Vector2i(c, r)
			var ctr: Vector2 = _tile_center(cell) + _shake_offset
			var tr := Rect2(ctr - Vector2(half, half), Vector2(TILE_SIZE, TILE_SIZE))
			var is_blast: bool = blasting_cells.has(cell)
			var is_prev: bool = _preview_cells.has(cell)

			if is_blast:
				draw_rect(tr.grow(-3.0), Color(Palette.RED.r, Palette.RED.g, Palette.RED.b, 0.28), true)
			elif is_prev:
				draw_rect(tr.grow(-3.0), Color(Palette.MUSTARD.r, Palette.MUSTARD.g, Palette.MUSTARD.b, 0.24 if pulse_on else 0.10), true)

			draw_rect(tr, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.10), false, 2.0)

			var mask: int = int((_grid[r] as Array)[c])
			var wire_col: Color = Palette.RED if is_blast else (Palette.MUSTARD if (is_prev and pulse_on) else Palette.DARK_TEAL)
			var wire_w: float = 16.0 if is_blast else 11.0
			var arm_dirs: Array = [
				[PORT_UP, Vector2(0.0, -half)],
				[PORT_RIGHT, Vector2(half, 0.0)],
				[PORT_DOWN, Vector2(0.0, half)],
				[PORT_LEFT, Vector2(-half, 0.0)],
			]
			for ad in arm_dirs:
				if (mask & int(ad[0])) != 0:
					draw_line(ctr, ctr + (ad[1] as Vector2), Palette.NAVY, wire_w + 5.0)
					draw_line(ctr, ctr + (ad[1] as Vector2), wire_col, wire_w)
			draw_circle(ctr, 14.0, Palette.MUSTARD if is_blast else Palette.NAVY)
			draw_circle(ctr, 7.0, Palette.PAPER if not is_blast else Palette.RED)

	# Armed electrical charges
	for ch in _charges:
		var cp: Vector2 = _tile_center(ch["cell"]) + _shake_offset
		var frac: float = clampf(float(ch["fuse"]) / maxf(0.1, float(ch["max_fuse"])), 0.0, 1.0)
		draw_circle(cp, CHARGE_RADIUS, ch["color"])
		draw_arc(cp, CHARGE_RADIUS, 0.0, TAU, 20, Palette.NAVY, 4.0)
		draw_arc(cp, CHARGE_RADIUS + 8.0, -PI * 0.5, -PI * 0.5 + TAU * frac, 24, Palette.RED, 5.0)
		draw_string(font, Vector2(cp.x - 24.0, cp.y + 9.0), "P%d" % (int(ch["owner"]) + 1), HORIZONTAL_ALIGNMENT_CENTER, 48.0, 22, Palette.PAPER)

	if _elapsed >= MAIN_PHASE_DURATION:
		var badge := Rect2(Vector2(inner.position.x + 12.0, inner.position.y + 10.0), Vector2(220.0, 40.0))
		draw_rect(badge, Palette.RED, true)
		draw_rect(badge, Palette.NAVY, false, 3.0)
		draw_string(font, Vector2(badge.position.x, badge.position.y + 29.0), "HIGH VOLTAGE! 2X KO", HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 24, Palette.PAPER)

	draw_rect(inner, Palette.NAVY, false, 4.5)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	for b in _bursts:
		var t: float = clampf(float(b["age"]) / float(b["max_age"]), 0.0, 1.0)
		var col: Color = b["color"]
		col.a = 1.0 - t
		_fx_layer.draw_arc(b["pos"], lerpf(14.0, float(b["radius"]) * 1.4, t), 0.0, TAU, 20, col, 5.5 * (1.0 - t))
	for c in _callouts:
		var t: float = clampf(float(c["age"]) / float(c["max_age"]), 0.0, 1.0)
		var col: Color = c["color"]
		col.a = 1.0 - smoothstep(0.6, 1.0, t)
		var pos: Vector2 = (c["pos"] as Vector2) + Vector2(0.0, -44.0 * t)
		_fx_layer.draw_string(font, pos - Vector2(85.0, 0.0), str(c["text"]), HORIZONTAL_ALIGNMENT_CENTER, 170.0, 34, col)
