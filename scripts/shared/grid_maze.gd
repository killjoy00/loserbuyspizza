class_name GridMaze
extends RefCounted
## Reusable tile-grid maze helper: circle-vs-wall sliding with corridor corner assist,
## nearest open-corridor snapping, and deterministic BFS pathfinding for bots.

var cols: int = 0
var rows: int = 0
var tile_size: float = 128.0
var origin: Vector2 = Vector2.ZERO

var _wall_grid: Array = [] # Array of Array[bool], indexed [row][col]
var _open_list: Array[Vector2i] = []


func configure(layout_rows: Array[String], p_tile_size: float, p_origin: Vector2) -> void:
	rows = layout_rows.size()
	cols = layout_rows[0].length() if rows > 0 else 0
	tile_size = p_tile_size
	origin = p_origin
	_wall_grid.clear()
	_open_list.clear()

	for r in range(rows):
		var row_arr: Array[bool] = []
		var line: String = layout_rows[r]
		for c in range(cols):
			var blocked: bool = c >= line.length() or line[c] == "#"
			row_arr.append(blocked)
			if not blocked:
				_open_list.append(Vector2i(c, r))
		_wall_grid.append(row_arr)


func maze_rect() -> Rect2:
	return Rect2(origin, Vector2(float(cols) * tile_size, float(rows) * tile_size))


func tile_rect(cell: Vector2i) -> Rect2:
	return Rect2(
		origin + Vector2(float(cell.x) * tile_size, float(cell.y) * tile_size),
		Vector2(tile_size, tile_size)
	)


func tile_center(cell: Vector2i) -> Vector2:
	return origin + Vector2((float(cell.x) + 0.5) * tile_size, (float(cell.y) + 0.5) * tile_size)


func world_to_tile(pos: Vector2) -> Vector2i:
	if tile_size <= 0.0:
		return Vector2i.ZERO
	var local: Vector2 = pos - origin
	var cx: int = clampi(int(floor(local.x / tile_size)), 0, maxi(0, cols - 1))
	var cy: int = clampi(int(floor(local.y / tile_size)), 0, maxi(0, rows - 1))
	return Vector2i(cx, cy)


func is_wall(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= cols or cell.y < 0 or cell.y >= rows:
		return true
	return bool((_wall_grid[cell.y] as Array)[cell.x])


func open_cells() -> Array[Vector2i]:
	return _open_list


func move_circle(pos: Vector2, delta_move: Vector2, radius: float, ignore_interior: bool = false) -> Vector2:
	var next_pos: Vector2 = pos + delta_move
	var bounds: Rect2 = maze_rect()
	next_pos.x = clampf(next_pos.x, bounds.position.x + radius, bounds.end.x - radius)
	next_pos.y = clampf(next_pos.y, bounds.position.y + radius, bounds.end.y - radius)
	if ignore_interior:
		return next_pos

	# Resolve circle against nearby interior wall tiles (2 iterations keeps corners crisp)
	for _iter in range(2):
		var c0: Vector2i = world_to_tile(next_pos - Vector2(radius + 2.0, radius + 2.0))
		var c1: Vector2i = world_to_tile(next_pos + Vector2(radius + 2.0, radius + 2.0))
		for r in range(c0.y, c1.y + 1):
			for c in range(c0.x, c1.x + 1):
				var cell := Vector2i(c, r)
				if not is_wall(cell):
					continue
				var wr: Rect2 = tile_rect(cell)
				var closest := Vector2(
					clampf(next_pos.x, wr.position.x, wr.end.x),
					clampf(next_pos.y, wr.position.y, wr.end.y)
				)
				var diff: Vector2 = next_pos - closest
				var dist_sq: float = diff.length_squared()
				if dist_sq < radius * radius:
					if dist_sq > 0.0001:
						var dist: float = sqrt(dist_sq)
						next_pos += (diff / dist) * (radius - dist)
					else:
						# Center inside wall: push toward nearest tile edge
						var left_pen: float = next_pos.x - wr.position.x
						var right_pen: float = wr.end.x - next_pos.x
						var top_pen: float = next_pos.y - wr.position.y
						var bot_pen: float = wr.end.y - next_pos.y
						var m: float = minf(minf(left_pen, right_pen), minf(top_pen, bot_pen))
						if m == left_pen:
							next_pos.x = wr.position.x - radius
						elif m == right_pen:
							next_pos.x = wr.end.x + radius
						elif m == top_pen:
							next_pos.y = wr.position.y - radius
						else:
							next_pos.y = wr.end.y + radius
		next_pos.x = clampf(next_pos.x, bounds.position.x + radius, bounds.end.x - radius)
		next_pos.y = clampf(next_pos.y, bounds.position.y + radius, bounds.end.y - radius)
	return next_pos


func nearest_open_tile(pos: Vector2) -> Vector2i:
	if _open_list.is_empty():
		return Vector2i.ZERO
	var best_cell: Vector2i = _open_list[0]
	var best_d2: float = pos.distance_squared_to(tile_center(best_cell))
	for cell in _open_list:
		var d2: float = pos.distance_squared_to(tile_center(cell))
		if d2 < best_d2:
			best_d2 = d2
			best_cell = cell
	return best_cell


func nearest_open_center(pos: Vector2) -> Vector2:
	if _open_list.is_empty():
		return pos
	return tile_center(nearest_open_tile(pos))


func bfs_next_step(from_cell: Vector2i, target_cell: Vector2i) -> Vector2i:
	if is_wall(target_cell) and not _open_list.is_empty():
		target_cell = nearest_open_tile(tile_center(target_cell))
	if from_cell == target_cell or is_wall(target_cell):
		return from_cell
	var queue: Array[Vector2i] = [target_cell]
	var dist_map: Dictionary = {target_cell: 0}
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var head: int = 0

	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == from_cell:
			break
		var cur_d: int = int(dist_map[cur])
		for d in dirs:
			var nxt: Vector2i = cur + d
			if not is_wall(nxt) and not dist_map.has(nxt):
				dist_map[nxt] = cur_d + 1
				queue.append(nxt)

	var best_cell: Vector2i = from_cell
	var best_dist: int = int(dist_map.get(from_cell, 999999))
	for d in dirs:
		var cand: Vector2i = from_cell + d
		if dist_map.has(cand) and int(dist_map[cand]) < best_dist:
			best_dist = int(dist_map[cand])
			best_cell = cand
	return best_cell
