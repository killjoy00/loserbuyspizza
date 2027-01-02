extends MinigameBase
class_name MinigameShelfLife
## #43 Shelf Life!
## Spec: docs/games/043_shelf_life.md
## Five memory shelves in 45s. Study 8 bold icons, lights cut and 1 vanishes,
## secretly lock the missing item via cardinal stick/D-Pad.

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const SHELVES_PER_ROUND: int = 5
const STUDY_WINDOW_SEC: float = 4.2
const PICK_WINDOW_SEC: float = 3.3
const REVEAL_WINDOW_SEC: float = 1.5
const SHELF_CYCLE_DURATION: float = STUDY_WINDOW_SEC + PICK_WINDOW_SEC + REVEAL_WINDOW_SEC
const ROUND_DURATION: float = float(SHELVES_PER_ROUND) * SHELF_CYCLE_DURATION

const SHELF_ITEM_COUNT: int = 8
const SHUFFLE_FROM_SHELF: int = 3
const CORRECT_POINTS: int = 2
const FASTEST_BONUS: int = 1

const STICK_LOCK_THRESHOLD: float = 0.55
const STICK_NEUTRAL_THRESHOLD: float = 0.25
const INPUT_RUMBLE_WEAK: float = 0.30
const INPUT_RUMBLE_SEC: float = 0.07

const SHELF_PANEL_HEIGHT: float = 296.0
const CHOICE_AREA_HEIGHT: float = 334.0
const STATUS_STRIP_HEIGHT: float = 90.0
const PANEL_GAP: float = 16.0
const PANEL_GAP_COUNT: int = 2
const ARENA_WIDTH: float = 1560.0
const ARENA_HEIGHT: float = SHELF_PANEL_HEIGHT + CHOICE_AREA_HEIGHT + STATUS_STRIP_HEIGHT + float(PANEL_GAP_COUNT) * PANEL_GAP

const PORTRAIT_SCALE: float = 0.36
const BOT_BASE_ACCURACY: float = 0.68
const BOT_LOCK_TIME_MIN: float = 0.65
const BOT_LOCK_TIME_MAX: float = 2.4

const PHASE_STUDY: String = "STUDY"
const PHASE_PICK: String = "PICK"
const PHASE_REVEAL: String = "REVEAL"

const ITEM_CATALOG: Array[Dictionary] = [
	{"id": "pizza", "name": "PIZZA"},
	{"id": "trophy", "name": "TROPHY"},
	{"id": "key", "name": "KEY"},
	{"id": "crown", "name": "CROWN"},
	{"id": "mug", "name": "MUG"},
	{"id": "star", "name": "STAR"},
	{"id": "bell", "name": "BELL"},
	{"id": "hat", "name": "TOP HAT"},
	{"id": "apple", "name": "APPLE"},
	{"id": "heart", "name": "HEART"},
	{"id": "camera", "name": "CAMERA"},
	{"id": "dice", "name": "DIE"},
]

var _phase_timer := PhaseTimer.new()
var _secret := SecretChoice.new()

var _seat_order: Array[int] = []
var _seat_info: Dictionary = {}
var _rigs: Dictionary = {} # seat_idx -> CharacterRig
var _lock_time: Dictionary = {} # seat_idx -> float
var _bot_plans: Dictionary = {} # seat_idx -> {delay, dir, locked}

var _shelf_items: Array[int] = [] # indices into ITEM_CATALOG (8 items)
var _display_items: Array[int] = [] # -1 at missing slot during PICK
var _missing_item_id: int = 0
var _missing_slot: int = 0
var _candidates: Array[int] = [] # 4 ITEM_CATALOG indices (0=UP,1=RIGHT,2=DOWN,3=LEFT)
var _correct_dir: int = 0
var _shelf_scored: bool = false
var _fastest_seats: Array[int] = []
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x04358E1
	_seat_order.clear()
	_seat_info.clear()
	_lock_time.clear()
	_bot_plans.clear()
	_fastest_seats.clear()

	for child in get_children():
		child.queue_free()
	_rigs.clear()

	z_index = ArenaController.Z_FLOOR
	_fx = GameFx.new(fx_rng)
	add_child(_fx)

	for seat in active_seats:
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		_seat_info[sidx] = seat
		var rig: CharacterRig = CHARACTER_RIG_SCENE.instantiate() as CharacterRig
		add_child(rig)
		rig.z_index = ArenaController.Z_FOREGROUND
		rig.configure(str(seat.get("character_id", "bolt")), sidx, true, PORTRAIT_SCALE)
		rig.visible = false
		_rigs[sidx] = rig

	_secret.configure_rumble(INPUT_RUMBLE_WEAK, INPUT_RUMBLE_SEC)
	_phase_timer.configure([
		{"name": PHASE_STUDY, "duration": STUDY_WINDOW_SEC},
		{"name": PHASE_PICK, "duration": PICK_WINDOW_SEC},
		{"name": PHASE_REVEAL, "duration": REVEAL_WINDOW_SEC},
	], SHELVES_PER_ROUND)

	_begin_shelf(0)
	queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	for d: Dictionary in [_seat_info, _lock_time, _bot_plans]:
		d.erase(seat_index)
	_fastest_seats.erase(seat_index)


func _on_minigame_start() -> void:
	queue_redraw()


func _on_minigame_tick(delta: float) -> void:
	_secret.step(delta)
	_fx.step(delta)

	if _phase_timer.phase_name == PHASE_PICK:
		_poll_humans()
		_step_bots()

	var events: Array[Dictionary] = _phase_timer.step(delta)
	for ev in events:
		var et: String = str(ev["type"])
		var ph: String = str(ev["phase"])
		if et == "phase_changed":
			if ph == PHASE_PICK:
				_enter_pick()
			elif ph == PHASE_REVEAL:
				_enter_reveal()
		elif et == "cycle_changed":
			_begin_shelf(int(ev["cycle"]))
		elif et == "finished":
			finish_with_current_scores()
			return

	queue_redraw()


func _on_minigame_time_up() -> void:
	if not _shelf_scored:
		if _phase_timer.phase_name == PHASE_STUDY:
			_enter_pick()
		_enter_reveal()
	finish_with_current_scores()


func _begin_shelf(shelf_idx: int) -> void:
	_shelf_scored = false
	_fastest_seats.clear()
	_lock_time.clear()
	_secret.reset(_seat_order)
	_fx.clear()

	for sidx in _seat_order:
		var rig: CharacterRig = _rigs.get(sidx) as CharacterRig
		if rig:
			rig.visible = false
			rig.set_pose("idle")

	# Pick 8 distinct items from catalog via seeded Fisher-Yates
	var pool: Array[int] = []
	for i in range(ITEM_CATALOG.size()):
		pool.append(i)
	for i in range(pool.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp

	_shelf_items.clear()
	for i in range(SHELF_ITEM_COUNT):
		_shelf_items.append(pool[i])
	_display_items = _shelf_items.duplicate()

	_missing_slot = rng.randi_range(0, SHELF_ITEM_COUNT - 1)
	_missing_item_id = _shelf_items[_missing_slot]

	# Build 4 candidate answers: missing item + 3 distractors (mix of off-shelf and on-shelf)
	var dists: Array[int] = []
	for i in range(SHELF_ITEM_COUNT, pool.size()):
		dists.append(pool[i])
	var cands: Array[int] = [_missing_item_id, dists[0], dists[1], dists[2]]
	for i in range(cands.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = cands[i]
		cands[i] = cands[j]
		cands[j] = tmp
	_candidates = cands
	_correct_dir = _candidates.find(_missing_item_id)

	_plan_bots(shelf_idx)


func _enter_pick() -> void:
	_display_items = _shelf_items.duplicate()
	_display_items[_missing_slot] = -1
	if _phase_timer.cycle_index >= SHUFFLE_FROM_SHELF:
		# Shuffle remaining 7 items into random non-missing slots to raise the stakes!
		var rem: Array[int] = []
		for v in _display_items:
			if v >= 0:
				rem.append(v)
		for i in range(rem.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: int = rem[i]
			rem[i] = rem[j]
			rem[j] = tmp
		var r_i: int = 0
		for k in range(SHELF_ITEM_COUNT):
			if k == _missing_slot:
				_display_items[k] = -1
			else:
				_display_items[k] = rem[r_i]
				r_i += 1
	for sidx in _seat_order:
		var seat: Dictionary = _seat_info[sidx]
		if not bool(seat.get("is_bot", false)):
			_secret.arm_neutral_gate(sidx, get_seat_move_vector(sidx), STICK_NEUTRAL_THRESHOLD)


func _plan_bots(_shelf_idx: int) -> void:
	_bot_plans.clear()
	var wrong: Array[int] = []
	for d in range(4):
		if d != _correct_dir:
			wrong.append(d)
	var acc: float = BOT_BASE_ACCURACY * float(BOT_SKILL[bot_level])
	for sidx in _seat_order:
		var seat: Dictionary = _seat_info[sidx]
		if not bool(seat.get("is_bot", false)):
			continue
		var pick_d: int = _correct_dir if rng.randf() < acc else wrong[rng.randi_range(0, wrong.size() - 1)]
		_bot_plans[sidx] = {
			"delay": rng.randf_range(BOT_LOCK_TIME_MIN, BOT_LOCK_TIME_MAX),
			"dir": pick_d,
			"locked": false,
		}


func _poll_humans() -> void:
	var elapsed: float = _phase_timer.phase_elapsed
	for sidx in _seat_order:
		var seat: Dictionary = _seat_info[sidx]
		if bool(seat.get("is_bot", false)):
			continue
		var mv: Vector2 = get_seat_move_vector(sidx)
		var d: int = _secret.read_cardinal_edge(sidx, mv, STICK_LOCK_THRESHOLD, STICK_NEUTRAL_THRESHOLD)
		if d != SecretChoice.DIR_NONE:
			_secret.set_choice(sidx, d, true)
			_lock_time[sidx] = elapsed


func _step_bots() -> void:
	var elapsed: float = _phase_timer.phase_elapsed
	for sidx in _bot_plans.keys():
		var plan: Dictionary = _bot_plans[sidx]
		if bool(plan["locked"]):
			continue
		if elapsed >= float(plan["delay"]):
			plan["locked"] = true
			_secret.set_choice(sidx, int(plan["dir"]), false)
			_lock_time[sidx] = elapsed
			if stats.has(sidx):
				stats[sidx]["presses"] = int(stats[sidx]["presses"]) + 1


func _enter_reveal() -> void:
	if _shelf_scored:
		return
	_shelf_scored = true
	_display_items[_missing_slot] = _missing_item_id
	_fx.shake(0.18, 5.5)

	# Determine fastest correct lock timestamp
	var best_t: float = INF
	for sidx in _seat_order:
		if int(_secret.get_choice(sidx, SecretChoice.DIR_NONE)) == _correct_dir:
			best_t = minf(best_t, float(_lock_time.get(sidx, INF)))
	_fastest_seats.clear()
	if best_t < INF:
		for sidx in _seat_order:
			if int(_secret.get_choice(sidx, SecretChoice.DIR_NONE)) == _correct_dir and is_equal_approx(float(_lock_time.get(sidx, INF)), best_t):
				_fastest_seats.append(sidx)

	var layout: Dictionary = _compute_layout()
	var card_trays: Array = layout["card_trays"]
	var strip_slots: Dictionary = layout["strip_slots"]
	var buckets := {0: [], 1: [], 2: [], 3: []}

	for sidx in _seat_order:
		var pick: int = int(_secret.get_choice(sidx, SecretChoice.DIR_NONE))
		var pts: int = 0
		if pick == _correct_dir:
			pts = CORRECT_POINTS + (FASTEST_BONUS if _fastest_seats.has(sidx) else 0)
			add_seat_score(sidx, pts)
		if pick >= 0 and pick <= 3:
			(buckets[pick] as Array).append(sidx)
		var slot_r: Rect2 = strip_slots.get(sidx, Rect2(960, 820, 120, 60))
		var col: Color = Palette.MUSTARD if pts > CORRECT_POINTS else (Palette.DARK_TEAL if pts > 0 else Palette.NAVY)
		_fx.score_card(Vector2(slot_r.get_center().x, slot_r.position.y - 12.0), pts, col, REVEAL_WINDOW_SEC * 0.95)

	for d in range(4):
		var seats: Array = buckets[d]
		var tray: Rect2 = card_trays[d]
		if seats.is_empty():
			continue
		var cell_w: float = tray.size.x / float(maxi(4, seats.size()))
		var total_w: float = cell_w * float(seats.size())
		var start_x: float = tray.position.x + (tray.size.x - total_w) * 0.5
		var cy: float = tray.position.y + tray.size.y * 0.72
		for i in range(seats.size()):
			var sidx: int = int(seats[i])
			var rig: CharacterRig = _rigs.get(sidx) as CharacterRig
			if rig:
				rig.position = Vector2(start_x + (float(i) + 0.5) * cell_w, cy)
				rig.visible = true
				rig.set_pose("win" if d == _correct_dir else "loss")
				rig.trigger_squash(Vector2(0.86, 1.2) if d == _correct_dir else Vector2(1.2, 0.8))


func _compute_layout() -> Dictionary:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var play: Rect2 = ArenaController.playable_rect(vp)
	var origin := Vector2(
		play.position.x + (play.size.x - ARENA_WIDTH) * 0.5,
		play.position.y + (play.size.y - ARENA_HEIGHT) * 0.5
	)
	var shelf_rect := Rect2(origin, Vector2(ARENA_WIDTH, SHELF_PANEL_HEIGHT))
	var cards_y: float = shelf_rect.end.y + PANEL_GAP
	var card_w: float = 374.0
	var card_gap: float = 21.0
	var card_rects: Array[Rect2] = []
	var card_trays: Array[Rect2] = []
	for d in range(4):
		var cr := Rect2(Vector2(origin.x + float(d) * (card_w + card_gap), cards_y), Vector2(card_w, CHOICE_AREA_HEIGHT))
		card_rects.append(cr)
		card_trays.append(Rect2(Vector2(cr.position.x + 12.0, cr.end.y - 96.0), Vector2(cr.size.x - 24.0, 86.0)))

	var strip_rect := Rect2(Vector2(origin.x, cards_y + CHOICE_AREA_HEIGHT + PANEL_GAP), Vector2(ARENA_WIDTH, STATUS_STRIP_HEIGHT))
	var strip_slots: Dictionary = {}
	var count: int = maxi(1, _seat_order.size())
	var sgap: float = 14.0
	var sw: float = minf(188.0, (ARENA_WIDTH - float(count - 1) * sgap) / float(count))
	var total_w: float = sw * float(count) + sgap * float(count - 1)
	var sx: float = strip_rect.position.x + (strip_rect.size.x - total_w) * 0.5
	for i in range(_seat_order.size()):
		strip_slots[_seat_order[i]] = Rect2(Vector2(sx + float(i) * (sw + sgap), strip_rect.position.y + 10.0), Vector2(sw, STATUS_STRIP_HEIGHT - 20.0))

	return {
		"vp": vp,
		"shelf": shelf_rect,
		"card_rects": card_rects,
		"card_trays": card_trays,
		"strip": strip_rect,
		"strip_slots": strip_slots,
	}


func _draw() -> void:
	var layout: Dictionary = _compute_layout()
	var vp: Vector2 = layout["vp"]
	var font: Font = Palette.get_display_font()
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	_draw_shelf_panel(layout["shelf"], font)
	var card_rects: Array = layout["card_rects"]
	for d in range(4):
		_draw_choice_card(card_rects[d], d, font)
	_draw_status_strip(layout["strip"], layout["strip_slots"], font)


func _draw_shelf_panel(rect: Rect2, font: Font) -> void:
	var r := Rect2(rect.position + _fx.shake_offset * 0.25, rect.size)
	draw_rect(Rect2(r.position + Vector2(6, 6), r.size), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.16), true)
	draw_rect(r, Palette.PAPER, true)
	draw_rect(r, Palette.NAVY, false, 5.0)

	# Header bar
	var snum: int = mini(_phase_timer.cycle_index + 1, SHELVES_PER_ROUND)
	draw_string(font, Vector2(r.position.x + 22.0, r.position.y + 38.0), "SHELF %d / %d" % [snum, SHELVES_PER_ROUND], HORIZONTAL_ALIGNMENT_LEFT, 240.0, 28, Palette.NAVY)

	var ph: String = _phase_timer.phase_name
	var title: String = "MEMORIZE EVERY ITEM!" if ph == PHASE_STUDY else ("WHICH ITEM VANISHED?" if ph == PHASE_PICK else "IT WAS: %s!" % str(ITEM_CATALOG[_missing_item_id]["name"]))
	if ph == PHASE_PICK and _phase_timer.cycle_index >= SHUFFLE_FROM_SHELF:
		title = "SHUFFLED! WHICH ITEM VANISHED?"
	var title_col: Color = Palette.DARK_TEAL if ph == PHASE_STUDY else (Palette.RED if ph == PHASE_PICK else Palette.NAVY)
	draw_string(font, Vector2(r.position.x, r.position.y + 40.0), title, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 34, title_col)

	# Two shelf planks with 4 items per row
	var plank_w: float = r.size.x - 100.0
	var plank_x: float = r.position.x + 50.0
	var row_ys: Array[float] = [r.position.y + 150.0, r.position.y + 258.0]
	for ry in row_ys:
		draw_rect(Rect2(Vector2(plank_x, ry), Vector2(plank_w, 16.0)), Palette.MUSTARD, true)
		draw_rect(Rect2(Vector2(plank_x, ry), Vector2(plank_w, 16.0)), Palette.NAVY, false, 3.0)

	for i in range(SHELF_ITEM_COUNT):
		var row: int = int(i / 4)
		var col: int = i % 4
		var ix: float = plank_x + plank_w * (float(col) + 0.5) / 4.0
		var iy: float = row_ys[row] - 42.0
		var item_id: int = _display_items[i] if i < _display_items.size() else -1
		if item_id < 0:
			var qbox := Rect2(Vector2(ix - 36.0, iy - 34.0), Vector2(72.0, 68.0))
			draw_rect(qbox, Palette.RED, true)
			draw_rect(qbox, Palette.NAVY, false, 3.5)
			draw_string(font, Vector2(qbox.position.x, qbox.position.y + 50.0), "?", HORIZONTAL_ALIGNMENT_CENTER, qbox.size.x, 44, Palette.PAPER)
		else:
			if ph == PHASE_REVEAL and i == _missing_slot:
				draw_circle(Vector2(ix, iy), 44.0, Color(Palette.MUSTARD.r, Palette.MUSTARD.g, Palette.MUSTARD.b, 0.55))
				draw_arc(Vector2(ix, iy), 44.0, 0.0, TAU, 24, Palette.RED, 4.0)
			_draw_item_icon(Vector2(ix, iy), item_id, 1.0)

	# Draining bar
	var bar := Rect2(Vector2(r.position.x + 22.0, r.end.y - 18.0), Vector2(r.size.x - 44.0, 10.0))
	draw_rect(bar, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.14), true)
	var fill: float = clampf(1.0 - _phase_timer.phase_progress(), 0.0, 1.0)
	var bcol: Color = Palette.DARK_TEAL if ph == PHASE_STUDY else (Palette.RED if ph == PHASE_PICK else Palette.MUSTARD)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * fill, bar.size.y)), bcol, true)
	draw_rect(bar, Palette.NAVY, false, 2.0)


func _draw_choice_card(rect: Rect2, dir_idx: int, font: Font) -> void:
	var r := Rect2(rect.position + _fx.shake_offset * 0.35, rect.size)
	var ph: String = _phase_timer.phase_name
	var is_correct: bool = dir_idx == _correct_dir
	var show_res: bool = ph == PHASE_REVEAL
	var bg: Color = Palette.PAPER
	var fg: Color = Palette.NAVY
	if ph == PHASE_STUDY:
		bg = Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.06)
	elif show_res:
		bg = Palette.DARK_TEAL if is_correct else Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.78)
		fg = Palette.PAPER if is_correct else Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.45)

	draw_rect(Rect2(r.position + Vector2(5, 5), r.size), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.14), true)
	draw_rect(r, bg, true)
	draw_rect(r, Palette.NAVY, false, 5.0 if (show_res and is_correct) else 3.5)

	# Top directional badge
	var head := Rect2(r.position, Vector2(r.size.x, 54.0))
	draw_rect(head, Palette.MUSTARD if ph != PHASE_STUDY else Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.14), true)
	draw_line(Vector2(r.position.x, head.end.y), Vector2(r.end.x, head.end.y), Palette.NAVY, 3.0)
	_draw_dir_tri(Vector2(head.position.x + 42.0, head.get_center().y), dir_idx, 16.0, Palette.NAVY)
	var dnames := ["UP", "RIGHT", "DOWN", "LEFT"]
	draw_string(font, Vector2(head.position.x + 70.0, head.position.y + 37.0), dnames[dir_idx], HORIZONTAL_ALIGNMENT_LEFT, 160.0, 28, Palette.NAVY)

	if ph == PHASE_STUDY:
		draw_string(font, Vector2(r.position.x, r.get_center().y + 12.0), "STUDY SHELF...", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 26, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.45))
		return

	var item_id: int = _candidates[dir_idx]
	_draw_item_icon(Vector2(r.get_center().x, r.position.y + 132.0), item_id, 1.25)
	draw_string(font, Vector2(r.position.x, r.position.y + 214.0), str(ITEM_CATALOG[item_id]["name"]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 30, fg)


func _draw_status_strip(strip: Rect2, slots: Dictionary, font: Font) -> void:
	draw_rect(strip, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.05), true)
	draw_rect(strip, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.2), false, 2.5)
	var ph: String = _phase_timer.phase_name
	for sidx in _seat_order:
		var sr: Rect2 = slots[sidx]
		var tag: String = "P%d" % (sidx + 1)
		if ph == PHASE_STUDY:
			draw_rect(sr, Palette.PAPER, true)
			draw_rect(sr, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.3), false, 2.0)
			draw_string(font, Vector2(sr.position.x, sr.position.y + sr.size.y * 0.66), "%s  WATCH" % tag, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 24, Palette.NAVY)
		elif ph == PHASE_PICK:
			if _secret.has_choice(sidx):
				var br: Rect2 = sr.grow(_secret.pulse_ratio(sidx) * 5.0)
				draw_rect(br, Palette.MUSTARD, true)
				draw_rect(br, Palette.NAVY, false, 3.5)
				draw_string(font, Vector2(br.position.x, br.position.y + br.size.y * 0.66), "%s  LOCKED" % tag, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 26, Palette.NAVY)
			else:
				draw_rect(sr, Palette.PAPER, true)
				draw_rect(sr, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.35), false, 2.0)
				draw_string(font, Vector2(sr.position.x, sr.position.y + sr.size.y * 0.66), "%s  ..." % tag, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 24, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.5))
		else:
			var pick: int = int(_secret.get_choice(sidx, SecretChoice.DIR_NONE))
			var hit: bool = pick == _correct_dir
			var bg: Color = Palette.MUSTARD if _fastest_seats.has(sidx) else (Palette.DARK_TEAL if hit else Palette.RED)
			var fg: Color = Palette.NAVY if _fastest_seats.has(sidx) else Palette.PAPER
			var lbl: String = "%s  FAST!" % tag if _fastest_seats.has(sidx) else ("%s  OK" % tag if hit else "%s  MISS" % tag)
			draw_rect(sr, bg, true)
			draw_rect(sr, Palette.NAVY, false, 3.0)
			draw_string(font, Vector2(sr.position.x, sr.position.y + sr.size.y * 0.66), lbl, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 24, fg)


func _draw_dir_tri(c: Vector2, dir_idx: int, r: float, col: Color) -> void:
	var pts: PackedVector2Array
	match dir_idx:
		0: pts = PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.9, r * 0.7), c + Vector2(-r * 0.9, r * 0.7)])
		1: pts = PackedVector2Array([c + Vector2(r, 0), c + Vector2(-r * 0.7, -r * 0.9), c + Vector2(-r * 0.7, r * 0.9)])
		2: pts = PackedVector2Array([c + Vector2(0, r), c + Vector2(-r * 0.9, -r * 0.7), c + Vector2(r * 0.9, -r * 0.7)])
		_: pts = PackedVector2Array([c + Vector2(-r, 0), c + Vector2(r * 0.7, r * 0.9), c + Vector2(r * 0.7, -r * 0.9)])
	draw_colored_polygon(pts, col)


func _draw_item_icon(c: Vector2, item_idx: int, s: float) -> void:
	var id: String = str(ITEM_CATALOG[item_idx]["id"])
	match id:
		"pizza":
			var tri := PackedVector2Array([c + Vector2(0, -28 * s), c + Vector2(26 * s, 22 * s), c + Vector2(-26 * s, 22 * s)])
			draw_colored_polygon(tri, Palette.MUSTARD)
			draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Palette.NAVY, 3.5)
			draw_circle(c + Vector2(-5 * s, 5 * s), 5.0 * s, Palette.RED)
			draw_circle(c + Vector2(8 * s, 10 * s), 5.0 * s, Palette.RED)
		"trophy":
			draw_rect(Rect2(c + Vector2(-20 * s, -24 * s), Vector2(40 * s, 26 * s)), Palette.MUSTARD, true)
			draw_rect(Rect2(c + Vector2(-20 * s, -24 * s), Vector2(40 * s, 26 * s)), Palette.NAVY, false, 3.5)
			draw_rect(Rect2(c + Vector2(-6 * s, 2 * s), Vector2(12 * s, 14 * s)), Palette.NAVY, true)
			draw_rect(Rect2(c + Vector2(-18 * s, 16 * s), Vector2(36 * s, 8 * s)), Palette.DARK_TEAL, true)
			draw_rect(Rect2(c + Vector2(-18 * s, 16 * s), Vector2(36 * s, 8 * s)), Palette.NAVY, false, 3.0)
		"key":
			draw_circle(c + Vector2(-14 * s, 0), 13.0 * s, Palette.MUSTARD)
			draw_arc(c + Vector2(-14 * s, 0), 13.0 * s, 0.0, TAU, 16, Palette.NAVY, 3.5)
			draw_line(c + Vector2(-1 * s, 0), c + Vector2(28 * s, 0), Palette.NAVY, 6.0)
			draw_line(c + Vector2(16 * s, 0), c + Vector2(16 * s, 12 * s), Palette.NAVY, 5.0)
			draw_line(c + Vector2(25 * s, 0), c + Vector2(25 * s, 12 * s), Palette.NAVY, 5.0)
		"crown":
			var cr := PackedVector2Array([
				c + Vector2(-24 * s, 18 * s), c + Vector2(-28 * s, -16 * s), c + Vector2(-10 * s, -2 * s),
				c + Vector2(0, -24 * s), c + Vector2(10 * s, -2 * s), c + Vector2(28 * s, -16 * s), c + Vector2(24 * s, 18 * s),
			])
			draw_colored_polygon(cr, Palette.MUSTARD)
			cr.append(cr[0])
			draw_polyline(cr, Palette.NAVY, 3.5)
		"mug":
			var body := Rect2(c + Vector2(-20 * s, -20 * s), Vector2(34 * s, 40 * s))
			draw_rect(body, Palette.DARK_TEAL, true)
			draw_rect(body, Palette.NAVY, false, 3.5)
			draw_arc(c + Vector2(14 * s, 0), 12.0 * s, -PI * 0.5, PI * 0.5, 14, Palette.NAVY, 4.5)
		"star":
			var pts := PackedVector2Array()
			for k in range(10):
				var a: float = -PI * 0.5 + TAU * float(k) / 10.0
				var rad: float = (28.0 if k % 2 == 0 else 13.0) * s
				pts.append(c + Vector2(cos(a) * rad, sin(a) * rad))
			draw_colored_polygon(pts, Palette.MUSTARD)
			pts.append(pts[0])
			draw_polyline(pts, Palette.NAVY, 3.0)
		"bell":
			draw_circle(c + Vector2(0, -4 * s), 20.0 * s, Palette.MUSTARD)
			draw_rect(Rect2(c + Vector2(-24 * s, 6 * s), Vector2(48 * s, 12 * s)), Palette.MUSTARD, true)
			draw_rect(Rect2(c + Vector2(-24 * s, 6 * s), Vector2(48 * s, 12 * s)), Palette.NAVY, false, 3.5)
			draw_circle(c + Vector2(0, 22 * s), 6.0 * s, Palette.NAVY)
		"hat":
			draw_rect(Rect2(c + Vector2(-18 * s, -26 * s), Vector2(36 * s, 38 * s)), Palette.NAVY, true)
			draw_rect(Rect2(c + Vector2(-18 * s, 2 * s), Vector2(36 * s, 10 * s)), Palette.RED, true)
			draw_rect(Rect2(c + Vector2(-30 * s, 12 * s), Vector2(60 * s, 10 * s)), Palette.NAVY, true)
		"apple":
			draw_circle(c + Vector2(0, 4 * s), 22.0 * s, Palette.RED)
			draw_arc(c + Vector2(0, 4 * s), 22.0 * s, 0.0, TAU, 20, Palette.NAVY, 3.5)
			draw_line(c + Vector2(0, -18 * s), c + Vector2(4 * s, -28 * s), Palette.NAVY, 4.0)
			draw_circle(c + Vector2(10 * s, -22 * s), 7.0 * s, Palette.DARK_TEAL)
		"heart":
			draw_circle(c + Vector2(-11 * s, -6 * s), 13.0 * s, Palette.RED)
			draw_circle(c + Vector2(11 * s, -6 * s), 13.0 * s, Palette.RED)
			var htri := PackedVector2Array([c + Vector2(-23 * s, -1 * s), c + Vector2(23 * s, -1 * s), c + Vector2(0, 26 * s)])
			draw_colored_polygon(htri, Palette.RED)
		"camera":
			var cb := Rect2(c + Vector2(-26 * s, -16 * s), Vector2(52 * s, 36 * s))
			draw_rect(cb, Palette.DARK_TEAL, true)
			draw_rect(cb, Palette.NAVY, false, 3.5)
			draw_rect(Rect2(c + Vector2(-10 * s, -24 * s), Vector2(20 * s, 10 * s)), Palette.NAVY, true)
			draw_circle(c + Vector2(0, 2 * s), 12.0 * s, Palette.PAPER)
			draw_arc(c + Vector2(0, 2 * s), 12.0 * s, 0.0, TAU, 16, Palette.NAVY, 3.5)
		_: # dice
			var db := Rect2(c + Vector2(-22 * s, -22 * s), Vector2(44 * s, 44 * s))
			draw_rect(db, Palette.PAPER, true)
			draw_rect(db, Palette.NAVY, false, 4.0)
			for off in [Vector2(-10, -10), Vector2(10, -10), Vector2(0, 0), Vector2(-10, 10), Vector2(10, 10)]:
				draw_circle(c + off * s, 3.8 * s, Palette.RED)
