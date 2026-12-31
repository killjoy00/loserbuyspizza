extends MinigameBase
class_name MinigameTopHeavy
## #6 Top Heavy!
## Spec: docs/games/006_top_heavy.md
## Build one wobbling furniture tower per pair (or solo at 2p / odd counts).
## One partner drops odd-shaped furniture while the other slides the wheeled cart;
## swap jobs every 3 pieces. Tallest stable stack at the buzzer wins.

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const ROUND_DURATION: float = 90.0
const FINAL_GUST_SEC: float = 20.0
const MAIN_STACK_DURATION: float = ROUND_DURATION - FINAL_GUST_SEC

const MAX_BAYS: int = 4
const BAY_GAP: float = 24.0
const BAY_WIDTH_4: float = 372.0
const BAY_HEADER_HEIGHT: float = 92.0
const BAY_PLAY_HEIGHT: float = 668.0
const ARENA_WIDTH: float = float(MAX_BAYS) * BAY_WIDTH_4 + float(MAX_BAYS - 1) * BAY_GAP
const ARENA_HEIGHT: float = BAY_HEADER_HEIGHT + BAY_PLAY_HEIGHT

const CART_WIDTH: float = 124.0
const CART_HEIGHT: float = 28.0
const CART_SPEED: float = 290.0
const CRANE_SPEED: float = 260.0
const DROP_GRAVITY: float = 980.0
const PIECES_PER_SWAP: int = 3
const AUTO_DROP_SEC: float = 6.5
const FINAL_AUTO_DROP_SEC: float = 4.5
const TOPPLING_ANGLE_DEG: float = 20.0
const TOPPLE_LOSS_PIECES: int = 3
const WIND_TORQUE: float = 4.8
const CM_PER_PIXEL: float = 0.5

const FURNITURE_CATALOG: Array = [
	{"name": "SOFA", "w": 116.0, "h": 42.0, "color_idx": 0},
	{"name": "FRIDGE", "w": 58.0, "h": 88.0, "color_idx": 1},
	{"name": "TABLE", "w": 106.0, "h": 36.0, "color_idx": 2},
	{"name": "LAMP", "w": 46.0, "h": 76.0, "color_idx": 3},
	{"name": "CRATE", "w": 72.0, "h": 62.0, "color_idx": 2},
]

var _elapsed: float = 0.0
var _piece_queue: Array[int] = []
var _bays: Array[Dictionary] = []
var _seat_order: Array[int] = []
var _rigs: Dictionary = {} # seat_idx -> mini CharacterRig portrait in bay header

var _fx_layer: Node2D
var _callouts: Array[Dictionary] = []


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x0067094
	_elapsed = 0.0
	_piece_queue.clear()
	_bays.clear()
	_seat_order.clear()
	_callouts.clear()

	for child in get_children():
		child.queue_free()
	_rigs.clear()

	z_index = ArenaController.Z_FLOOR
	_fx_layer = Node2D.new()
	_fx_layer.z_index = ArenaController.Z_EFFECTS
	_fx_layer.draw.connect(_draw_fx)
	add_child(_fx_layer)

	# Shared seeded furniture piece sequence so every bay gets identical pieces
	for _i in range(120):
		_piece_queue.append(rng.randi_range(0, FURNITURE_CATALOG.size() - 1))

	var n: int = active_seats.size()
	var use_pairs: bool = (n >= 4 and n % 2 == 0)
	scoring_mode = "Pairs" if use_pairs else "Individual"

	for seat in active_seats:
		_seat_order.append(int(seat["seat_index"]))

	# Group seats into 2..4 bays
	var groups: Array = []
	if use_pairs:
		for i in range(0, n, 2):
			var s0: int = int(active_seats[i]["seat_index"])
			var s1: int = int(active_seats[i + 1]["seat_index"])
			var pid: int = int(i / 2)
			seat_teams[s0] = pid
			seat_teams[s1] = pid
			groups.append([active_seats[i], active_seats[i + 1]])
	elif n == 2:
		seat_teams[int(active_seats[0]["seat_index"])] = 0
		seat_teams[int(active_seats[1]["seat_index"])] = 1
		groups.append([active_seats[0]])
		groups.append([active_seats[1]])
	else:
		# Odd count (3, 5, 7): pair first seats, last seat runs solo; Individual scoring keeps fairness
		for i in range(0, n - 1, 2):
			groups.append([active_seats[i], active_seats[i + 1]])
		groups.append([active_seats[n - 1]])
		for i in range(n):
			seat_teams[int(active_seats[i]["seat_index"])] = i

	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var play: Rect2 = ArenaController.playable_rect(vp, 64.0)
	var bay_count: int = groups.size()
	var bay_w: float = minf(480.0, (ARENA_WIDTH - float(bay_count - 1) * BAY_GAP) / float(bay_count))
	var total_w: float = bay_w * float(bay_count) + BAY_GAP * float(bay_count - 1)
	var start_x: float = play.position.x + (play.size.x - total_w) * 0.5
	var start_y: float = play.position.y + (play.size.y - ARENA_HEIGHT) * 0.5

	for b_i in range(bay_count):
		var grp: Array = groups[b_i]
		var rect := Rect2(Vector2(start_x + float(b_i) * (bay_w + BAY_GAP), start_y), Vector2(bay_w, ARENA_HEIGHT))
		var seat_ids: Array[int] = []
		var is_bots: Array[bool] = []
		for m_i in range(grp.size()):
			var seat: Dictionary = grp[m_i]
			var sidx: int = int(seat["seat_index"])
			seat_ids.append(sidx)
			is_bots.append(bool(seat.get("is_bot", false)))

			var rig: CharacterRig = CHARACTER_RIG_SCENE.instantiate() as CharacterRig
			add_child(rig)
			rig.z_index = ArenaController.Z_FOREGROUND
			var rx: float = rect.position.x + (34.0 if m_i == 0 else rect.size.x - 34.0)
			rig.position = Vector2(rx, rect.position.y + 62.0)
			rig.configure(str(seat.get("character_id", "bolt")), sidx, true, 0.34)
			_rigs[sidx] = rig

		var bay := {
			"index": b_i,
			"rect": rect,
			"seats": seat_ids,
			"is_bots": is_bots,
			"dropper_slot": 0, # index inside seats (0 or 1)
			"drops_since_swap": 0,
			"swap_banner_timer": 0.0,
			"queue_idx": 0,
			"cart_x": rect.get_center().x,
			"cart_vx": 0.0,
			"crane_x": rect.get_center().x + rng.randf_range(-48.0, 48.0),
			"held_piece": {},
			"falling_piece": {},
			"hold_timer": AUTO_DROP_SEC,
			"stack": [], # [{name, w, h, color_idx, offset_x, y_local}]
			"tilt_deg": 0.0,
			"tilt_vel": 0.0,
			"height_cm": 0,
			"peak_cm": 0,
			"bot_aim_err": rng.randf_range(-28.0, 28.0),
		}
		_load_next_piece(bay)
		_bays.append(bay)

	queue_redraw()
	_fx_layer.queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	for bay in _bays:
		var slot: int = (bay["seats"] as Array).find(seat_index)
		if slot == -1:
			continue
		(bay["seats"] as Array).remove_at(slot)
		(bay["is_bots"] as Array).remove_at(slot)
		bay["dropper_slot"] = 0 # a partner left behind does both jobs
	_bays.assign(_bays.filter(func(bay: Dictionary) -> bool: return not (bay["seats"] as Array).is_empty()))
	if scoring_mode == "Pairs":
		scoring_mode = "Individual" # a pair's total would count a lone partner's tower once


func _sides_left() -> int:
	return _bays.size()


func _on_minigame_start() -> void:
	pass


func _on_minigame_tick(delta: float) -> void:
	_elapsed += delta
	_step_fx(delta)

	var in_gust: bool = _elapsed >= MAIN_STACK_DURATION
	var gust_force: float = sin(_elapsed * 1.9) * WIND_TORQUE if in_gust else 0.0

	for bay in _bays:
		_step_bay(bay, delta, in_gust, gust_force)

	queue_redraw()
	_fx_layer.queue_redraw()


func _on_minigame_time_up() -> void:
	var sort_keys: Dictionary = {}
	for bay in _bays:
		var h: float = float(bay["height_cm"])
		var pk: float = float(bay["peak_cm"])
		for sidx in bay["seats"]:
			set_seat_score(int(sidx), int(bay["height_cm"]))
			sort_keys[int(sidx)] = [h, pk]
	if scoring_mode == "Pairs":
		finish_with_current_scores()
	else:
		finish_with_sort_keys(sort_keys)


func _load_next_piece(bay: Dictionary) -> void:
	var qidx: int = int(bay["queue_idx"]) % _piece_queue.size()
	bay["queue_idx"] = int(bay["queue_idx"]) + 1
	var spec: Dictionary = FURNITURE_CATALOG[_piece_queue[qidx]]
	bay["held_piece"] = {
		"name": str(spec["name"]),
		"w": float(spec["w"]),
		"h": float(spec["h"]),
		"color_idx": int(spec["color_idx"]),
	}
	bay["hold_timer"] = FINAL_AUTO_DROP_SEC if _elapsed >= MAIN_STACK_DURATION else AUTO_DROP_SEC
	bay["bot_aim_err"] = rng.randf_range(-28.0, 28.0)


func _step_bay(bay: Dictionary, delta: float, in_gust: bool, gust_force: float) -> void:
	bay["swap_banner_timer"] = maxf(0.0, float(bay["swap_banner_timer"]) - delta)
	var rect: Rect2 = bay["rect"]
	var seats: Array = bay["seats"]
	var is_bots: Array = bay["is_bots"]
	var is_solo: bool = seats.size() == 1
	var d_slot: int = int(bay["dropper_slot"]) % seats.size()
	var s_slot: int = (1 - d_slot) if seats.size() > 1 else 0

	var falling: Dictionary = bay["falling_piece"]
	var has_falling: bool = not falling.is_empty()

	# Read Dropper & Slider inputs
	var crane_mx: float = 0.0
	var want_drop: bool = false
	var want_rot: bool = false
	var cart_mx: float = 0.0

	var d_seat: int = int(seats[d_slot])
	var s_seat: int = int(seats[s_slot])
	if is_solo:
		var solo_inp: Dictionary = _read_solo_input(bay, d_seat, bool(is_bots[0]), has_falling)
		if has_falling:
			cart_mx = float(solo_inp["mx"])
		else:
			crane_mx = float(solo_inp["mx"])
			want_drop = bool(solo_inp["drop"])
			want_rot = bool(solo_inp["rot"])
	else:
		var d_inp: Dictionary = _read_dropper_input(bay, d_seat, bool(is_bots[d_slot]), has_falling)
		crane_mx = float(d_inp["mx"])
		want_drop = bool(d_inp["drop"])
		want_rot = bool(d_inp["rot"])
		cart_mx = _read_slider_input(bay, s_seat, bool(is_bots[s_slot]))

	# Move foundation cart (and apply counter-torque from cart acceleration!)
	var old_vx: float = float(bay["cart_vx"])
	var new_vx: float = cart_mx * CART_SPEED
	var cart_x: float = clampf(float(bay["cart_x"]) + new_vx * delta, rect.position.x + CART_WIDTH * 0.5 + 10.0, rect.end.x - CART_WIDTH * 0.5 - 10.0)
	bay["cart_x"] = cart_x
	bay["cart_vx"] = new_vx
	var cart_accel: float = (new_vx - old_vx) / maxf(0.01, delta)

	# Move overhead crane
	var crane_x: float = clampf(float(bay["crane_x"]) + crane_mx * CRANE_SPEED * delta, rect.position.x + 64.0, rect.end.x - 64.0)
	bay["crane_x"] = crane_x

	# Handle held piece rotate / drop / auto-drop
	if not has_falling:
		var held: Dictionary = bay["held_piece"]
		if want_rot and not held.is_empty():
			var tw: float = float(held["w"])
			held["w"] = float(held["h"])
			held["h"] = tw
		bay["hold_timer"] = float(bay["hold_timer"]) - delta
		if want_drop or float(bay["hold_timer"]) <= 0.0:
			var crane_y: float = rect.position.y + BAY_HEADER_HEIGHT + 44.0
			bay["falling_piece"] = {
				"name": str(held["name"]),
				"w": float(held["w"]),
				"h": float(held["h"]),
				"color_idx": int(held["color_idx"]),
				"x": crane_x,
				"y": crane_y,
				"vy": 80.0,
			}
			bay["held_piece"] = {}
	else:
		# Step falling piece gravity & landing
		falling["vy"] = float(falling["vy"]) + DROP_GRAVITY * delta
		falling["y"] = float(falling["y"]) + float(falling["vy"]) * delta
		var cart_top_y: float = rect.end.y - 46.0 - CART_HEIGHT
		var stack_h: float = _stack_pixel_height(bay)
		var camera_shift: float = maxf(0.0, stack_h - 330.0)
		var landing_y: float = cart_top_y - stack_h + camera_shift
		var piece_bottom: float = float(falling["y"]) + float(falling["h"]) * 0.5

		if piece_bottom >= landing_y:
			var support_x: float = _stack_top_world_x(bay)
			var support_w: float = _stack_top_width(bay)
			var off_x: float = float(falling["x"]) - support_x
			var max_overhang: float = (support_w + float(falling["w"])) * 0.42
			if absf(off_x) <= max_overhang:
				# Landed cleanly on stack!
				var stack: Array = bay["stack"]
				var prev_offset: float = float(stack[stack.size() - 1]["offset_x"]) if not stack.is_empty() else 0.0
				var new_offset: float = clampf(prev_offset + off_x * 0.55, -75.0, 75.0)
				stack.append({
					"name": str(falling["name"]),
					"w": float(falling["w"]),
					"h": float(falling["h"]),
					"color_idx": int(falling["color_idx"]),
					"offset_x": new_offset,
					"y_local": stack_h + float(falling["h"]) * 0.5,
				})
				bay["tilt_vel"] = float(bay["tilt_vel"]) + (off_x / maxf(24.0, support_w)) * 18.0
				_update_bay_scores(bay)
			else:
				_callouts.append({"pos": Vector2(float(falling["x"]), landing_y - 20.0), "text": "MISS!", "color": Palette.RED, "age": 0.0, "max_age": 0.85})

			bay["falling_piece"] = {}
			bay["drops_since_swap"] = int(bay["drops_since_swap"]) + 1
			if not is_solo and int(bay["drops_since_swap"]) >= PIECES_PER_SWAP:
				bay["drops_since_swap"] = 0
				bay["dropper_slot"] = 1 - d_slot
				bay["swap_banner_timer"] = 1.1
			_load_next_piece(bay)

	# Bottom-up wobble physics (driven by center-of-mass offset + wind - cart damping)
	var stack_arr: Array = bay["stack"]
	if stack_arr.size() >= 2:
		var com_x: float = 0.0
		for blk in stack_arr:
			com_x += float(blk["offset_x"])
		com_x /= float(stack_arr.size())
		var height_factor: float = clampf(float(stack_arr.size()) * 0.16, 0.2, 2.2)
		var torque: float = com_x * 0.18 * height_factor + gust_force * height_factor - cart_accel * 0.012 - float(bay["tilt_deg"]) * 1.6
		bay["tilt_vel"] = (float(bay["tilt_vel"]) + torque * delta) * exp(-1.8 * delta)
		bay["tilt_deg"] = float(bay["tilt_deg"]) + float(bay["tilt_vel"]) * delta

		if absf(float(bay["tilt_deg"])) >= TOPPLING_ANGLE_DEG:
			# Dramatic topple: shed unstable upper pieces and recover cleanly
			var lose: int = mini(TOPPLE_LOSS_PIECES, maxi(1, stack_arr.size() - 1))
			for _k in range(lose):
				if not stack_arr.is_empty():
					stack_arr.pop_back()
			bay["tilt_deg"] = 0.0
			bay["tilt_vel"] = 0.0
			_update_bay_scores(bay)
			_callouts.append({"pos": Vector2(cart_x, rect.get_center().y), "text": "TOPPLED!", "color": Palette.RED, "age": 0.0, "max_age": 1.0})
	else:
		bay["tilt_deg"] = lerpf(float(bay["tilt_deg"]), 0.0, clampf(5.0 * delta, 0.0, 1.0))
		bay["tilt_vel"] = 0.0

	if in_gust and not stack_arr.is_empty():
		bay["tilt_vel"] = float(bay["tilt_vel"]) + gust_force * 0.15 * delta


func _update_bay_scores(bay: Dictionary) -> void:
	var cm: int = int(round(_stack_pixel_height(bay) * CM_PER_PIXEL))
	bay["height_cm"] = cm
	bay["peak_cm"] = maxi(int(bay["peak_cm"]), cm)
	for sidx in bay["seats"]:
		set_seat_score(int(sidx), cm)


func _stack_pixel_height(bay: Dictionary) -> float:
	var total: float = 0.0
	for blk in bay["stack"]:
		total += float(blk["h"])
	return total


func _stack_top_world_x(bay: Dictionary) -> float:
	var cart_x: float = float(bay["cart_x"])
	var stack: Array = bay["stack"]
	if stack.is_empty():
		return cart_x
	var top_blk: Dictionary = stack[stack.size() - 1]
	var sway_x: float = sin(deg_to_rad(float(bay["tilt_deg"]))) * float(top_blk["y_local"]) * 0.55
	return cart_x + float(top_blk["offset_x"]) + sway_x


func _stack_top_width(bay: Dictionary) -> float:
	var stack: Array = bay["stack"]
	if stack.is_empty():
		return CART_WIDTH
	return float(stack[stack.size() - 1]["w"])


func _read_dropper_input(bay: Dictionary, seat_idx: int, is_bot: bool, has_falling: bool) -> Dictionary:
	if not is_bot:
		return {
			"mx": get_seat_move_vector(seat_idx).x,
			"drop": is_seat_just_pressed(seat_idx, "confirm"),
			"rot": is_seat_just_pressed(seat_idx, "cancel"),
		}
	if has_falling:
		return {"mx": 0.0, "drop": false, "rot": false}
	var target_x: float = _stack_top_world_x(bay) + float(bay["bot_aim_err"])
	var dx: float = target_x - float(bay["crane_x"])
	return bot_play(seat_idx, {
		"mx": clampf(dx / 32.0, -1.0, 1.0),
		"drop": absf(dx) < 12.0,
		"rot": false,
	})


func _read_slider_input(bay: Dictionary, seat_idx: int, is_bot: bool) -> float:
	if not is_bot:
		return get_seat_move_vector(seat_idx).x
	return bot_play(seat_idx, _bot_slide(bay))


func _bot_slide(bay: Dictionary) -> float:
	var falling: Dictionary = bay["falling_piece"]
	if not falling.is_empty():
		var dx: float = float(falling["x"]) - _stack_top_world_x(bay)
		return clampf(dx / 28.0, -1.0, 1.0)
	# Counter wobble tilt softly
	var tilt: float = float(bay["tilt_deg"])
	if absf(tilt) > 2.5:
		return clampf(tilt / 8.0, -1.0, 1.0)
	var center_dx: float = (bay["rect"] as Rect2).get_center().x - float(bay["cart_x"])
	return clampf(center_dx / 80.0, -0.4, 0.4)


func _read_solo_input(bay: Dictionary, seat_idx: int, is_bot: bool, has_falling: bool) -> Dictionary:
	if not is_bot:
		return {
			"mx": get_seat_move_vector(seat_idx).x,
			"drop": is_seat_just_pressed(seat_idx, "confirm"),
			"rot": is_seat_just_pressed(seat_idx, "cancel"),
		}
	if has_falling:
		return {"mx": _read_slider_input(bay, seat_idx, true), "drop": false, "rot": false}
	return _read_dropper_input(bay, seat_idx, true, false)


func _block_color(cidx: int) -> Color:
	match cidx % 4:
		0:
			return Palette.RED
		1:
			return Palette.LIGHT_TEAL
		2:
			return Palette.MUSTARD
		_:
			return Palette.DARK_TEAL


func _step_fx(delta: float) -> void:
	for c in _callouts:
		c["age"] = float(c["age"]) + delta
	_callouts = _callouts.filter(func(c) -> bool: return float(c["age"]) < float(c["max_age"]))


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var font: Font = Palette.get_display_font()
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var best_h: int = 0
	for bay in _bays:
		best_h = maxi(best_h, int(bay["height_cm"]))

	for bay in _bays:
		_draw_bay(bay, best_h, font)


func _draw_bay(bay: Dictionary, best_h: int, font: Font) -> void:
	var r: Rect2 = bay["rect"]
	draw_rect(Rect2(r.position + Vector2(5.0, 5.0), r.size), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.14), true)
	draw_rect(r, Palette.PAPER, true)

	# Bay Header with partner role pills & swap counter
	var head := Rect2(r.position, Vector2(r.size.x, BAY_HEADER_HEIGHT))
	draw_rect(head, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.06), true)
	draw_line(Vector2(r.position.x, head.end.y), Vector2(r.end.x, head.end.y), Palette.NAVY, 3.5)

	var seats: Array = bay["seats"]
	var d_slot: int = int(bay["dropper_slot"]) % seats.size()
	var height_txt: String = "%d cm" % int(bay["height_cm"])
	var is_leader: bool = best_h > 0 and int(bay["height_cm"]) == best_h
	draw_string(font, Vector2(head.position.x, head.position.y + 42.0), height_txt, HORIZONTAL_ALIGNMENT_CENTER, head.size.x, 38, Palette.RED if is_leader else Palette.NAVY)
	if seats.size() > 1:
		var pill_w: float = (head.size.x - 2.0 * 62.0 - 10.0) * 0.5
		for slot in range(2):
			var is_dropper: bool = slot == d_slot
			var pill := Rect2(head.position + Vector2(62.0 + float(slot) * (pill_w + 10.0), 50.0), Vector2(pill_w, 36.0))
			draw_rect(pill, Palette.RED if is_dropper else Palette.DARK_TEAL, true)
			draw_rect(pill, Palette.NAVY, false, 3.0)
			draw_string(font, pill.position + Vector2(0.0, 28.0), "P%d %s" % [int(seats[slot]) + 1, "DROP" if is_dropper else "SLIDE"], HORIZONTAL_ALIGNMENT_CENTER, pill_w, 28, Palette.PAPER)
		draw_string(font, Vector2(r.position.x, r.end.y - 6.0), "SWAP IN %d" % (PIECES_PER_SWAP - int(bay["drops_since_swap"])), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 26, Palette.NAVY)
	else:
		draw_string(font, Vector2(head.position.x, head.position.y + 76.0), "P%d SOLO TOWER" % (int(seats[0]) + 1), HORIZONTAL_ALIGNMENT_CENTER, head.size.x, 28, Palette.DARK_TEAL)

	# Height ruler ticks inside bay
	var cart_y: float = r.end.y - 46.0
	for k in range(1, 7):
		var ty: float = cart_y - float(k) * 80.0
		if ty > head.end.y + 20.0:
			draw_line(Vector2(r.position.x + 6.0, ty), Vector2(r.position.x + 20.0, ty), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.28), 2.0)

	# Overhead crane rail & held furniture piece
	var crane_y: float = head.end.y + 44.0
	var crane_x: float = float(bay["crane_x"])
	draw_line(Vector2(r.position.x + 16.0, head.end.y + 18.0), Vector2(r.end.x - 16.0, head.end.y + 18.0), Palette.NAVY, 4.0)
	draw_line(Vector2(crane_x, head.end.y + 18.0), Vector2(crane_x, crane_y), Palette.NAVY, 3.0)
	var held: Dictionary = bay["held_piece"]
	if not held.is_empty():
		_draw_furniture_block(Vector2(crane_x, crane_y + float(held["h"]) * 0.35), float(held["w"]), float(held["h"]), int(held["color_idx"]), str(held["name"]), 0.0, font)

	# Falling piece
	var falling: Dictionary = bay["falling_piece"]
	if not falling.is_empty():
		_draw_furniture_block(Vector2(float(falling["x"]), float(falling["y"])), float(falling["w"]), float(falling["h"]), int(falling["color_idx"]), str(falling["name"]), 0.0, font)

	# Stacked furniture with visible bottom-up wobble sway!
	var stack_h: float = _stack_pixel_height(bay)
	var camera_shift: float = maxf(0.0, stack_h - 330.0)
	var cart_x: float = float(bay["cart_x"])
	var tilt_rad: float = deg_to_rad(float(bay["tilt_deg"]))
	var cart_top_y: float = cart_y - CART_HEIGHT
	for blk in bay["stack"]:
		var y_loc: float = float(blk["y_local"])
		var frac: float = clampf(y_loc / maxf(100.0, stack_h), 0.1, 1.0)
		var bx: float = cart_x + float(blk["offset_x"]) + sin(tilt_rad) * y_loc * 0.55
		var by: float = cart_top_y - y_loc + camera_shift
		var top_y: float = by - float(blk["h"]) * 0.5
		var shown_h: float = minf(float(blk["h"]), cart_top_y - top_y) # the rest has scrolled below the cart
		if by > head.end.y + 20.0 and shown_h > 4.0:
			_draw_furniture_block(Vector2(bx, top_y + shown_h * 0.5), float(blk["w"]), shown_h, int(blk["color_idx"]), str(blk["name"]), tilt_rad * frac, font)

	# Sliding wheeled foundation cart
	var cart_rect := Rect2(Vector2(cart_x - CART_WIDTH * 0.5, cart_top_y), Vector2(CART_WIDTH, CART_HEIGHT))
	draw_rect(cart_rect, Palette.DARK_TEAL, true)
	draw_rect(cart_rect, Palette.NAVY, false, 3.5)
	draw_circle(Vector2(cart_rect.position.x + 22.0, cart_rect.end.y + 8.0), 10.0, Palette.NAVY)
	draw_circle(Vector2(cart_rect.end.x - 22.0, cart_rect.end.y + 8.0), 10.0, Palette.NAVY)
	draw_line(Vector2(r.position.x + 8.0, cart_rect.end.y + 18.0), Vector2(r.end.x - 8.0, cart_rect.end.y + 18.0), Palette.NAVY, 3.0)

	# Red tilt warning border when near topple
	var warn: bool = absf(float(bay["tilt_deg"])) > TOPPLING_ANGLE_DEG * 0.62
	draw_rect(r, Palette.RED if warn else Palette.NAVY, false, 5.5 if warn else 4.0)

	if float(bay["swap_banner_timer"]) > 0.0:
		var sb := Rect2(Vector2(r.get_center().x - 110.0, head.end.y + 60.0), Vector2(220.0, 44.0))
		draw_rect(sb, Palette.MUSTARD, true)
		draw_rect(sb, Palette.NAVY, false, 3.5)
		draw_string(font, Vector2(sb.position.x, sb.position.y + 32.0), "SWAP JOBS!", HORIZONTAL_ALIGNMENT_CENTER, sb.size.x, 28, Palette.NAVY)


func _draw_furniture_block(center: Vector2, w: float, h: float, cidx: int, label_txt: String, angle: float, font: Font) -> void:
	draw_set_transform(center, angle, Vector2.ONE)
	var box := Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h))
	draw_rect(box, _block_color(cidx), true)
	draw_rect(box, Palette.NAVY, false, 3.5)
	if w >= 46.0 and h >= 28.0:
		var fg: Color = Palette.NAVY if (cidx % 4 == 2) else Palette.PAPER
		draw_string(font, Vector2(box.position.x, 7.0), label_txt, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 18, fg)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_fx() -> void:
	var font: Font = Palette.get_display_font()
	for c in _callouts:
		var t: float = clampf(float(c["age"]) / float(c["max_age"]), 0.0, 1.0)
		var col: Color = c["color"]
		col.a = 1.0 - smoothstep(0.6, 1.0, t)
		var pos: Vector2 = (c["pos"] as Vector2) + Vector2(0.0, -40.0 * t)
		_fx_layer.draw_string(font, pos - Vector2(85.0, 0.0), str(c["text"]), HORIZONTAL_ALIGNMENT_CENTER, 170.0, 32, col)
