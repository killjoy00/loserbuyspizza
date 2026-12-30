extends MinigameBase
class_name MinigameLateCheckout
## #8 Late Checkout!
## Spec: docs/games/008_late_checkout.md
## Blend in with strolling hotel guests walking toward the exit.
## Hold B to sprint whenever you dare; tap A for your one freeze shot.

enum PlayerState {
	BLENDING,
	FROZEN,
	CHECKED_OUT,
}

const MIN_PLAYERS: int = 3
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 60.0
const LAST_CALL_SEC: float = 15.0
const BLEND_PHASE_DURATION: float = ROUND_DURATION - LAST_CALL_SEC
const POST_FIRST_CHECKOUT_SEC: float = 12.0
const BELL_FLASH_HZ: float = 2.0

const LOBBY_INNER_WIDTH: float = 1520.0
const LOBBY_INNER_HEIGHT: float = 720.0
const WALL_PAD: float = 20.0
const ARENA_WIDTH: float = LOBBY_INNER_WIDTH + 2.0 * WALL_PAD
const ARENA_HEIGHT: float = LOBBY_INNER_HEIGHT + 2.0 * WALL_PAD
const START_ZONE_WIDTH: float = 240.0
const EXIT_ZONE_WIDTH: float = 140.0
const CHARACTER_RADIUS: float = 36.0

const NPC_GUEST_COUNT: int = 18
const WALK_SPEED: float = 115.0
const RUN_SPEED: float = 295.0
const LAST_CALL_NPC_MULT: float = 1.25
const FREEZE_USES_PER_ROUND: int = 1
const FREEZE_RANGE: float = 175.0
const FREEZE_DURATION: float = 3.0
const MAX_PROGRESS_SCORE: int = 100

const BOT_SUSPECT_SPEED_RATIO: float = 1.35
const BOT_SPRINT_MIN_PROGRESS: float = 0.48
const BOT_SPRINT_MAX_PROGRESS: float = 0.82

var _lobby_rect: Rect2 = Rect2(200, 160, LOBBY_INNER_WIDTH, LOBBY_INNER_HEIGHT)
var _start_x: float = 260.0
var _exit_x: float = 1580.0
var _elapsed: float = 0.0
var _first_checkout_time: float = -1.0
var _checkout_count: int = 0

var _seat_order: Array[int] = []
var _players: Dictionary = {} # seat_idx -> dict
var _npcs: Array[Dictionary] = []

var _fx_layer: Node2D
var _bursts: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x008C4EC
	_elapsed = 0.0
	_first_checkout_time = -1.0
	_checkout_count = 0
	_seat_order.clear()
	_players.clear()
	_npcs.clear()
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
		play.position.x + (play.size.x - LOBBY_INNER_WIDTH) * 0.5,
		play.position.y + (play.size.y - LOBBY_INNER_HEIGHT) * 0.5
	)
	_lobby_rect = Rect2(origin, Vector2(LOBBY_INNER_WIDTH, LOBBY_INNER_HEIGHT))
	_start_x = _lobby_rect.position.x + 56.0
	_exit_x = _lobby_rect.end.x - EXIT_ZONE_WIDTH

	# Collect cast IDs so NPCs blend seamlessly with active players
	var cast_ids: Array[String] = []
	for c in Palette.get_all_characters():
		cast_ids.append(c.id)
	if cast_ids.is_empty():
		cast_ids = ["bolt", "chill", "spike", "ace", "diva", "gus", "chip", "vex"]

	# Build mixed left-zone spawn slots for players + initial crowd
	var total_start_slots: int = active_seats.size() + 6
	var start_positions: Array[Vector2] = []
	for i in range(total_start_slots):
		var sx: float = rng.randf_range(_lobby_rect.position.x + 56.0, _lobby_rect.position.x + START_ZONE_WIDTH)
		var sy: float = rng.randf_range(_lobby_rect.position.y + 84.0, _lobby_rect.end.y - 68.0)
		start_positions.append(Vector2(sx, sy))
	for i in range(start_positions.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2 = start_positions[i]
		start_positions[i] = start_positions[j]
		start_positions[j] = tmp

	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var seat_idx: int = int(seat["seat_index"])
		_seat_order.append(seat_idx)
		var spos: Vector2 = start_positions[i]

		var rig: CharacterRig = CHARACTER_RIG_SCENE.instantiate() as CharacterRig
		add_child(rig)
		rig.position = spos
		rig.configure(str(seat.get("character_id", "bolt")), seat_idx, false, 0.96)

		_players[seat_idx] = {
			"seat_index": seat_idx,
			"is_bot": bool(seat.get("is_bot", false)),
			"rig": rig,
			"state": PlayerState.BLENDING,
			"pos": spos,
			"vel": Vector2.ZERO,
			"facing": Vector2.RIGHT,
			"speed_now": 0.0,
			"freeze_uses": FREEZE_USES_PER_ROUND,
			"freeze_timer": 0.0,
			"finish_time": 9999.0,
			"finish_rank": 0,
			"dust_cd": 0.0,
			"bot_sprint_at": rng.randf_range(BOT_SPRINT_MIN_PROGRESS, BOT_SPRINT_MAX_PROGRESS),
			"bot_pause_timer": rng.randf_range(1.2, 4.0),
			"bot_pausing": false,
			"bot_lane_y": rng.randf_range(_lobby_rect.position.y + 92.0, _lobby_rect.end.y - 72.0),
		}

	# Spawn NPC hotel guests across the lobby
	for i in range(NPC_GUEST_COUNT):
		var nx: float
		var ny: float
		if i < 6 and (active_seats.size() + i) < start_positions.size():
			nx = start_positions[active_seats.size() + i].x
			ny = start_positions[active_seats.size() + i].y
		else:
			nx = rng.randf_range(_lobby_rect.position.x + 80.0, _exit_x - 80.0)
			ny = rng.randf_range(_lobby_rect.position.y + 84.0, _lobby_rect.end.y - 68.0)

		var cid: String = cast_ids[rng.randi_range(0, cast_ids.size() - 1)]
		var rig: CharacterRig = CHARACTER_RIG_SCENE.instantiate() as CharacterRig
		add_child(rig)
		rig.position = Vector2(nx, ny)
		rig.configure(cid, -1, false, 0.96)

		_npcs.append({
			"rig": rig,
			"pos": Vector2(nx, ny),
			"vel": Vector2(WALK_SPEED, 0.0),
			"target_y": ny,
			"pause_timer": rng.randf_range(1.5, 5.5),
			"pausing": false,
			"weave_phase": rng.randf_range(0.0, TAU),
		})

	_sync_rigs()
	queue_redraw()
	_fx_layer.queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	var rank: int = int(_players[seat_index]["finish_rank"])
	if rank == 0:
		return
	_checkout_count -= 1
	for p in _players.values(): # everyone who got out after them moves up one
		if int(p["finish_rank"]) > rank:
			p["finish_rank"] = int(p["finish_rank"]) - 1

func _on_minigame_start() -> void:
	pass


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_step_fx(delta)

	var in_last_call: bool = _elapsed >= BLEND_PHASE_DURATION
	_step_npcs(delta, in_last_call)
	_step_players(delta, in_last_call)
	_sync_rigs()

	queue_redraw()
	_fx_layer.queue_redraw()

	if _checkout_count >= _seat_order.size():
		_finish_round()
	elif _first_checkout_time >= 0.0 and (_elapsed - _first_checkout_time) >= POST_FIRST_CHECKOUT_SEC:
		_finish_round()


func _on_minigame_time_up() -> void:
	_finish_round()


func _step_npcs(delta: float, in_last_call: bool) -> void:
	var pace: float = WALK_SPEED * (LAST_CALL_NPC_MULT if in_last_call else 1.0)
	for npc in _npcs:
		npc["pause_timer"] = float(npc["pause_timer"]) - delta
		if float(npc["pause_timer"]) <= 0.0:
			var was_pausing: bool = bool(npc["pausing"])
			npc["pausing"] = not was_pausing and (not in_last_call)
			npc["pause_timer"] = rng.randf_range(0.55, 1.35) if bool(npc["pausing"]) else rng.randf_range(2.2, 5.2)
			if not bool(npc["pausing"]):
				npc["target_y"] = clampf(float((npc["pos"] as Vector2).y) + rng.randf_range(-110.0, 110.0), _lobby_rect.position.y + 84.0, _lobby_rect.end.y - 68.0)

		if bool(npc["pausing"]):
			npc["vel"] = Vector2.ZERO
			continue

		var pos: Vector2 = npc["pos"]
		var dy: float = clampf(float(npc["target_y"]) - pos.y, -48.0, 48.0)
		var dir := Vector2(1.0, dy * 0.008).normalized()
		var vel: Vector2 = dir * pace
		npc["vel"] = vel
		pos += vel * delta
		if pos.x > _lobby_rect.end.x - 36.0:
			pos.x = _lobby_rect.position.x + 48.0
			pos.y = rng.randf_range(_lobby_rect.position.y + 84.0, _lobby_rect.end.y - 68.0)
			npc["target_y"] = pos.y
		pos.y = clampf(pos.y, _lobby_rect.position.y + 72.0, _lobby_rect.end.y - 60.0)
		npc["pos"] = pos


func _step_players(delta: float, in_last_call: bool) -> void:
	# Gather freeze-shot triggers first so simultaneous shots resolve on the same tick
	var pending_shots: Array[int] = []

	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		var st: int = int(p["state"])
		if st == PlayerState.CHECKED_OUT:
			p["vel"] = Vector2.ZERO
			p["speed_now"] = 0.0
			continue
		if st == PlayerState.FROZEN:
			p["vel"] = Vector2.ZERO
			p["speed_now"] = 0.0
			p["freeze_timer"] = float(p["freeze_timer"]) - delta
			if float(p["freeze_timer"]) <= 0.0:
				p["state"] = PlayerState.BLENDING
				var rig: CharacterRig = p["rig"]
				rig.show_seat_tag = false
				rig.set_pose("idle")
			continue

		var inp: Dictionary = _read_player_input(p, delta, in_last_call)
		var move_vec: Vector2 = inp["move"]
		var sprinting: bool = bool(inp["sprint"])
		var want_freeze: bool = bool(inp["freeze"])

		if move_vec.length() > 0.12:
			p["facing"] = move_vec.normalized()

		var max_spd: float = RUN_SPEED if sprinting else WALK_SPEED
		var vel: Vector2 = move_vec.limit_length(1.0) * max_spd
		p["vel"] = vel
		p["speed_now"] = vel.length()

		var pos: Vector2 = (p["pos"] as Vector2) + vel * delta
		pos.x = clampf(pos.x, _lobby_rect.position.x + 48.0, _lobby_rect.end.x - 42.0)
		pos.y = clampf(pos.y, _lobby_rect.position.y + 72.0, _lobby_rect.end.y - 60.0)
		p["pos"] = pos

		if sprinting and vel.length() > WALK_SPEED * 1.3:
			p["dust_cd"] = float(p["dust_cd"]) - delta
			if float(p["dust_cd"]) <= 0.0:
				p["dust_cd"] = 0.14
				_bursts.append({
					"pos": pos + Vector2(0.0, 44.0),
					"radius": 18.0,
					"age": 0.0,
					"max_age": 0.28,
					"color": Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.35),
				})

		if want_freeze and int(p["freeze_uses"]) > 0:
			pending_shots.append(seat_idx)

		# Update live progress % on SeatPlate
		var prog: float = clampf((pos.x - _start_x) / maxf(1.0, _exit_x - _start_x), 0.0, 1.0)
		var pct: int = clampi(int(round(prog * float(MAX_PROGRESS_SCORE))), 0, MAX_PROGRESS_SCORE)
		if pct != int(scores.get(seat_idx, 0)):
			set_seat_score(seat_idx, pct)

		# Check exit crossing
		if pos.x >= _exit_x:
			p["state"] = PlayerState.CHECKED_OUT
			p["finish_time"] = _elapsed
			_checkout_count += 1
			p["finish_rank"] = _checkout_count
			if _first_checkout_time < 0.0:
				_first_checkout_time = _elapsed
			set_seat_score(seat_idx, MAX_PROGRESS_SCORE)
			var rig: CharacterRig = p["rig"]
			rig.show_seat_tag = true
			rig.set_pose("win")
			rig.trigger_squash(Vector2(0.84, 1.24))
			_callouts.append({
				"pos": pos - Vector2(0.0, 56.0),
				"text": "P%d OUT!" % (seat_idx + 1),
				"color": Palette.DARK_TEAL,
				"age": 0.0,
				"max_age": 1.15,
			})

	# Resolve all freeze shots on the same tick
	for shooter_idx in pending_shots:
		_fire_freeze_shot(shooter_idx)


func _read_player_input(p: Dictionary, delta: float, in_last_call: bool) -> Dictionary:
	var seat_idx: int = int(p["seat_index"])
	if not bool(p["is_bot"]):
		return {
			"move": get_seat_move_vector(seat_idx),
			"sprint": is_seat_held(seat_idx, "cancel"),
			"freeze": is_seat_just_pressed(seat_idx, "confirm"),
		}
	return bot_play(seat_idx, _compute_bot_input(p, delta, in_last_call), ["sprint"])


func _compute_bot_input(p: Dictionary, delta: float, in_last_call: bool) -> Dictionary:
	var my_seat: int = int(p["seat_index"])
	var pos: Vector2 = p["pos"]
	var prog: float = clampf((pos.x - _start_x) / maxf(1.0, _exit_x - _start_x), 0.0, 1.0)

	var want_freeze: bool = false
	if int(p["freeze_uses"]) > 0:
		for other_idx in _seat_order:
			if other_idx == my_seat:
				continue
			var o: Dictionary = _players[other_idx]
			if int(o["state"]) != PlayerState.BLENDING:
				continue
			if float(o["speed_now"]) > WALK_SPEED * BOT_SUSPECT_SPEED_RATIO and pos.distance_to(o["pos"]) <= FREEZE_RANGE * 0.92:
				want_freeze = true
				p["facing"] = ((o["pos"] as Vector2) - pos).normalized()
				break

	var sprinting: bool = in_last_call or _first_checkout_time >= 0.0 or prog >= float(p["bot_sprint_at"])
	if not sprinting:
		p["bot_pause_timer"] = float(p["bot_pause_timer"]) - delta
		if float(p["bot_pause_timer"]) <= 0.0:
			p["bot_pausing"] = not bool(p["bot_pausing"])
			p["bot_pause_timer"] = rng.randf_range(0.45, 0.95) if bool(p["bot_pausing"]) else rng.randf_range(2.0, 4.4)
		if bool(p["bot_pausing"]):
			return {"move": Vector2.ZERO, "sprint": false, "freeze": want_freeze}

	var dy: float = clampf(float(p["bot_lane_y"]) - pos.y, -40.0, 40.0)
	var move_dir := Vector2(1.0, dy * 0.008).normalized()
	return {
		"move": move_dir,
		"sprint": sprinting,
		"freeze": want_freeze,
	}


func _fire_freeze_shot(shooter_idx: int) -> void:
	var shooter: Dictionary = _players[shooter_idx]
	if int(shooter["freeze_uses"]) <= 0:
		return
	shooter["freeze_uses"] = int(shooter["freeze_uses"]) - 1

	var spos: Vector2 = shooter["pos"]
	var best_rival: int = -1
	var best_rival_d: float = FREEZE_RANGE
	for other_idx in _seat_order:
		if other_idx == shooter_idx:
			continue
		var o: Dictionary = _players[other_idx]
		if int(o["state"]) != PlayerState.BLENDING:
			continue
		var d: float = spos.distance_to(o["pos"])
		if d < best_rival_d:
			best_rival_d = d
			best_rival = other_idx

	var best_npc_pos := Vector2.ZERO
	var best_npc_d: float = FREEZE_RANGE
	for npc in _npcs:
		var d: float = spos.distance_to(npc["pos"])
		if d < best_npc_d:
			best_npc_d = d
			best_npc_pos = npc["pos"]

	if best_rival >= 0 and best_rival_d <= best_npc_d:
		var victim: Dictionary = _players[best_rival]
		victim["state"] = PlayerState.FROZEN
		victim["freeze_timer"] = FREEZE_DURATION
		var rig: CharacterRig = victim["rig"]
		rig.show_seat_tag = true
		rig.set_pose("loss")
		rig.trigger_squash(Vector2(1.26, 0.76))
		_bursts.append({"pos": victim["pos"], "radius": 66.0, "age": 0.0, "max_age": 0.36, "color": Palette.LIGHT_TEAL})
		_callouts.append({"pos": (victim["pos"] as Vector2) - Vector2(0.0, 56.0), "text": "FROZEN!", "color": Palette.LIGHT_TEAL, "age": 0.0, "max_age": 1.0})
	elif best_npc_d < FREEZE_RANGE:
		_bursts.append({"pos": best_npc_pos, "radius": 44.0, "age": 0.0, "max_age": 0.30, "color": Palette.MUSTARD})
		_callouts.append({"pos": best_npc_pos - Vector2(0.0, 52.0), "text": "GUEST!", "color": Palette.NAVY, "age": 0.0, "max_age": 0.90})
	else:
		_callouts.append({"pos": spos - Vector2(0.0, 52.0), "text": "MISS!", "color": Palette.RED, "age": 0.0, "max_age": 0.80})


func _finish_round() -> void:
	var sort_keys: Dictionary = {}
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		var checked_out: float = 1.0 if int(p["state"]) == PlayerState.CHECKED_OUT else 0.0
		var inv_time: float = -float(p["finish_time"]) if checked_out > 0.5 else 0.0
		var x_prog: float = float((p["pos"] as Vector2).x)
		sort_keys[seat_idx] = [checked_out, inv_time, x_prog]
	finish_with_sort_keys(sort_keys)


func _step_fx(delta: float) -> void:
	for b in _bursts:
		b["age"] = float(b["age"]) + delta
	_bursts = _bursts.filter(func(b) -> bool: return float(b["age"]) < float(b["max_age"]))

	for c in _callouts:
		c["age"] = float(c["age"]) + delta
	_callouts = _callouts.filter(func(c) -> bool: return float(c["age"]) < float(c["max_age"]))


func _sync_rigs() -> void:
	for npc in _npcs:
		var rig: CharacterRig = npc["rig"]
		var pos: Vector2 = npc["pos"]
		rig.position = pos
		rig.z_index = ArenaController.character_z(pos.y)

	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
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

	var outer: Rect2 = _lobby_rect.grow(WALL_PAD)
	draw_rect(outer, Palette.NAVY, true)
	draw_rect(_lobby_rect, Palette.PAPER, true)

	# Art-deco hotel carpet runner stripes
	var stripe_h: float = _lobby_rect.size.y / 6.0
	for i in range(6):
		if i % 2 == 0:
			var sr := Rect2(Vector2(_lobby_rect.position.x, _lobby_rect.position.y + float(i) * stripe_h), Vector2(_lobby_rect.size.x, stripe_h))
			draw_rect(sr, Color(Palette.MUSTARD.r, Palette.MUSTARD.g, Palette.MUSTARD.b, 0.10), true)

	# Left elevator bay strip
	var elev_rect := Rect2(_lobby_rect.position, Vector2(START_ZONE_WIDTH, _lobby_rect.size.y))
	draw_rect(elev_rect, Color(Palette.DARK_TEAL.r, Palette.DARK_TEAL.g, Palette.DARK_TEAL.b, 0.10), true)
	draw_line(Vector2(elev_rect.end.x, _lobby_rect.position.y), Vector2(elev_rect.end.x, _lobby_rect.end.y), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.25), 3.0)
	draw_string(font, Vector2(elev_rect.position.x, elev_rect.position.y + 34.0), "ELEVATORS", HORIZONTAL_ALIGNMENT_CENTER, elev_rect.size.x, 26, Palette.DARK_TEAL)

	# Right Checkout exit mat
	var exit_rect := Rect2(Vector2(_exit_x, _lobby_rect.position.y), Vector2(EXIT_ZONE_WIDTH, _lobby_rect.size.y))
	var in_last_call: bool = _elapsed >= BLEND_PHASE_DURATION
	var bell_flash: bool = in_last_call and sin(_elapsed * TAU * flash_hz(BELL_FLASH_HZ)) >= 0.0
	var exit_bg: Color = Color(Palette.RED.r, Palette.RED.g, Palette.RED.b, 0.28 if bell_flash else 0.16)
	draw_rect(exit_rect, exit_bg, true)
	draw_line(Vector2(_exit_x, _lobby_rect.position.y), Vector2(_exit_x, _lobby_rect.end.y), Palette.RED, 6.0)
	draw_string(font, Vector2(exit_rect.position.x, exit_rect.position.y + 34.0), "CHECKOUT", HORIZONTAL_ALIGNMENT_CENTER, exit_rect.size.x, 28, Palette.RED)

	# Distance guide ticks across carpet
	for pct in [25, 50, 75]:
		var gx: float = lerpf(_start_x, _exit_x, float(pct) / 100.0)
		draw_line(Vector2(gx, _lobby_rect.position.y + 46.0), Vector2(gx, _lobby_rect.end.y - 16.0), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.10), 2.0)

	# Banner for LAST CALL or post-first-checkout countdown
	if _first_checkout_time >= 0.0:
		var rem: float = maxf(0.0, POST_FIRST_CHECKOUT_SEC - (_elapsed - _first_checkout_time))
		var b_rect := Rect2(Vector2(_lobby_rect.get_center().x - 190.0, _lobby_rect.position.y + 10.0), Vector2(380.0, 40.0))
		draw_rect(b_rect, Palette.RED, true)
		draw_rect(b_rect, Palette.NAVY, false, 3.0)
		draw_string(font, Vector2(b_rect.position.x, b_rect.position.y + 30.0), "DOORS CLOSING: %.1fs" % rem, HORIZONTAL_ALIGNMENT_CENTER, b_rect.size.x, 26, Palette.PAPER)
	elif in_last_call:
		var b_rect := Rect2(Vector2(_lobby_rect.get_center().x - 160.0, _lobby_rect.position.y + 10.0), Vector2(320.0, 40.0))
		draw_rect(b_rect, Palette.RED if bell_flash else Palette.MUSTARD, true)
		draw_rect(b_rect, Palette.NAVY, false, 3.0)
		draw_string(font, Vector2(b_rect.position.x, b_rect.position.y + 30.0), "LAST CALL!", HORIZONTAL_ALIGNMENT_CENTER, b_rect.size.x, 28, Palette.PAPER if bell_flash else Palette.NAVY)

	draw_rect(_lobby_rect, Palette.NAVY, false, 4.5)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()

	# Frost spotlight rings around frozen rivals
	for seat_idx in _seat_order:
		var p: Dictionary = _players[seat_idx]
		if int(p["state"]) == PlayerState.FROZEN:
			var pos: Vector2 = p["pos"]
			_fx_layer.draw_circle(pos + Vector2(0.0, 32.0), 54.0, Color(Palette.LIGHT_TEAL.r, Palette.LIGHT_TEAL.g, Palette.LIGHT_TEAL.b, 0.28))
			_fx_layer.draw_arc(pos + Vector2(0.0, 32.0), 54.0, 0.0, TAU, 28, Palette.LIGHT_TEAL, 5.0)
			_fx_layer.draw_string(font, pos + Vector2(-50.0, -96.0), "%.1fs" % float(p["freeze_timer"]), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 26, Palette.NAVY)

	for b in _bursts:
		var t: float = clampf(float(b["age"]) / float(b["max_age"]), 0.0, 1.0)
		var col: Color = b["color"]
		col.a = col.a * (1.0 - t)
		var r: float = lerpf(10.0, float(b["radius"]) * 1.35, t)
		_fx_layer.draw_arc(b["pos"], r, 0.0, TAU, 20, col, 4.5 * (1.0 - t))

	for c in _callouts:
		var t: float = clampf(float(c["age"]) / float(c["max_age"]), 0.0, 1.0)
		var col: Color = c["color"]
		col.a = 1.0 - smoothstep(0.6, 1.0, t)
		var pos: Vector2 = (c["pos"] as Vector2) + Vector2(0.0, -40.0 * t)
		_fx_layer.draw_string(font, pos - Vector2(80.0, 0.0), str(c["text"]), HORIZONTAL_ALIGNMENT_CENTER, 160.0, 32, col)
