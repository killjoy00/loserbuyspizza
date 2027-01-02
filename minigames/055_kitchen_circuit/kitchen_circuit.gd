extends MinigameBase
class_name MinigameKitchenCircuit
## #55 Kitchen Circuit!
## Spec: docs/games/055_kitchen_circuit.md
## Single-screen countertop racing circuit with an opening cutlery drawer shortcut.

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 60.0
const FINAL_SURGE_SEC: float = 15.0
const MAIN_RACE_DURATION: float = ROUND_DURATION - FINAL_SURGE_SEC

const TRACK_INNER_WIDTH: float = 1520.0
const TRACK_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const ISLAND_WIDTH: float = 860.0
const ISLAND_HEIGHT: float = 250.0
const DRAWER_WIDTH: float = 180.0
const DRAWER_CYCLE_SEC: float = 10.0
const DRAWER_OPEN_SEC: float = 4.5
const DRAWER_WARN_SEC: float = 1.5
const DRAWER_WARN_HZ: float = 2.5
const FINAL_DRAWER_MULT: float = 1.35

const PLAYER_RADIUS: float = 34.0
const CAR_SPEED: float = 420.0
const BOOST_IMPULSE: float = 460.0
const BOOST_COOLDOWN: float = 1.6
const BUMP_PUSH: float = 140.0
const CHECKPOINT_COUNT: int = 8
const CHECKPOINT_POINT: int = 1
const LAP_BONUS: int = 2

var _track_rect: Rect2 = Rect2(200, 160, TRACK_INNER_WIDTH, TRACK_INNER_HEIGHT)
var _island_rect: Rect2 = Rect2()
var _drawer_rect: Rect2 = Rect2()
var _waypoints: Array[Vector2] = []

var _elapsed: float = 0.0
var _drawer_clock: float = 3.5 # opens early for immediate excitement
var _drawer_open: bool = false
var _drawer_warn: bool = false

var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x055C18C
	_elapsed = 0.0
	_drawer_clock = 3.5
	_drawer_open = false
	_drawer_warn = false
	_seat_order.clear()
	_players.clear()
	_waypoints.clear()

	for child in get_children():
		child.queue_free()

	z_index = ArenaController.Z_FLOOR
	_fx = GameFx.new(fx_rng)
	add_child(_fx)

	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var play: Rect2 = ArenaController.playable_rect(vp, 64.0)
	var origin := Vector2(
		play.position.x + (play.size.x - TRACK_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - TRACK_INNER_HEIGHT) * 0.5
	)
	_track_rect = Rect2(origin, Vector2(TRACK_INNER_WIDTH, TRACK_INNER_HEIGHT))
	var c: Vector2 = _track_rect.get_center()
	_island_rect = Rect2(c - Vector2(ISLAND_WIDTH * 0.5, ISLAND_HEIGHT * 0.5), Vector2(ISLAND_WIDTH, ISLAND_HEIGHT))
	_drawer_rect = Rect2(Vector2(c.x - DRAWER_WIDTH * 0.5, _island_rect.position.y), Vector2(DRAWER_WIDTH, ISLAND_HEIGHT))

	# 8 clockwise waypoints starting from lower straight going left -> up -> right -> down
	var top_y: float = (_track_rect.position.y + _island_rect.position.y) * 0.5
	var bot_y: float = (_track_rect.end.y + _island_rect.end.y) * 0.5
	var left_x: float = (_track_rect.position.x + _island_rect.position.x) * 0.5
	var right_x: float = (_track_rect.end.x + _island_rect.end.x) * 0.5
	_waypoints = [
		Vector2(c.x + 260.0, bot_y), # 0: start/finish line approach -> right
		Vector2(right_x, bot_y),     # 1: bottom-right hairpin entry
		Vector2(right_x, top_y),     # 2: top-right hairpin exit
		Vector2(c.x + 180.0, top_y), # 3: top straight right
		Vector2(c.x - 180.0, top_y), # 4: top straight left
		Vector2(left_x, top_y),      # 5: top-left hairpin entry
		Vector2(left_x, bot_y),      # 6: bottom-left hairpin exit
		Vector2(c.x - 120.0, bot_y), # 7: lower straight finish approach
	]

	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		var row: int = i % 2
		var col: int = int(i / 2)
		var sx: float = c.x - 40.0 - float(col) * 86.0
		var sy: float = bot_y + (-42.0 if row == 0 else 42.0)
		var spos := Vector2(sx, sy)

		var mover := TopdownMover.new()
		mover.move_speed = CAR_SPEED
		mover.accel = 2100.0
		mover.friction = 1400.0
		mover.knockback_decay = 7.0

		var rig: CharacterRig = spawn_character_rig(seat, spos)
		rig.visual_scale = 0.96

		_players[sidx] = {
			"seat_index": sidx,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"mover": mover,
			"color": Palette.get_character(str(seat.get("character_id", "bolt"))).color,
			"pos": spos,
			"facing": Vector2.RIGHT,
			"boost_cd": 0.0,
			"next_cp": 0,
			"laps": 0,
			"lane_off": rng.randf_range(-46.0, 46.0),
		}

	_sync_rigs()
	queue_redraw()


func _on_minigame_start() -> void:
	for sidx in _seat_order:
		(_players[sidx]["rig"] as CharacterRig).trigger_squash(Vector2(1.16, 0.86))


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_fx.step(delta)

	var in_final: bool = _elapsed >= MAIN_RACE_DURATION
	_step_drawer(delta, in_final)
	_step_players(delta, in_final)
	_separate_players()
	_sync_rigs()
	queue_redraw()


func _on_minigame_time_up() -> void:
	var sort_keys: Dictionary = {}
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var wp: Vector2 = _waypoints[int(p["next_cp"])]
		var inv_dist: float = 10000.0 - (p["pos"] as Vector2).distance_to(wp)
		sort_keys[sidx] = [float(scores.get(sidx, 0)), inv_dist]
	finish_with_sort_keys(sort_keys)


func _step_drawer(delta: float, in_final: bool) -> void:
	var was_open: bool = _drawer_open
	var mult: float = FINAL_DRAWER_MULT if in_final else 1.0
	_drawer_clock = fposmod(_drawer_clock + delta * mult, DRAWER_CYCLE_SEC)
	var open_start: float = DRAWER_CYCLE_SEC - DRAWER_OPEN_SEC
	_drawer_open = _drawer_clock >= open_start
	_drawer_warn = _drawer_open and (_drawer_clock >= DRAWER_CYCLE_SEC - DRAWER_WARN_SEC)

	if _drawer_open and not was_open:
		_fx.callout(_drawer_rect.get_center(), "SHORTCUT OPEN!", Palette.MUSTARD, 0.9)
	elif was_open and not _drawer_open:
		# Cleanly eject any racer still inside the closing drawer onto the nearer straightaway
		for sidx in _seat_order:
			var p: Dictionary = _players[sidx]
			var pos: Vector2 = p["pos"]
			if _island_rect.grow(PLAYER_RADIUS).has_point(pos):
				if pos.y < _island_rect.get_center().y:
					pos.y = _island_rect.position.y - PLAYER_RADIUS - 4.0
				else:
					pos.y = _island_rect.end.y + PLAYER_RADIUS + 4.0
				p["pos"] = pos


func _step_players(delta: float, in_final: bool) -> void:
	var cd: float = BOOST_COOLDOWN * (0.82 if in_final else 1.0)
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		p["boost_cd"] = maxf(0.0, float(p["boost_cd"]) - delta)
		var mover: TopdownMover = p["mover"]

		var inp: Dictionary = _read_player_input(p)
		var mv: Vector2 = inp["move"]
		if mv.length() > 0.12:
			p["facing"] = mv.normalized()

		if bool(inp["boost"]) and float(p["boost_cd"]) <= 0.0:
			var bdir: Vector2 = mv.normalized() if mv.length() > 0.15 else (p["facing"] as Vector2)
			mover.apply_impulse(bdir * BOOST_IMPULSE)
			p["boost_cd"] = cd
			(p["rig"] as CharacterRig).trigger_squash(Vector2(1.28, 0.76))
			_fx.ring(p["pos"], 32.0, Palette.MUSTARD, 0.22)

		var pos: Vector2 = (p["pos"] as Vector2) + mover.step(mv, delta)
		pos = _collide_track(pos)
		p["pos"] = pos

		# Check shortcut passage (cutting from top straight straight down through open drawer skips cp 5,6)
		var next_cp: int = int(p["next_cp"])
		if _drawer_open and _drawer_rect.has_point(pos) and (next_cp == 4 or next_cp == 5 or next_cp == 6):
			var skipped: int = 7 - next_cp
			p["next_cp"] = 7
			add_seat_score(sidx, skipped * CHECKPOINT_POINT)
			_fx.callout(pos - Vector2(0, 32), "SHORTCUT!", Palette.MUSTARD, 0.75)
			next_cp = 7

		if pos.distance_to(_waypoints[next_cp]) <= 135.0:
			var completed_lap: bool = next_cp == CHECKPOINT_COUNT - 1
			p["next_cp"] = (next_cp + 1) % CHECKPOINT_COUNT
			add_seat_score(sidx, CHECKPOINT_POINT + (LAP_BONUS if completed_lap else 0))
			if completed_lap:
				p["laps"] = int(p["laps"]) + 1
				(p["rig"] as CharacterRig).trigger_squash(Vector2(0.84, 1.24))
				_fx.ring(pos, 52.0, Palette.DARK_TEAL, 0.3)
				_fx.callout(pos - Vector2(0, 38), "P%d LAP %d!" % [sidx + 1, int(p["laps"])], Palette.DARK_TEAL, 0.9)


func _collide_track(pos: Vector2) -> Vector2:
	pos.x = clampf(pos.x, _track_rect.position.x + PLAYER_RADIUS, _track_rect.end.x - PLAYER_RADIUS)
	pos.y = clampf(pos.y, _track_rect.position.y + PLAYER_RADIUS, _track_rect.end.y - PLAYER_RADIUS)

	# Push out of cutting board island (unless passing through open center drawer!)
	if _drawer_open and pos.x >= _drawer_rect.position.x + PLAYER_RADIUS * 0.7 and pos.x <= _drawer_rect.end.x - PLAYER_RADIUS * 0.7:
		return pos
	var blocks: Array[Rect2] = []
	if _drawer_open:
		blocks.append(Rect2(_island_rect.position, Vector2(_drawer_rect.position.x - _island_rect.position.x, ISLAND_HEIGHT)))
		blocks.append(Rect2(Vector2(_drawer_rect.end.x, _island_rect.position.y), Vector2(_island_rect.end.x - _drawer_rect.end.x, ISLAND_HEIGHT)))
	else:
		blocks.append(_island_rect)

	for b in blocks:
		var closest := Vector2(clampf(pos.x, b.position.x, b.end.x), clampf(pos.y, b.position.y, b.end.y))
		var diff: Vector2 = pos - closest
		var dist: float = diff.length()
		if dist < PLAYER_RADIUS:
			if dist > 0.001:
				pos = closest + (diff / dist) * PLAYER_RADIUS
			else:
				var dl: float = absf(pos.x - b.position.x)
				var dr: float = absf(b.end.x - pos.x)
				var dt: float = absf(pos.y - b.position.y)
				var db: float = absf(b.end.y - pos.y)
				var m: float = minf(minf(dl, dr), minf(dt, db))
				if m == dt:
					pos.y = b.position.y - PLAYER_RADIUS
				elif m == db:
					pos.y = b.end.y + PLAYER_RADIUS
				elif m == dl:
					pos.x = b.position.x - PLAYER_RADIUS
				else:
					pos.x = b.end.x + PLAYER_RADIUS
	return pos


func _separate_players() -> void:
	var min_d: float = PLAYER_RADIUS * 1.8
	for i in range(_seat_order.size()):
		var a: Dictionary = _players[_seat_order[i]]
		for j in range(i + 1, _seat_order.size()):
			var b: Dictionary = _players[_seat_order[j]]
			var d: Vector2 = (b["pos"] as Vector2) - (a["pos"] as Vector2)
			var dist: float = d.length()
			if dist < min_d:
				var n: Vector2 = d / dist if dist > 0.01 else Vector2.RIGHT
				var push: float = (min_d - dist) * 0.5
				a["pos"] = _collide_track((a["pos"] as Vector2) - n * push)
				b["pos"] = _collide_track((b["pos"] as Vector2) + n * push)
				(a["mover"] as TopdownMover).apply_impulse(-n * BUMP_PUSH * 0.35)
				(b["mover"] as TopdownMover).apply_impulse(n * BUMP_PUSH * 0.35)


func _read_player_input(p: Dictionary) -> Dictionary:
	var sidx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return {
			"move": get_seat_move_vector(sidx),
			"boost": is_seat_just_pressed(sidx, "confirm"),
		}
	return bot_play(sidx, _compute_bot_input(p))


func _compute_bot_input(p: Dictionary) -> Dictionary:
	var pos: Vector2 = p["pos"]
	var next_cp: int = int(p["next_cp"])
	var target: Vector2 = _waypoints[next_cp]
	if _drawer_open and not _drawer_warn and (next_cp == 4 or next_cp == 5):
		target = _drawer_rect.get_center() + Vector2(0.0, 50.0)
	else:
		var to_c: Vector2 = (_track_rect.get_center() - target).normalized()
		target += to_c * float(p["lane_off"]) * 0.55

	var dir: Vector2 = target - pos
	var want_boost: bool = dir.length() > 160.0 and (next_cp in [0, 3, 4, 7] or (_drawer_open and next_cp == 4))
	return {"move": dir.normalized() if dir.length() > 10.0 else Vector2.RIGHT, "boost": want_boost}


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

	var inner := Rect2(_track_rect.position + _fx.shake_offset, _track_rect.size)
	draw_rect(inner.grow(WALL_PAD), Palette.NAVY, true)
	draw_rect(inner, Palette.PAPER, true)

	# Subtle checkered start/finish stripe on bottom straight
	var sf_x: float = inner.get_center().x + 40.0
	var sf_y0: float = _island_rect.end.y + _fx.shake_offset.y
	var sf_h: float = inner.end.y - sf_y0
	var sq: float = 22.0
	var rows: int = int(ceil(sf_h / sq))
	for r in range(rows):
		for c in range(2):
			if (r + c) % 2 == 0:
				var cell := Rect2(Vector2(sf_x + float(c) * sq, sf_y0 + float(r) * sq), Vector2(sq, sq)).intersection(Rect2(Vector2(sf_x, sf_y0), Vector2(sq * 2.0, sf_h)))
				draw_rect(cell, Palette.NAVY, true)

	# Center Cutting Board Island
	var isl := Rect2(_island_rect.position + _fx.shake_offset, _island_rect.size)
	draw_rect(isl, Palette.DARK_TEAL, true)
	draw_rect(isl, Palette.NAVY, false, 5.0)
	draw_string(font, Vector2(isl.position.x + 22.0, isl.get_center().y + 10.0), "KITCHEN CIRCUIT", HORIZONTAL_ALIGNMENT_LEFT, 290.0, 26, Palette.PAPER)
	draw_string(font, Vector2(isl.end.x - 310.0, isl.get_center().y + 10.0), "RACE RIGHT ->", HORIZONTAL_ALIGNMENT_RIGHT, 290.0, 24, Palette.MUSTARD)

	# Cutlery Drawer Shortcut across center of island
	var dr := Rect2(_drawer_rect.position + _fx.shake_offset, _drawer_rect.size)
	if _drawer_open:
		var flash: bool = _drawer_warn and sin(_elapsed * TAU * flash_hz(DRAWER_WARN_HZ)) >= 0.0
		draw_rect(dr, Palette.RED if flash else Palette.MUSTARD, true)
		draw_rect(dr, Palette.NAVY, false, 4.0)
		draw_string(font, Vector2(dr.position.x, dr.get_center().y + 8.0), "CLOSING!" if _drawer_warn else "SHORTCUT", HORIZONTAL_ALIGNMENT_CENTER, dr.size.x, 24, Palette.PAPER if flash else Palette.NAVY)
	else:
		draw_rect(dr, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.25), true)
		draw_rect(dr, Palette.NAVY, false, 3.0)
		draw_string(font, Vector2(dr.position.x, dr.get_center().y + 8.0), "DRAWER", HORIZONTAL_ALIGNMENT_CENTER, dr.size.x, 22, Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.65))

	# Racer bumper rings on floor
	for sidx in _seat_order:
		var p: Dictionary = _players[sidx]
		var pos: Vector2 = (p["pos"] as Vector2) + _fx.shake_offset
		draw_arc(pos + Vector2(0.0, 32.0), 38.0, 0.0, TAU, 20, p["color"], 5.0)
		draw_arc(pos + Vector2(0.0, 32.0), 41.0, 0.0, TAU, 20, Palette.NAVY, 2.0)

	draw_rect(inner, Palette.NAVY, false, 4.5)
