extends MinigameBase
class_name MinigameWetPaint
## #17 Wet Paint!
## Spec: docs/games/017_wet_paint.md
## Teams (2/4/6/8p) territory: run across a blank floor to paint it.
## Every 10s a vertical strip dries and locks permanently.

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 45.0
const DRY_INTERVAL_SEC: float = 10.0
const STRIP_COUNT: int = 4
const STRIP_LOCK_PHASE_DURATION: float = DRY_INTERVAL_SEC * float(STRIP_COUNT - 1)
const DRY_WARN_SEC: float = 3.0
const DRY_WARN_HZ: float = 2.4

const GRID_COLS: int = 20
const GRID_ROWS: int = 10
const STRIP_COLS: int = GRID_COLS / STRIP_COUNT
const TILE_SIZE: float = 72.0
const WALL_PAD: float = 20.0

const PLAYER_RADIUS: float = 34.0
const PLAYER_SPEED: float = 390.0
const DASH_IMPULSE: float = 470.0
const DASH_COOLDOWN: float = 1.05
const DASH_ACTIVE_SEC: float = 0.24
const DASH_SPLASH_RADIUS: float = 66.0
const BUMP_IMPULSE: float = 360.0

var _floor_rect: Rect2 = Rect2(240, 160, float(GRID_COLS) * TILE_SIZE, float(GRID_ROWS) * TILE_SIZE)
var _elapsed: float = 0.0
var _active_strip: int = 0
var _strip_timer: float = DRY_INTERVAL_SEC
var _team_scores: Dictionary = {0: 0, 1: 0}

# Flat arrays of length GRID_COLS * GRID_ROWS: owner (-1, 0, 1), locked (bool)
var _tile_owner: PackedInt32Array = PackedInt32Array()
var _tile_locked: Array[bool] = []

var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x0179A17
	_elapsed = 0.0
	_active_strip = 0
	_strip_timer = DRY_INTERVAL_SEC
	_team_scores = {0: 0, 1: 0}
	_seat_order.clear()
	_players.clear()

	for child in get_children():
		child.queue_free()

	z_index = ArenaController.Z_FLOOR
	_fx = GameFx.new(fx_rng)
	add_child(_fx)

	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var play: Rect2 = ArenaController.playable_rect(vp, 64.0)
	var fw: float = float(GRID_COLS) * TILE_SIZE
	var fh: float = float(GRID_ROWS) * TILE_SIZE
	var origin := Vector2(
		play.position.x + (play.size.x - fw) * 0.5,
		play.position.y + (play.size.y - fh) * 0.5
	)
	_floor_rect = Rect2(origin, Vector2(fw, fh))

	var total_tiles: int = GRID_COLS * GRID_ROWS
	_tile_owner.resize(total_tiles)
	_tile_owner.fill(-1)
	_tile_locked.clear()
	_tile_locked.resize(total_tiles)
	for k in range(total_tiles):
		_tile_locked[k] = false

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
		var si: int = int(team_placed[tid])
		team_placed[tid] = si + 1
		var total_t: int = maxi(1, int(team_counts[tid]))
		var sx: float = _floor_rect.position.x + 88.0 if tid == 0 else _floor_rect.end.x - 88.0
		var sy: float = _floor_rect.position.y + 76.0 + (_floor_rect.size.y - 152.0) * (float(si) + 0.5) / float(total_t)
		var spos := Vector2(sx, sy)

		var mover := TopdownMover.new()
		mover.move_speed = PLAYER_SPEED
		mover.accel = 2600.0
		mover.friction = 2200.0
		mover.knockback_decay = 7.5

		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96

		_players[sidx] = {
			"seat_index": sidx,
			"team": tid,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"mover": mover,
			"pos": spos,
			"facing": Vector2.RIGHT if tid == 0 else Vector2.LEFT,
			"dash_cd": 0.0,
			"dash_active": 0.0,
		}
		_paint_around(spos, tid, PLAYER_RADIUS)

	_recount_scores()
	_sync_rigs()
	queue_redraw()


func _on_minigame_start() -> void:
	for sidx in _seat_order:
		(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_fx.step(delta)

	_step_drying(delta)
	_step_players(delta)
	_resolve_bumps()
	_recount_scores()
	_sync_rigs()
	queue_redraw()


func _on_minigame_time_up() -> void:
	_lock_strip(_active_strip)
	_recount_scores()
	finish_with_team_totals(_team_scores)


func _step_drying(delta: float) -> void:
	if _active_strip >= STRIP_COUNT - 1:
		_strip_timer = maxf(0.0, ROUND_DURATION - _elapsed)
		return
	_strip_timer -= delta
	if _strip_timer <= 0.0:
		_lock_strip(_active_strip)
		var strip_center_x: float = _floor_rect.position.x + (float(_active_strip) + 0.5) * float(STRIP_COLS) * TILE_SIZE
		_fx.callout(Vector2(strip_center_x, _floor_rect.get_center().y), "STRIP LOCKED!", Palette.NAVY, 1.0)
		_fx.shake(0.16, 5.5)
		_active_strip += 1
		_strip_timer = DRY_INTERVAL_SEC if _active_strip < STRIP_COUNT - 1 else maxf(0.1, ROUND_DURATION - _elapsed)


func _lock_strip(strip_idx: int) -> void:
	var c0: int = clampi(strip_idx * STRIP_COLS, 0, GRID_COLS)
	var c1: int = clampi((strip_idx + 1) * STRIP_COLS, 0, GRID_COLS)
	for r in range(GRID_ROWS):
		for c in range(c0, c1):
			_tile_locked[r * GRID_COLS + c] = true


func _step_players(delta: float) -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		p["dash_cd"] = maxf(0.0, float(p["dash_cd"]) - delta)
		p["dash_active"] = maxf(0.0, float(p["dash_active"]) - delta)
		var mover: TopdownMover = p["mover"]

		var inp: Dictionary = _read_player_input(p)
		var mv: Vector2 = inp["move"]
		if mv.length() > 0.12:
			p["facing"] = mv.normalized()

		if bool(inp["dash"]) and float(p["dash_cd"]) <= 0.0:
			var ddir: Vector2 = mv.normalized() if mv.length() > 0.15 else (p["facing"] as Vector2)
			mover.apply_impulse(ddir * DASH_IMPULSE)
			p["dash_cd"] = DASH_COOLDOWN
			p["dash_active"] = DASH_ACTIVE_SEC
			(p["rig"] as CharacterRig).trigger_squash(Vector2(1.28, 0.76))
			_fx.ring(p["pos"], 44.0, Palette.RED if int(p["team"]) == 0 else Palette.DARK_TEAL, 0.24)

		var step_v: Vector2 = mover.step(mv, delta)
		var pos: Vector2 = (p["pos"] as Vector2) + step_v
		pos.x = clampf(pos.x, _floor_rect.position.x + PLAYER_RADIUS, _floor_rect.end.x - PLAYER_RADIUS)
		pos.y = clampf(pos.y, _floor_rect.position.y + PLAYER_RADIUS, _floor_rect.end.y - PLAYER_RADIUS)
		p["pos"] = pos

		var rad: float = DASH_SPLASH_RADIUS if float(p["dash_active"]) > 0.0 else PLAYER_RADIUS
		_paint_around(pos, int(p["team"]), rad)


func _paint_around(pos: Vector2, tid: int, radius: float) -> void:
	var local: Vector2 = pos - _floor_rect.position
	var c0: int = clampi(int(floor((local.x - radius) / TILE_SIZE)), 0, GRID_COLS - 1)
	var c1: int = clampi(int(floor((local.x + radius) / TILE_SIZE)), 0, GRID_COLS - 1)
	var r0: int = clampi(int(floor((local.y - radius) / TILE_SIZE)), 0, GRID_ROWS - 1)
	var r1: int = clampi(int(floor((local.y + radius) / TILE_SIZE)), 0, GRID_ROWS - 1)
	var rad_sq: float = (radius + TILE_SIZE * 0.35) * (radius + TILE_SIZE * 0.35)
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			var idx: int = r * GRID_COLS + c
			if _tile_locked[idx]:
				continue
			var center := Vector2((float(c) + 0.5) * TILE_SIZE, (float(r) + 0.5) * TILE_SIZE)
			if center.distance_squared_to(local) <= rad_sq:
				_tile_owner[idx] = tid


func _resolve_bumps() -> void:
	var min_d: float = PLAYER_RADIUS * 1.85
	for i in range(_seat_order.size()):
		var a: Dictionary = _players[_seat_order[i]]
		for j in range(i + 1, _seat_order.size()):
			var b: Dictionary = _players[_seat_order[j]]
			var d: Vector2 = (b["pos"] as Vector2) - (a["pos"] as Vector2)
			var dist: float = d.length()
			if dist < min_d:
				var n: Vector2 = d / dist if dist > 0.01 else Vector2.RIGHT
				var push: float = (min_d - dist) * 0.5
				var pa: Vector2 = (a["pos"] as Vector2) - n * push
				var pb: Vector2 = (b["pos"] as Vector2) + n * push
				pa.x = clampf(pa.x, _floor_rect.position.x + PLAYER_RADIUS, _floor_rect.end.x - PLAYER_RADIUS)
				pa.y = clampf(pa.y, _floor_rect.position.y + PLAYER_RADIUS, _floor_rect.end.y - PLAYER_RADIUS)
				pb.x = clampf(pb.x, _floor_rect.position.x + PLAYER_RADIUS, _floor_rect.end.x - PLAYER_RADIUS)
				pb.y = clampf(pb.y, _floor_rect.position.y + PLAYER_RADIUS, _floor_rect.end.y - PLAYER_RADIUS)
				a["pos"] = pa
				b["pos"] = pb
				if int(a["team"]) != int(b["team"]):
					if float(a["dash_active"]) > 0.0:
						(b["mover"] as TopdownMover).apply_impulse(n * BUMP_IMPULSE)
					if float(b["dash_active"]) > 0.0:
						(a["mover"] as TopdownMover).apply_impulse(-n * BUMP_IMPULSE)


func _recount_scores() -> void:
	var c0: int = 0
	var c1: int = 0
	for k in range(_tile_owner.size()):
		var o: int = _tile_owner[k]
		if o == 0:
			c0 += 1
		elif o == 1:
			c1 += 1
	_team_scores[0] = c0
	_team_scores[1] = c1
	for sidx in _seat_order:
		var v: int = c0 if int(_players[sidx]["team"]) == 0 else c1
		if v != int(scores.get(sidx, 0)):
			set_seat_score(sidx, v)


func _read_player_input(p: Dictionary) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return {
			"move": get_seat_move_vector(sidx),
			"dash": is_seat_just_pressed(sidx, "confirm"),
		}
	return bot_play(sidx, _compute_bot_input(p))


func _compute_bot_input(p: Dictionary) -> Dictionary:
	var pos: Vector2 = p["pos"]
	var tid: int = int(p["team"])
	var best_pt: Vector2 = _floor_rect.get_center()
	var best_val: float = -999999.0
	var c_start: int = _active_strip * STRIP_COLS
	var c_end: int = mini(GRID_COLS, (_active_strip + 1) * STRIP_COLS)

	for r in range(GRID_ROWS):
		for c in range(c_start, GRID_COLS):
			var idx: int = r * GRID_COLS + c
			if _tile_locked[idx] or _tile_owner[idx] == tid:
				continue
			var tp: Vector2 = _floor_rect.position + Vector2((float(c) + 0.5) * TILE_SIZE, (float(r) + 0.5) * TILE_SIZE)
			var in_drying: bool = c < c_end
			var val: float = (520.0 if in_drying else 180.0) - pos.distance_to(tp)
			if _tile_owner[idx] == 1 - tid:
				val += 95.0
			if in_drying and _strip_timer < DRY_WARN_SEC:
				val += 240.0
			if val > best_val:
				best_val = val
				best_pt = tp

	var to_t: Vector2 = best_pt - pos
	var want_dash: bool = to_t.length() > 140.0 and (_strip_timer < DRY_WARN_SEC or to_t.length() < 260.0)
	return {"move": to_t.normalized() if to_t.length() > 10.0 else Vector2.ZERO, "dash": want_dash}


func _sync_rigs() -> void:
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var rig: CharacterRig = p["rig"]
		var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
		rig.position = pos
		rig.z_index = ArenaController.character_z(pos.y)


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var font: Font = Palette.get_display_font()
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var inner := Rect2(_floor_rect.position + _fx.shake_offset, _floor_rect.size)
	draw_rect(inner.grow(WALL_PAD), Palette.NAVY, true)
	draw_rect(inner, Palette.PAPER, true)

	# Draw painted tiles with grayscale-safe team patterns (Red stripes vs Teal dots)
	for r in range(GRID_ROWS):
		for c in range(GRID_COLS):
			var idx: int = r * GRID_COLS + c
			var owner: int = _tile_owner[idx]
			var locked: bool = _tile_locked[idx]
			var tr := Rect2(inner.position + Vector2(float(c) * TILE_SIZE, float(r) * TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE))
			if owner == 0:
				var col: Color = Palette.RED.darkened(0.14) if locked else Palette.RED
				draw_rect(tr, col, true)
				var ink := Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.35)
				draw_line(tr.position + Vector2(12, 8), tr.position + Vector2(8, TILE_SIZE - 8), ink, 3.0)
				draw_line(tr.position + Vector2(38, 8), tr.position + Vector2(22, TILE_SIZE - 8), ink, 3.0)
				draw_line(tr.position + Vector2(62, 8), tr.position + Vector2(46, TILE_SIZE - 8), ink, 3.0)
			elif owner == 1:
				var col: Color = Palette.DARK_TEAL.darkened(0.14) if locked else Palette.DARK_TEAL
				draw_rect(tr, col, true)
				var ink := Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.35)
				draw_circle(tr.position + Vector2(22, 24), 5.0, ink)
				draw_circle(tr.position + Vector2(50, 24), 5.0, ink)
				draw_circle(tr.position + Vector2(36, 50), 5.0, ink)
			draw_rect(tr, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.25 if locked else 0.12), false, 2.0 if locked else 1.0)
			if locked:
				draw_circle(tr.position + Vector2(8, 8), 2.5, Palette.NAVY)

	# Strip dividers & active drying strip highlight
	for s in range(1, STRIP_COUNT):
		var sx: float = inner.position.x + float(s * STRIP_COLS) * TILE_SIZE
		draw_line(Vector2(sx, inner.position.y), Vector2(sx, inner.end.y), Palette.NAVY, 4.0)

	if _active_strip < STRIP_COUNT:
		var sr := Rect2(
			Vector2(inner.position.x + float(_active_strip * STRIP_COLS) * TILE_SIZE, inner.position.y),
			Vector2(float(STRIP_COLS) * TILE_SIZE, inner.size.y)
		)
		var warn: bool = _strip_timer <= DRY_WARN_SEC
		var blink: bool = warn and sin(_elapsed * TAU * flash_hz(DRY_WARN_HZ)) >= 0.0
		draw_rect(sr, Palette.RED if blink else Palette.MUSTARD, false, 7.0)
		var tag := Rect2(Vector2(sr.get_center().x - 108.0, sr.position.y + 8.0), Vector2(216.0, 38.0))
		draw_rect(tag, Palette.RED if blink else Palette.MUSTARD, true)
		draw_rect(tag, Palette.NAVY, false, 3.0)
		draw_string(font, Vector2(tag.position.x, tag.position.y + 28.0), "DRYING: %.1fs" % maxf(0.0, _strip_timer), HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 24, Palette.PAPER if blink else Palette.NAVY)

	# Team rings & optional pattern markers
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
		var tid: int = int(p["team"])
		var tcol: Color = Palette.RED if tid == 0 else Palette.DARK_TEAL
		draw_arc(pos + Vector2(0.0, 32.0), 40.0, 0.0, TAU, 24, Palette.PAPER, 8.0)
		draw_arc(pos + Vector2(0.0, 32.0), 40.0, 0.0, TAU, 24, tcol, 4.5)
		if SessionManager.pattern_markers:
			var mp: Vector2 = pos + Vector2(0.0, 56.0)
			if tid == 0:
				var dia := PackedVector2Array([mp + Vector2(0, -7), mp + Vector2(7, 0), mp + Vector2(0, 7), mp + Vector2(-7, 0)])
				draw_colored_polygon(dia, tcol)
				dia.append(dia[0])
				draw_polyline(dia, Palette.NAVY, 2.0)
			else:
				draw_circle(mp, 6.5, tcol)
				draw_arc(mp, 6.5, 0.0, TAU, 16, Palette.NAVY, 2.0)

	# Live tile scoreboard pill (bottom-center inside border)
	var sb := Rect2(Vector2(inner.get_center().x - 170.0, inner.end.y - 52.0), Vector2(340.0, 42.0))
	draw_rect(sb, Palette.PAPER, true)
	draw_rect(sb, Palette.NAVY, false, 3.0)
	draw_string(font, Vector2(sb.position.x + 12.0, sb.position.y + 30.0), "RED %d" % int(_team_scores[0]), HORIZONTAL_ALIGNMENT_LEFT, 140.0, 26, Palette.RED)
	draw_string(font, Vector2(sb.position.x, sb.position.y + 30.0), "VS", HORIZONTAL_ALIGNMENT_CENTER, sb.size.x, 22, Palette.NAVY)
	draw_string(font, Vector2(sb.end.x - 152.0, sb.position.y + 30.0), "TEAL %d" % int(_team_scores[1]), HORIZONTAL_ALIGNMENT_RIGHT, 140.0, 26, Palette.DARK_TEAL)

	draw_rect(inner, Palette.NAVY, false, 4.5)
