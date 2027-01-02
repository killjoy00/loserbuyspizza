extends MinigameBase
class_name MinigameFlipSide
## #75 Flip Side!
## Spec: docs/games/075_flip_side.md
## Teams (2/4/6/8p) territory grid: move strictly on friendly tiles, shoot cardinal
## Flip Bolts to carve paths and stun rivals, and hold the central Control Zone.

enum FlipState {
	ACTIVE,
	STUNNED,
}

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 45.0
const FINAL_HOLD_SEC: float = 15.0
const MAIN_PHASE_DURATION: float = ROUND_DURATION - FINAL_HOLD_SEC

const GRID_COLS: int = 16
const GRID_ROWS: int = 8
const TILE_SIZE: float = 84.0
const WALL_PAD: float = 20.0
const ZONE_COLS: int = 4
const ZONE_ROWS: int = 4

const PLAYER_RADIUS: float = 30.0
const MOVE_SPEED: float = 340.0
const BOLT_RADIUS: float = 14.0
const BOLT_SPEED: float = 820.0
const BOLT_RANGE_TILES: int = 5
const SHOT_COOLDOWN: float = 0.48
const STUN_DURATION: float = 1.1
const SHIELD_DURATION: float = 1.2

const ZONE_TICK_SEC: float = 1.0
const ZONE_TICK_POINTS: int = 1
const FINAL_ZONE_MULT: int = 2
const STUN_POINTS: int = 1
const DOUBLE_ZONE_HZ: float = 2.0

var _board_rect: Rect2 = Rect2(288, 180, float(GRID_COLS) * TILE_SIZE, float(GRID_ROWS) * TILE_SIZE)
var _zone_c0: int = 6
var _zone_c1: int = 9
var _zone_r0: int = 2
var _zone_r1: int = 5

var _elapsed: float = 0.0
var _zone_tick_accum: float = 0.0
var _final_announced: bool = false
var _team_scores: Dictionary = {0: 0, 1: 0}

var _grid: Array[int] = []
var _tile_flash: Array[float] = []
var _bolts: Array[Dictionary] = []

var _seat_order: Array[int] = []
var _players: Dictionary = {}
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x075F119
	_elapsed = 0.0
	_zone_tick_accum = 0.0
	_final_announced = false
	_team_scores = {0: 0, 1: 0}
	_bolts.clear()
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
	var bw: float = float(GRID_COLS) * TILE_SIZE
	var bh: float = float(GRID_ROWS) * TILE_SIZE
	_board_rect = Rect2(
		Vector2(play.position.x + (play.size.x - bw) * 0.5, play.position.y + (play.size.y - bh) * 0.5),
		Vector2(bw, bh)
	)
	_zone_c0 = (GRID_COLS - ZONE_COLS) / 2
	_zone_c1 = _zone_c0 + ZONE_COLS - 1
	_zone_r0 = (GRID_ROWS - ZONE_ROWS) / 2
	_zone_r1 = _zone_r0 + ZONE_ROWS - 1

	_grid.resize(GRID_COLS * GRID_ROWS)
	_tile_flash.resize(GRID_COLS * GRID_ROWS)
	for r in range(GRID_ROWS):
		for c in range(GRID_COLS):
			var idx: int = r * GRID_COLS + c
			_grid[idx] = 0 if c < GRID_COLS / 2 else 1
			_tile_flash[idx] = 0.0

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
		var slot_i: int = int(team_placed[tid])
		team_placed[tid] = slot_i + 1
		var total_t: int = maxi(1, int(team_counts[tid]))

		var spawn_col: int = 2 if tid == 0 else GRID_COLS - 3
		var row_f: float = (float(slot_i) + 1.0) / float(total_t + 1) * float(GRID_ROWS)
		var spawn_row: int = clampi(int(floor(row_f)), 0, GRID_ROWS - 1)
		var spos: Vector2 = _tile_center(spawn_col, spawn_row)

		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96
		rig.z_index = ArenaController.character_z(spos.y)

		_players[sidx] = {
			"seat_index": sidx,
			"team": tid,
			"is_bot": bool(seat.get("is_bot", false)),
			"pos": spos,
			"aim": Vector2.RIGHT if tid == 0 else Vector2.LEFT,
			"state": FlipState.ACTIVE,
			"stun_timer": 0.0,
			"shield": 0.0,
			"shot_cd": 0.0,
			"rig": rig,
		}
		scores[sidx] = 0
		set_seat_score(sidx, 0)

	queue_redraw()


func _on_minigame_start() -> void:
	_elapsed = 0.0
	_zone_tick_accum = 0.0
	_final_announced = false
	for sidx in _seat_order:
		if _players.has(sidx):
			(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))
	queue_redraw()


func _is_final_hold() -> bool:
	return _elapsed >= MAIN_PHASE_DURATION


func _tile_center(col: int, row: int) -> Vector2:
	return _board_rect.position + Vector2((float(col) + 0.5) * TILE_SIZE, (float(row) + 0.5) * TILE_SIZE)


func _pos_to_cell(pos: Vector2) -> Vector2i:
	var c: int = clampi(int(floor((pos.x - _board_rect.position.x) / TILE_SIZE)), 0, GRID_COLS - 1)
	var r: int = clampi(int(floor((pos.y - _board_rect.position.y) / TILE_SIZE)), 0, GRID_ROWS - 1)
	return Vector2i(c, r)


func _cell_owner(col: int, row: int) -> int:
	if col < 0 or col >= GRID_COLS or row < 0 or row >= GRID_ROWS:
		return -1
	return _grid[row * GRID_COLS + col]


func _set_cell_owner(col: int, row: int, team: int) -> bool:
	if col < 0 or col >= GRID_COLS or row < 0 or row >= GRID_ROWS:
		return false
	var idx: int = row * GRID_COLS + col
	if _grid[idx] != team:
		_grid[idx] = team
		_tile_flash[idx] = 1.0
		return true
	return false


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_zone_tick_accum += delta
	_fx.step(delta)

	for i in range(_tile_flash.size()):
		if _tile_flash[i] > 0.0:
			_tile_flash[i] = maxf(0.0, _tile_flash[i] - delta * 3.0)

	if _is_final_hold() and not _final_announced:
		_final_announced = true
		_fx.callout(_board_rect.get_center(), "FINAL HOLD! x2", Palette.MUSTARD, 1.3, true)

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		p["shot_cd"] = maxf(0.0, float(p["shot_cd"]) - delta)
		p["shield"] = maxf(0.0, float(p["shield"]) - delta)

		var tid: int = int(p["team"])
		var rig: CharacterRig = p["rig"]

		if int(p["state"]) == FlipState.STUNNED:
			p["stun_timer"] = maxf(0.0, float(p["stun_timer"]) - delta)
			rig.position = (p["pos"] as Vector2) + _fx.shake_offset
			rig.modulate = Color(1.0, 0.72, 0.72, 0.85)
			if float(p["stun_timer"]) <= 0.0:
				p["state"] = FlipState.ACTIVE
				p["shield"] = SHIELD_DURATION
				var cur_cell: Vector2i = _pos_to_cell(p["pos"])
				_set_cell_owner(cur_cell.x, cur_cell.y, tid)
				rig.modulate = Color.WHITE
			continue

		var move_in := Vector2.ZERO
		var want_shot := false
		if bool(p["is_bot"]):
			var bot_out: Dictionary = _bot_decide(p)
			var filtered: Dictionary = bot_play(sidx, bot_out)
			move_in = filtered.get("move", Vector2.ZERO)
			want_shot = bool(filtered.get("shoot", false))
		else:
			move_in = get_seat_move_vector(sidx)
			want_shot = is_seat_just_pressed(sidx, "confirm")

		if move_in.length() > 0.18:
			if absf(move_in.x) >= absf(move_in.y):
				p["aim"] = Vector2(signf(move_in.x), 0.0)
			else:
				p["aim"] = Vector2(0.0, signf(move_in.y))

		var cur_pos: Vector2 = p["pos"]
		var cur_cell: Vector2i = _pos_to_cell(cur_pos)
		var step_v: Vector2 = move_in.limit_length(1.0) * MOVE_SPEED
		var target_pos: Vector2 = cur_pos

		var try_x := Vector2(
			clampf(cur_pos.x + step_v.x * delta, _board_rect.position.x + PLAYER_RADIUS, _board_rect.end.x - PLAYER_RADIUS),
			cur_pos.y
		)
		if _can_stand(try_x, tid, cur_cell):
			target_pos.x = try_x.x

		var try_y := Vector2(
			target_pos.x,
			clampf(cur_pos.y + step_v.y * delta, _board_rect.position.y + PLAYER_RADIUS, _board_rect.end.y - PLAYER_RADIUS)
		)
		if _can_stand(try_y, tid, cur_cell):
			target_pos.y = try_y.y

		p["pos"] = target_pos

		if want_shot and float(p["shot_cd"]) <= 0.0:
			_fire_bolt(p)
			stats[sidx]["presses"] += 1

		rig.position = (p["pos"] as Vector2) + _fx.shake_offset
		rig.z_index = ArenaController.character_z((p["pos"] as Vector2).y)
		if float(p["shield"]) > 0.0:
			rig.modulate = Color(1.0, 1.0, 1.0, 0.65 if int(floor(_elapsed * 10.0)) % 2 == 0 else 1.0)
		else:
			rig.modulate = Color.WHITE

	# Step Flip Bolts.
	var keep_bolts: Array[Dictionary] = []
	for bolt in _bolts:
		var prev_pos: Vector2 = bolt["pos"]
		var dir: Vector2 = bolt["dir"]
		var dist_step: float = BOLT_SPEED * delta
		var new_pos: Vector2 = prev_pos + dir * dist_step
		bolt["pos"] = new_pos
		bolt["traveled"] = float(bolt["traveled"]) + dist_step

		if not _board_rect.has_point(new_pos):
			continue

		var bteam: int = int(bolt["team"])
		var bcell: Vector2i = _pos_to_cell(new_pos)
		if bcell != bolt["last_cell"]:
			bolt["last_cell"] = bcell
			_set_cell_owner(bcell.x, bcell.y, bteam)
			bolt["tiles_crossed"] = int(bolt["tiles_crossed"]) + 1

		var hit_enemy: bool = false
		for sidx in _seat_order:
			if not _players.has(sidx):
				continue
			var target: Dictionary = _players[sidx]
			if int(target["team"]) == bteam:
				continue
			if int(target["state"]) != FlipState.ACTIVE or float(target["shield"]) > 0.0:
				continue
			if new_pos.distance_to(target["pos"]) <= PLAYER_RADIUS + BOLT_RADIUS:
				target["state"] = FlipState.STUNNED
				target["stun_timer"] = STUN_DURATION
				_award_team_points(bteam, STUN_POINTS)
				var trig: CharacterRig = target["rig"]
				trig.trigger_squash(Vector2(1.3, 0.72))
				_fx.ring(target["pos"], 56.0, Palette.MUSTARD, 0.35)
				_fx.callout((target["pos"] as Vector2) + Vector2(0, -34), "ZAPPED!", Palette.MUSTARD, 0.75, true)
				_fx.shake(0.18, 7.0)
				hit_enemy = true
				break

		if hit_enemy:
			continue
		if int(bolt["tiles_crossed"]) >= BOLT_RANGE_TILES or float(bolt["traveled"]) >= float(BOLT_RANGE_TILES) * TILE_SIZE:
			continue
		keep_bolts.append(bolt)
	_bolts = keep_bolts

	# Periodic Control Zone scoring tick.
	if _zone_tick_accum >= ZONE_TICK_SEC:
		_zone_tick_accum -= ZONE_TICK_SEC
		var zone_counts: Vector2i = _count_zone_tiles()
		if zone_counts.x != zone_counts.y:
			var leader: int = 0 if zone_counts.x > zone_counts.y else 1
			var mult: int = FINAL_ZONE_MULT if _is_final_hold() else 1
			var pts: int = ZONE_TICK_POINTS * mult
			_award_team_points(leader, pts)
			var zcol: Color = Palette.RED if leader == 0 else Palette.DARK_TEAL
			_fx.callout(_board_rect.get_center() + Vector2(0, -14), "ZONE +%d" % pts, zcol, 0.7, true)

	queue_redraw()


func _on_minigame_time_up() -> void:
	if int(_team_scores[0]) == int(_team_scores[1]):
		var board_counts: Vector2i = _count_all_tiles()
		if board_counts.x > board_counts.y:
			_award_team_points(0, 1)
		elif board_counts.y > board_counts.x:
			_award_team_points(1, 1)
	finish_with_team_totals(_team_scores)


func _can_stand(pos: Vector2, team: int, cur_cell: Vector2i) -> bool:
	var c: Vector2i = _pos_to_cell(pos)
	if _cell_owner(c.x, c.y) == team:
		return true
	return c == cur_cell


func _fire_bolt(p: Dictionary) -> void:
	var tid: int = int(p["team"])
	var dir: Vector2 = p["aim"]
	if dir.length_squared() < 0.5:
		dir = Vector2.RIGHT if tid == 0 else Vector2.LEFT
	p["shot_cd"] = SHOT_COOLDOWN
	var cell: Vector2i = _pos_to_cell(p["pos"])
	_set_cell_owner(cell.x, cell.y, tid)
	var next_c: int = cell.x + int(round(dir.x))
	var next_r: int = cell.y + int(round(dir.y))
	_set_cell_owner(next_c, next_r, tid)
	_bolts.append({
		"owner": int(p["seat_index"]),
		"team": tid,
		"pos": (p["pos"] as Vector2) + dir * 24.0,
		"dir": dir,
		"last_cell": Vector2i(next_c, next_r),
		"tiles_crossed": 1,
		"traveled": 0.0,
	})
	var rig: CharacterRig = p["rig"]
	rig.trigger_squash(Vector2(1.16, 0.86))


func _award_team_points(tid: int, pts: int) -> void:
	_team_scores[tid] = int(_team_scores.get(tid, 0)) + pts
	for sidx in _seat_order:
		if int(seat_teams.get(sidx, 0)) == tid:
			scores[sidx] = int(_team_scores[tid])
			set_seat_score(sidx, int(_team_scores[tid]))


func _count_zone_tiles() -> Vector2i:
	var red: int = 0
	var teal: int = 0
	for r in range(_zone_r0, _zone_r1 + 1):
		for c in range(_zone_c0, _zone_c1 + 1):
			if _grid[r * GRID_COLS + c] == 0:
				red += 1
			else:
				teal += 1
	return Vector2i(red, teal)


func _count_all_tiles() -> Vector2i:
	var red: int = 0
	var teal: int = 0
	for owner in _grid:
		if owner == 0:
			red += 1
		else:
			teal += 1
	return Vector2i(red, teal)


func _bot_decide(p: Dictionary) -> Dictionary:
	var tid: int = int(p["team"])
	var pos: Vector2 = p["pos"]
	var cur_cell: Vector2i = _pos_to_cell(pos)
	var skill: float = float(BOT_SKILL.get(bot_level, 0.8))

	var target_pos: Vector2 = _board_rect.get_center()
	var best_d: float = INF
	for r in range(_zone_r0, _zone_r1 + 1):
		for c in range(_zone_c0, _zone_c1 + 1):
			if _cell_owner(c, r) != tid:
				var tc: Vector2 = _tile_center(c, r)
				var d: float = pos.distance_to(tc)
				if d < best_d:
					best_d = d
					target_pos = tc

	var delta_v: Vector2 = target_pos - pos
	var cardinal: Vector2 = Vector2(signf(delta_v.x), 0.0) if absf(delta_v.x) >= absf(delta_v.y) else Vector2(0.0, signf(delta_v.y))
	if cardinal.length_squared() < 0.5:
		cardinal = Vector2.RIGHT if tid == 0 else Vector2.LEFT

	var ahead_c: int = cur_cell.x + int(round(cardinal.x))
	var ahead_r: int = cur_cell.y + int(round(cardinal.y))
	var ahead_enemy: bool = _cell_owner(ahead_c, ahead_r) != tid
	var want_shot: bool = float(p["shot_cd"]) <= 0.0 and (ahead_enemy or rng.randf() < 0.05 + 0.05 * skill)

	if not want_shot and float(p["shot_cd"]) <= 0.0:
		for other_idx in _seat_order:
			if not _players.has(other_idx):
				continue
			var o: Dictionary = _players[other_idx]
			if int(o["team"]) == tid or int(o["state"]) != FlipState.ACTIVE:
				continue
			var diff: Vector2 = (o["pos"] as Vector2) - pos
			if absf(diff.y) < TILE_SIZE * 0.65 and absf(diff.x) < TILE_SIZE * float(BOLT_RANGE_TILES):
				cardinal = Vector2(signf(diff.x), 0.0)
				want_shot = true
				break
			if absf(diff.x) < TILE_SIZE * 0.65 and absf(diff.y) < TILE_SIZE * float(BOLT_RANGE_TILES):
				cardinal = Vector2(0.0, signf(diff.y))
				want_shot = true
				break

	return {"move": cardinal, "shoot": want_shot}


func _on_seat_leaving(seat_index: int) -> void:
	var remaining: Array[Dictionary] = []
	for bolt in _bolts:
		if int(bolt["owner"]) != seat_index:
			remaining.append(bolt)
	_bolts = remaining


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var board := Rect2(_board_rect.position + _fx.shake_offset, _board_rect.size)
	draw_rect(board.grow(WALL_PAD), Palette.NAVY)

	for r in range(GRID_ROWS):
		for c in range(GRID_COLS):
			var idx: int = r * GRID_COLS + c
			var owner: int = _grid[idx]
			var flash: float = _tile_flash[idx]
			var tile_rect := Rect2(
				board.position.x + float(c) * TILE_SIZE,
				board.position.y + float(r) * TILE_SIZE,
				TILE_SIZE,
				TILE_SIZE
			)
			var base_col: Color = Palette.RED if owner == 0 else Palette.DARK_TEAL
			if flash > 0.0:
				base_col = base_col.lerp(Palette.PAPER, flash * 0.55)
			draw_rect(tile_rect, base_col)

			var pattern_col := Color(Palette.PAPER, 0.24)
			if owner == 0:
				draw_line(tile_rect.position + Vector2(10, 0), tile_rect.position + Vector2(0, 10), pattern_col, 3.0)
				draw_line(tile_rect.position + Vector2(44, 0), tile_rect.position + Vector2(0, 44), pattern_col, 3.0)
				draw_line(tile_rect.position + Vector2(TILE_SIZE, 6), tile_rect.position + Vector2(6, TILE_SIZE), pattern_col, 3.0)
				draw_line(tile_rect.position + Vector2(TILE_SIZE, 44), tile_rect.position + Vector2(44, TILE_SIZE), pattern_col, 3.0)
			else:
				draw_circle(tile_rect.position + Vector2(24, 24), 7.0, pattern_col)
				draw_circle(tile_rect.position + Vector2(60, 24), 7.0, pattern_col)
				draw_circle(tile_rect.position + Vector2(24, 60), 7.0, pattern_col)
				draw_circle(tile_rect.position + Vector2(60, 60), 7.0, pattern_col)

			draw_rect(tile_rect, Color(Palette.NAVY, 0.45), false, 2.0)

	var zone_rect := Rect2(
		board.position.x + float(_zone_c0) * TILE_SIZE,
		board.position.y + float(_zone_r0) * TILE_SIZE,
		float(ZONE_COLS) * TILE_SIZE,
		float(ZONE_ROWS) * TILE_SIZE
	)
	var zone_w: float = 6.0
	var zone_col: Color = Palette.MUSTARD
	if _is_final_hold():
		var hz: float = flash_hz(DOUBLE_ZONE_HZ)
		var pulse: float = 0.5 + 0.5 * sin(_elapsed * TAU * hz)
		zone_w = lerpf(5.0, 10.0, pulse)
		zone_col = Palette.MUSTARD.lerp(Palette.PAPER, pulse * 0.4)
	draw_rect(zone_rect, zone_col, false, zone_w)

	for sidx in _seat_order:
		if not _players.has(sidx):
			continue
		var p: Dictionary = _players[sidx]
		var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
		var aim: Vector2 = p["aim"]
		var tip: Vector2 = pos + aim * 44.0
		var perp := Vector2(-aim.y, aim.x)
		var tri := PackedVector2Array([
			tip,
			tip - aim * 16.0 + perp * 11.0,
			tip - aim * 16.0 - perp * 11.0,
		])
		draw_colored_polygon(tri, Palette.MUSTARD)
		if SessionManager.pattern_markers:
			var tcol: Color = Palette.RED if int(p["team"]) == 0 else Palette.DARK_TEAL
			if int(p["team"]) == 0:
				var dpts := PackedVector2Array([
					pos + Vector2(0, 26), pos + Vector2(12, 36), pos + Vector2(0, 46), pos + Vector2(-12, 36)
				])
				draw_colored_polygon(dpts, tcol)
			else:
				draw_circle(pos + Vector2(0, 36), 10.0, tcol)


func _draw_fx() -> void:
	for bolt in _bolts:
		var bpos: Vector2 = (bolt["pos"] as Vector2) + _fx.shake_offset
		var brect := Rect2(bpos - Vector2(BOLT_RADIUS, BOLT_RADIUS), Vector2(BOLT_RADIUS * 2.0, BOLT_RADIUS * 2.0))
		_fx.draw_rect(brect, Palette.PAPER)
		_fx.draw_rect(brect, Palette.NAVY, false, 3.0)
		_fx.draw_circle(bpos, 5.0, Palette.RED if int(bolt["team"]) == 0 else Palette.DARK_TEAL)

	var font: Font = Palette.get_display_font()
	var zc: Vector2i = _count_zone_tiles()
	var cx: float = _board_rect.get_center().x + _fx.shake_offset.x
	var badge := Rect2(cx - 280.0, _board_rect.position.y + _fx.shake_offset.y - 54.0, 560.0, 40.0)
	_fx.draw_rect(badge, Palette.PAPER)
	_fx.draw_rect(badge, Palette.NAVY, false, 3.0)
	_fx.draw_string(font, Vector2(badge.position.x + 18.0, badge.position.y + 29.0), "RED %d  (ZONE %d)" % [int(_team_scores[0]), zc.x], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.RED)
	_fx.draw_string(font, Vector2(badge.end.x - 240.0, badge.position.y + 29.0), "(ZONE %d)  TEAL %d" % [zc.y, int(_team_scores[1])], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.DARK_TEAL)
