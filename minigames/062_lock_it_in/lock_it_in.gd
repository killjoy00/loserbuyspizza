extends MinigameBase
class_name MinigameLockItIn
## #62 Lock It In!
## Spec: docs/games/062_lock_it_in.md
## Three distinct-category trivia questions in 30s. Secret cardinal pick + one optional wager.

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const QUESTIONS_PER_ROUND: int = 3
const PICK_WINDOW_SEC: float = 8.0
const PICKS_REVEAL_SEC: float = 1.0
const ANSWER_REVEAL_SEC: float = 1.0
const QUESTION_DURATION: float = PICK_WINDOW_SEC + PICKS_REVEAL_SEC + ANSWER_REVEAL_SEC
const ROUND_DURATION: float = float(QUESTIONS_PER_ROUND) * QUESTION_DURATION

const HEADER_PANEL_HEIGHT: float = 140.0
const CARD_COLS: int = 2
const CARD_WIDTH: float = 780.0
const CARD_H_GAP: float = 40.0
const CARD_ROWS: int = 3
const CARD_HEIGHT: float = 154.0
const CARD_V_GAP: float = 14.0
const CARD_V_GAP_COUNT: int = 2
const CARD_GRID_HEIGHT: float = float(CARD_ROWS) * CARD_HEIGHT + float(CARD_V_GAP_COUNT) * CARD_V_GAP
const STATUS_STRIP_HEIGHT: float = 90.0
const PANEL_GAP: float = 20.0
const PANEL_GAP_COUNT: int = 2
const ARENA_WIDTH: float = float(CARD_COLS) * CARD_WIDTH + CARD_H_GAP
const ARENA_HEIGHT: float = HEADER_PANEL_HEIGHT + CARD_GRID_HEIGHT + STATUS_STRIP_HEIGHT + float(PANEL_GAP_COUNT) * PANEL_GAP

const STICK_LOCK_THRESHOLD: float = 0.55
const STICK_NEUTRAL_THRESHOLD: float = 0.25
const INPUT_RUMBLE_WEAK: float = 0.30
const INPUT_RUMBLE_SEC: float = 0.07
const WAGER_REMINDER_HZ: float = 2.0

const INITIAL_SCORE: int = 0
const WAGERS_PER_ROUND: int = 1
const CORRECT_POINTS: int = 1
const WRONG_POINTS: int = 0
const NO_PICK_POINTS: int = 0
const WAGER_HIT_POINTS: int = 2
const WAGER_MISS_POINTS: int = -1
const MIN_POSSIBLE_SCORE: int = INITIAL_SCORE + WAGERS_PER_ROUND * WAGER_MISS_POINTS

const MAX_PROMPT_CHARS: int = 90
const MAX_ANSWER_CHARS: int = 34
const TRAY_COLS: int = 8
const TRAY_ROWS: int = 1

const BOT_LOCK_TIME_MIN: float = 1.6
const BOT_LOCK_TIME_MAX: float = 6.4
const BOT_BASE_ACCURACY: float = 0.62
const BOT_WAGER_CHANCE: float = 0.40

const PHASE_PICKING: String = "PICKING"
const PHASE_PICKS_REVEAL: String = "PICKS_REVEAL"
const PHASE_ANSWER_REVEAL: String = "ANSWER_REVEAL"

const DIR_LABELS: Array[String] = ["UP", "RIGHT", "DOWN", "LEFT"]

var _phase_timer := PhaseTimer.new()
var _secret := SecretChoice.new()

var _questions: Array[Dictionary] = []
var _seat_order: Array[int] = []
var _seat_info: Dictionary = {} # seat_idx -> seat dict
var _rigs: Dictionary = {} # seat_idx -> CharacterRig

var _wager_available: Dictionary = {} # seat_idx -> bool
var _wager_armed: Dictionary = {} # seat_idx -> bool
var _had_any_input: Dictionary = {} # seat_idx -> bool (unified neutral cue for dir, A, or B)
var _revealed_wager_seats: Dictionary = {} # seat_idx -> Vector2 (position for WAGER badge)

var _bot_plans: Dictionary = {} # seat_idx -> {delay: float, dir: int, wager: bool, locked: bool}
var _question_scored: bool = false

var _effects_layer: Node2D
var _visual_time: float = 0.0
var _reveal_anim: float = 0.0
var _shake_timer: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _callouts: Array[Dictionary] = [] # {pos: Vector2, text: String, color: Color, age: float, duration: float}


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x6210C17
	_seat_order.clear()
	_seat_info.clear()
	_wager_available.clear()
	_wager_armed.clear()
	_had_any_input.clear()
	_revealed_wager_seats.clear()
	_bot_plans.clear()
	_callouts.clear()
	_visual_time = 0.0
	_reveal_anim = 0.0
	_shake_timer = 0.0
	_shake_offset = Vector2.ZERO

	for child in get_children():
		child.queue_free()
	_rigs.clear()

	z_index = ArenaController.Z_FLOOR
	_effects_layer = Node2D.new()
	_effects_layer.z_index = ArenaController.Z_EFFECTS
	_effects_layer.draw.connect(_draw_effects_layer)
	add_child(_effects_layer)

	for seat in active_seats:
		var seat_idx: int = int(seat["seat_index"])
		_seat_order.append(seat_idx)
		_seat_info[seat_idx] = seat
		_wager_available[seat_idx] = WAGERS_PER_ROUND > 0
		_wager_armed[seat_idx] = false
		_had_any_input[seat_idx] = false

		var rig: CharacterRig = CHARACTER_RIG_SCENE.instantiate() as CharacterRig
		add_child(rig)
		rig.z_index = ArenaController.Z_FOREGROUND
		rig.configure(str(seat.get("character_id", "bolt")), seat_idx, true, 0.40)
		rig.visible = false
		_rigs[seat_idx] = rig

	_questions = TriviaBank.draw_questions(QUESTIONS_PER_ROUND, rng, rng_seed, MAX_PROMPT_CHARS, MAX_ANSWER_CHARS)
	if _questions.is_empty():
		_questions = _fallback_questions()

	_secret.configure_rumble(INPUT_RUMBLE_WEAK, INPUT_RUMBLE_SEC)
	_phase_timer.configure([
		{"name": PHASE_PICKING, "duration": PICK_WINDOW_SEC},
		{"name": PHASE_PICKS_REVEAL, "duration": PICKS_REVEAL_SEC},
		{"name": PHASE_ANSWER_REVEAL, "duration": ANSWER_REVEAL_SEC},
	], mini(QUESTIONS_PER_ROUND, _questions.size()))

	_begin_question(0)
	queue_redraw()
	_effects_layer.queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	for per_seat: Dictionary in [_bot_plans, _wager_armed, _revealed_wager_seats]:
		per_seat.erase(seat_index)

func _on_minigame_start() -> void:
	# Re-arm neutral gates at live start in case a player held their stick during the intro ribbon.
	for seat_idx in _seat_order:
		var seat: Dictionary = _seat_info[seat_idx]
		if not bool(seat.get("is_bot", false)):
			_secret.arm_neutral_gate(seat_idx, get_seat_move_vector(seat_idx), STICK_NEUTRAL_THRESHOLD)
	queue_redraw()
	_effects_layer.queue_redraw()


func _on_minigame_tick(delta: float) -> void:
	_visual_time += delta
	_secret.step(delta)
	_step_visual_fx(delta)

	if _phase_timer.phase_name == PHASE_PICKING:
		_poll_human_inputs()
		_step_bots()

	var events: Array[Dictionary] = _phase_timer.step(delta)
	for ev in events:
		var ev_type: String = str(ev["type"])
		var next_phase: String = str(ev["phase"])
		if ev_type == "phase_changed":
			if next_phase == PHASE_PICKS_REVEAL:
				_enter_picks_reveal()
			elif next_phase == PHASE_ANSWER_REVEAL:
				_enter_answer_reveal()
		elif ev_type == "cycle_changed":
			_begin_question(int(ev["cycle"]))
		elif ev_type == "finished":
			finish_with_current_scores()
			return

	queue_redraw()
	_effects_layer.queue_redraw()


func _on_minigame_time_up() -> void:
	if not _question_scored:
		if _phase_timer.phase_name == PHASE_PICKING:
			_enter_picks_reveal()
		_enter_answer_reveal()
	finish_with_current_scores()


func _current_question() -> Dictionary:
	if _questions.is_empty():
		return {"category": "TRIVIA", "difficulty": "Easy", "prompt": "Ready?", "answers": ["A", "B", "C", "D"], "correct": 0}
	var idx: int = clampi(_phase_timer.cycle_index, 0, _questions.size() - 1)
	return _questions[idx]


func _begin_question(q_idx: int) -> void:
	_question_scored = false
	_reveal_anim = 0.0
	_revealed_wager_seats.clear()
	_callouts.clear()
	_secret.reset(_seat_order)

	for seat_idx in _seat_order:
		_wager_armed[seat_idx] = false
		_had_any_input[seat_idx] = false
		var seat: Dictionary = _seat_info[seat_idx]
		if not bool(seat.get("is_bot", false)):
			_secret.arm_neutral_gate(seat_idx, get_seat_move_vector(seat_idx), STICK_NEUTRAL_THRESHOLD)
		var rig: CharacterRig = _rigs.get(seat_idx) as CharacterRig
		if rig:
			rig.visible = false
			rig.set_pose("idle")

	_plan_bots_for_question(q_idx)


func _plan_bots_for_question(q_idx: int) -> void:
	_bot_plans.clear()
	var q: Dictionary = _questions[clampi(q_idx, 0, _questions.size() - 1)]
	var correct_dir: int = int(q["correct"])
	var wrong_dirs: Array[int] = []
	for d in range(4):
		if d != correct_dir:
			wrong_dirs.append(d)

	var best_score: int = -999
	for seat_idx in _seat_order:
		best_score = maxi(best_score, int(scores.get(seat_idx, 0)))
	var is_final: bool = q_idx >= _phase_timer.total_cycles - 1

	for seat_idx in _seat_order:
		var seat: Dictionary = _seat_info[seat_idx]
		if not bool(seat.get("is_bot", false)):
			continue
		var delay: float = rng.randf_range(BOT_LOCK_TIME_MIN, BOT_LOCK_TIME_MAX)
		var pick_dir: int = correct_dir if rng.randf() < BOT_BASE_ACCURACY * float(BOT_SKILL[bot_level]) else wrong_dirs[rng.randi_range(0, wrong_dirs.size() - 1)]
		var want_wager: bool = false
		if bool(_wager_available.get(seat_idx, false)):
			var behind_leader: bool = int(scores.get(seat_idx, 0)) < best_score
			if is_final and behind_leader:
				want_wager = true
			else:
				want_wager = rng.randf() < BOT_WAGER_CHANCE
		_bot_plans[seat_idx] = {
			"delay": delay,
			"dir": pick_dir,
			"wager": want_wager,
			"locked": false,
		}


func _poll_human_inputs() -> void:
	for seat_idx in _seat_order:
		var seat: Dictionary = _seat_info[seat_idx]
		if bool(seat.get("is_bot", false)):
			continue

		var move_vec: Vector2 = get_seat_move_vector(seat_idx)
		var dir_pick: int = _secret.read_cardinal_edge(seat_idx, move_vec, STICK_LOCK_THRESHOLD, STICK_NEUTRAL_THRESHOLD)
		if dir_pick != SecretChoice.DIR_NONE:
			_secret.set_choice(seat_idx, dir_pick, true)
			_had_any_input[seat_idx] = true

		var pressed_wager_on: bool = is_seat_just_pressed(seat_idx, "confirm")
		var pressed_wager_off: bool = is_seat_just_pressed(seat_idx, "cancel")
		if pressed_wager_on:
			if bool(_wager_available.get(seat_idx, false)):
				_wager_armed[seat_idx] = true
			_secret.trigger_cue(seat_idx, true)
			_had_any_input[seat_idx] = true
		elif pressed_wager_off:
			_wager_armed[seat_idx] = false
			_secret.trigger_cue(seat_idx, true)
			_had_any_input[seat_idx] = true


func _step_bots() -> void:
	var elapsed: float = _phase_timer.phase_elapsed
	for seat_idx in _bot_plans.keys():
		var plan: Dictionary = _bot_plans[seat_idx]
		if bool(plan["locked"]):
			continue
		if elapsed >= float(plan["delay"]):
			plan["locked"] = true
			_secret.set_choice(seat_idx, int(plan["dir"]), false)
			if bool(plan["wager"]) and bool(_wager_available.get(seat_idx, false)):
				_wager_armed[seat_idx] = true
			_had_any_input[seat_idx] = true


func _enter_picks_reveal() -> void:
	_reveal_anim = 0.0
	_revealed_wager_seats.clear()

	var buckets: Dictionary = {0: [], 1: [], 2: [], 3: []}
	for seat_idx in _seat_order:
		var pick: int = int(_secret.get_choice(seat_idx, SecretChoice.DIR_NONE))
		if pick >= 0 and pick <= 3:
			(buckets[pick] as Array).append(seat_idx)
		else:
			# Wager armed without a direction pick refunds cleanly (NO_PICK).
			_wager_armed[seat_idx] = false
			var rig: CharacterRig = _rigs.get(seat_idx) as CharacterRig
			if rig:
				rig.visible = false

	var layout: Dictionary = _compute_layout()
	var card_trays: Array = layout["card_trays"]
	for d in range(4):
		var seats: Array = buckets[d]
		var tray: Rect2 = card_trays[d]
		_place_card_portraits(seats, tray)


func _place_card_portraits(seats: Array, tray_rect: Rect2) -> void:
	var count: int = seats.size()
	if count <= 0:
		return
	var cell_w: float = tray_rect.size.x / float(TRAY_COLS)
	var total_w: float = cell_w * float(count)
	var start_x: float = tray_rect.position.x + (tray_rect.size.x - total_w) * 0.5
	var center_y: float = tray_rect.position.y + tray_rect.size.y * 0.60

	for i in range(count):
		var seat_idx: int = int(seats[i])
		var pos := Vector2(start_x + (float(i) + 0.5) * cell_w, center_y)
		var rig: CharacterRig = _rigs.get(seat_idx) as CharacterRig
		if rig:
			rig.position = pos
			rig.visible = true
			rig.set_pose("idle")
			rig.trigger_squash(Vector2(1.24, 0.78))
		if bool(_wager_armed.get(seat_idx, false)):
			_revealed_wager_seats[seat_idx] = pos


func _enter_answer_reveal() -> void:
	if _question_scored:
		return
	_question_scored = true
	_shake_timer = 0.20

	var q: Dictionary = _current_question()
	var correct_dir: int = int(q["correct"])
	var layout: Dictionary = _compute_layout()
	var strip_slots: Dictionary = layout["strip_slots"]

	for seat_idx in _seat_order:
		var pick: int = int(_secret.get_choice(seat_idx, SecretChoice.DIR_NONE))
		var armed: bool = bool(_wager_armed.get(seat_idx, false)) and pick != SecretChoice.DIR_NONE
		var pts: int = NO_PICK_POINTS
		if pick != SecretChoice.DIR_NONE:
			var is_hit: bool = pick == correct_dir
			if armed:
				_wager_available[seat_idx] = false
				pts = WAGER_HIT_POINTS if is_hit else WAGER_MISS_POINTS
			else:
				pts = CORRECT_POINTS if is_hit else WRONG_POINTS

		if pts != 0:
			add_seat_score(seat_idx, pts)

		var rig: CharacterRig = _rigs.get(seat_idx) as CharacterRig
		if rig and rig.visible:
			if pts > 0:
				rig.set_pose("win")
				rig.trigger_squash(Vector2(0.84, 1.24))
			elif pts < 0 or pick != correct_dir:
				rig.set_pose("loss")
				rig.trigger_squash(Vector2(1.22, 0.76))

		var slot_rect: Rect2 = strip_slots.get(seat_idx, Rect2(960, 820, 120, 60))
		var txt: String = "+%d" % pts if pts > 0 else str(pts)
		var col: Color = Palette.MUSTARD if pts >= WAGER_HIT_POINTS else (Palette.DARK_TEAL if pts > 0 else (Palette.RED if pts < 0 else Palette.NAVY))
		_callouts.append({
			"pos": Vector2(slot_rect.get_center().x, slot_rect.end.y + 52.0),
			"text": txt,
			"color": col,
			"age": 0.0,
			"duration": ANSWER_REVEAL_SEC * 0.95,
		})


func _step_visual_fx(delta: float) -> void:
	if _phase_timer.phase_name == PHASE_PICKS_REVEAL or _phase_timer.phase_name == PHASE_ANSWER_REVEAL:
		_reveal_anim = minf(1.0, _reveal_anim + delta / 0.16)

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var mag: float = 6.0 * (_shake_timer / 0.20)
		_shake_offset = Vector2(
			fx_rng.randf_range(-mag, mag),
			fx_rng.randf_range(-mag, mag)
		)
	else:
		_shake_offset = Vector2.ZERO

	for c in _callouts:
		c["age"] = float(c["age"]) + delta


func _compute_layout() -> Dictionary:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var play: Rect2 = ArenaController.playable_rect(vp)
	var origin := Vector2(
		play.position.x + (play.size.x - ARENA_WIDTH) * 0.5,
		play.position.y + (play.size.y - ARENA_HEIGHT) * 0.5
	)

	var header_rect := Rect2(origin, Vector2(ARENA_WIDTH, HEADER_PANEL_HEIGHT))
	var grid_y: float = header_rect.end.y + PANEL_GAP
	var center_x: float = origin.x + (ARENA_WIDTH - CARD_WIDTH) * 0.5

	# Spatial cross: 0=UP, 1=RIGHT, 2=DOWN, 3=LEFT
	var card_rects: Array[Rect2] = [
		Rect2(Vector2(center_x, grid_y), Vector2(CARD_WIDTH, CARD_HEIGHT)),
		Rect2(Vector2(origin.x + CARD_WIDTH + CARD_H_GAP, grid_y + CARD_HEIGHT + CARD_V_GAP), Vector2(CARD_WIDTH, CARD_HEIGHT)),
		Rect2(Vector2(center_x, grid_y + 2.0 * (CARD_HEIGHT + CARD_V_GAP)), Vector2(CARD_WIDTH, CARD_HEIGHT)),
		Rect2(Vector2(origin.x, grid_y + CARD_HEIGHT + CARD_V_GAP), Vector2(CARD_WIDTH, CARD_HEIGHT)),
	]
	var card_trays: Array[Rect2] = []
	for cr in card_rects:
		card_trays.append(Rect2(
			Vector2(cr.position.x + 84.0, cr.position.y + 62.0),
			Vector2(cr.size.x - 98.0, cr.size.y - 68.0)
		))

	var strip_rect := Rect2(
		Vector2(origin.x, grid_y + CARD_GRID_HEIGHT + PANEL_GAP),
		Vector2(ARENA_WIDTH, STATUS_STRIP_HEIGHT)
	)

	var strip_slots: Dictionary = {}
	var count: int = maxi(1, _seat_order.size())
	var slot_gap: float = 14.0
	var slot_w: float = minf(192.0, (ARENA_WIDTH - float(count - 1) * slot_gap) / float(count))
	var total_w: float = slot_w * float(count) + slot_gap * float(count - 1)
	var start_x: float = strip_rect.position.x + (strip_rect.size.x - total_w) * 0.5
	for i in range(_seat_order.size()):
		var seat_idx: int = _seat_order[i]
		strip_slots[seat_idx] = Rect2(
			Vector2(start_x + float(i) * (slot_w + slot_gap), strip_rect.position.y + 8.0),
			Vector2(slot_w, STATUS_STRIP_HEIGHT - 16.0)
		)

	return {
		"vp": vp,
		"origin": origin,
		"header": header_rect,
		"card_rects": card_rects,
		"card_trays": card_trays,
		"strip": strip_rect,
		"strip_slots": strip_slots,
	}


func _draw() -> void:
	var layout: Dictionary = _compute_layout()
	var vp: Vector2 = layout["vp"]
	var font: Font = Palette.get_display_font()
	var q: Dictionary = _current_question()

	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)
	_draw_question_header(layout["header"], q, font)
	_draw_side_hints(layout, font)

	var card_rects: Array = layout["card_rects"]
	var answers: Array = q["answers"]
	var correct_dir: int = int(q["correct"])
	for d in range(4):
		_draw_answer_card(card_rects[d], d, str(answers[d]), d == correct_dir, font)

	_draw_status_strip(layout["strip"], layout["strip_slots"], font)


func _draw_question_header(rect: Rect2, q: Dictionary, font: Font) -> void:
	var r: Rect2 = Rect2(rect.position + _shake_offset * 0.25, rect.size)
	draw_rect(Rect2(r.position + Vector2(6.0, 6.0), r.size), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.16), true)
	draw_rect(r, Palette.PAPER, true)
	draw_rect(r, Palette.NAVY, false, 5.0)

	# Top category ribbon
	var cat_text: String = str(q.get("category", "TRIVIA")).to_upper()
	var cat_rect := Rect2(Vector2(r.position.x + 18.0, r.position.y + 12.0), Vector2(360.0, 38.0))
	draw_rect(cat_rect, Palette.RED, true)
	draw_rect(cat_rect, Palette.NAVY, false, 3.0)
	draw_string(font, Vector2(cat_rect.position.x + 12.0, cat_rect.position.y + 29.0), cat_text, HORIZONTAL_ALIGNMENT_LEFT, cat_rect.size.x - 24.0, 26, Palette.PAPER)

	# Center question counter
	var q_num: int = mini(_phase_timer.cycle_index + 1, _phase_timer.total_cycles)
	var counter_text: String = "QUESTION %d / %d" % [q_num, _phase_timer.total_cycles]
	draw_string(font, Vector2(r.position.x, r.position.y + 41.0), counter_text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 30, Palette.NAVY)

	# Right phase pill
	var phase_label: String = "SECRET PICK"
	var phase_bg: Color = Palette.DARK_TEAL
	var phase_fg: Color = Palette.PAPER
	if _phase_timer.phase_name == PHASE_PICKS_REVEAL:
		phase_label = "PICKS REVEALED!"
		phase_bg = Palette.MUSTARD
		phase_fg = Palette.NAVY
	elif _phase_timer.phase_name == PHASE_ANSWER_REVEAL:
		phase_label = "ANSWER!"
		phase_bg = Palette.NAVY
		phase_fg = Palette.PAPER

	var pill_rect := Rect2(Vector2(r.end.x - 258.0, r.position.y + 12.0), Vector2(240.0, 38.0))
	draw_rect(pill_rect, phase_bg, true)
	draw_rect(pill_rect, Palette.NAVY, false, 3.0)
	draw_string(font, Vector2(pill_rect.position.x, pill_rect.position.y + 29.0), phase_label, HORIZONTAL_ALIGNMENT_CENTER, pill_rect.size.x, 26, phase_fg)

	# Prompt text (1-2 lines centered cleanly inside header)
	var prompt: String = str(q.get("prompt", ""))
	var p_size: int = 38 if prompt.length() <= 62 else 32
	var max_w: float = r.size.x - 64.0
	var measured: Vector2 = font.get_multiline_string_size(prompt, HORIZONTAL_ALIGNMENT_CENTER, max_w, p_size, 2)
	var text_y: float = r.position.y + 58.0 + maxf(0.0, (54.0 - measured.y) * 0.5) + font.get_ascent(p_size) * 0.78
	draw_multiline_string(font, Vector2(r.position.x + 32.0, text_y), prompt, HORIZONTAL_ALIGNMENT_CENTER, max_w, p_size, 2, Palette.NAVY)

	# Bottom draining phase bar
	var bar_rect := Rect2(Vector2(r.position.x + 18.0, r.end.y - 20.0), Vector2(r.size.x - 36.0, 12.0))
	draw_rect(bar_rect, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.14), true)
	var fill_ratio: float = clampf(1.0 - _phase_timer.phase_progress(), 0.0, 1.0)
	var bar_col: Color = Palette.DARK_TEAL if _phase_timer.phase_name == PHASE_PICKING else (Palette.MUSTARD if _phase_timer.phase_name == PHASE_PICKS_REVEAL else Palette.NAVY)
	if _phase_timer.phase_name == PHASE_PICKING and fill_ratio < 0.25:
		bar_col = Palette.RED
	draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * fill_ratio, bar_rect.size.y)), bar_col, true)
	draw_rect(bar_rect, Palette.NAVY, false, 2.0)


func _draw_side_hints(layout: Dictionary, font: Font) -> void:
	# Subtle retro key cards in the two open corners beside the UP card
	var origin: Vector2 = layout["origin"]
	var up_rect: Rect2 = (layout["card_rects"] as Array)[0]
	var left_hint := Rect2(Vector2(origin.x, up_rect.position.y + 18.0), Vector2(up_rect.position.x - origin.x - 24.0, 118.0))
	var right_hint := Rect2(Vector2(up_rect.end.x + 24.0, up_rect.position.y + 18.0), Vector2((origin.x + ARENA_WIDTH) - up_rect.end.x - 24.0, 118.0))

	draw_rect(left_hint, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.05), true)
	draw_rect(left_hint, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.28), false, 2.5)
	draw_string(font, Vector2(left_hint.position.x, left_hint.position.y + 36.0), "STICK / D-PAD", HORIZONTAL_ALIGNMENT_CENTER, left_hint.size.x, 30, Palette.NAVY)
	draw_string(font, Vector2(left_hint.position.x, left_hint.position.y + 71.0), "SECRET PICK (+1 / 0)", HORIZONTAL_ALIGNMENT_CENTER, left_hint.size.x, 28, Palette.DARK_TEAL)
	draw_string(font, Vector2(left_hint.position.x, left_hint.position.y + 104.0), "HIDDEN UNTIL REVEAL", HORIZONTAL_ALIGNMENT_CENTER, left_hint.size.x, 26, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.65))

	draw_rect(right_hint, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.05), true)
	draw_rect(right_hint, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.28), false, 2.5)
	draw_string(font, Vector2(right_hint.position.x, right_hint.position.y + 36.0), "1 OPTIONAL WAGER", HORIZONTAL_ALIGNMENT_CENTER, right_hint.size.x, 30, Palette.NAVY)
	draw_string(font, Vector2(right_hint.position.x, right_hint.position.y + 71.0), "A: WAGER ON (+2 / -1)", HORIZONTAL_ALIGNMENT_CENTER, right_hint.size.x, 28, Palette.RED)
	draw_string(font, Vector2(right_hint.position.x, right_hint.position.y + 104.0), "B: WAGER OFF", HORIZONTAL_ALIGNMENT_CENTER, right_hint.size.x, 28, Palette.DARK_TEAL)


func _draw_answer_card(rect: Rect2, dir_idx: int, answer_text: String, is_correct: bool, font: Font) -> void:
	var r: Rect2 = Rect2(rect.position + _shake_offset * 0.4, rect.size)
	var show_answer: bool = _phase_timer.phase_name == PHASE_ANSWER_REVEAL

	var card_bg: Color = Palette.PAPER
	var card_border: Color = Palette.NAVY
	var badge_bg: Color = Palette.MUSTARD
	var arrow_col: Color = Palette.NAVY
	var text_col: Color = Palette.NAVY
	var border_w: float = 4.5

	if show_answer:
		if is_correct:
			card_bg = Palette.DARK_TEAL
			card_border = Palette.NAVY
			badge_bg = Palette.MUSTARD
			arrow_col = Palette.NAVY
			text_col = Palette.PAPER
			border_w = 6.0
		else:
			card_bg = Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.85)
			card_border = Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.35)
			badge_bg = Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.14)
			arrow_col = Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.42)
			text_col = Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.45)
			border_w = 3.0

	# Drop shadow
	draw_rect(Rect2(r.position + Vector2(5.0, 5.0), r.size), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.15), true)
	draw_rect(r, card_bg, true)

	# Left directional badge with procedurally drawn triangle polygon (zero Unicode arrows!)
	var badge_w: float = 72.0
	var badge_rect := Rect2(r.position, Vector2(badge_w, r.size.y))
	draw_rect(badge_rect, badge_bg, true)
	draw_line(Vector2(badge_rect.end.x, r.position.y), Vector2(badge_rect.end.x, r.end.y), card_border, 3.5)
	_draw_direction_triangle(badge_rect.get_center(), dir_idx, 18.0, arrow_col)

	# Answer text row
	var ans_size: int = 34 if answer_text.length() <= 26 else 28
	var text_rect_x: float = r.position.x + badge_w + 18.0
	var text_max_w: float = r.size.x - badge_w - 36.0
	if show_answer and is_correct:
		text_max_w -= 130.0
	draw_string(font, Vector2(text_rect_x, r.position.y + 42.0), answer_text, HORIZONTAL_ALIGNMENT_LEFT, text_max_w, ans_size, text_col)

	# Correct badge on right of text row when revealed
	if show_answer and is_correct:
		var ok_rect := Rect2(Vector2(r.end.x - 134.0, r.position.y + 12.0), Vector2(120.0, 38.0))
		draw_rect(ok_rect, Palette.MUSTARD, true)
		draw_rect(ok_rect, Palette.NAVY, false, 3.0)
		draw_string(font, Vector2(ok_rect.position.x, ok_rect.position.y + 29.0), "CORRECT!", HORIZONTAL_ALIGNMENT_CENTER, ok_rect.size.x, 26, Palette.NAVY)

	# Subtle divider between answer text and portrait tray
	var div_y: float = r.position.y + 56.0
	var div_col: Color = Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.35) if (show_answer and is_correct) else Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.16)
	draw_line(Vector2(r.position.x + badge_w + 10.0, div_y), Vector2(r.end.x - 12.0, div_y), div_col, 2.0)

	# Outer card border (plus mustard inner halo when correct)
	draw_rect(r, card_border, false, border_w)
	if show_answer and is_correct:
		draw_rect(r.grow(-5.0), Palette.MUSTARD, false, 3.0)


func _draw_direction_triangle(center: Vector2, dir_idx: int, radius: float, col: Color) -> void:
	var pts: PackedVector2Array
	match dir_idx:
		SecretChoice.DIR_UP:
			pts = PackedVector2Array([
				center + Vector2(0.0, -radius),
				center + Vector2(radius * 0.92, radius * 0.72),
				center + Vector2(-radius * 0.92, radius * 0.72),
			])
		SecretChoice.DIR_RIGHT:
			pts = PackedVector2Array([
				center + Vector2(radius, 0.0),
				center + Vector2(-radius * 0.72, -radius * 0.92),
				center + Vector2(-radius * 0.72, radius * 0.92),
			])
		SecretChoice.DIR_DOWN:
			pts = PackedVector2Array([
				center + Vector2(0.0, radius),
				center + Vector2(-radius * 0.92, -radius * 0.72),
				center + Vector2(radius * 0.92, -radius * 0.72),
			])
		_: # DIR_LEFT
			pts = PackedVector2Array([
				center + Vector2(-radius, 0.0),
				center + Vector2(radius * 0.72, radius * 0.92),
				center + Vector2(radius * 0.72, -radius * 0.92),
			])
	draw_colored_polygon(pts, col)


func _draw_status_strip(strip_rect: Rect2, strip_slots: Dictionary, font: Font) -> void:
	draw_rect(strip_rect, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.05), true)
	draw_rect(strip_rect, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.20), false, 2.5)

	var is_final_q: bool = _phase_timer.cycle_index >= _phase_timer.total_cycles - 1
	var reminder_on: bool = is_final_q and _phase_timer.phase_name == PHASE_PICKING and sin(_visual_time * TAU * flash_hz(WAGER_REMINDER_HZ)) >= 0.0

	for seat_idx in _seat_order:
		var slot: Rect2 = strip_slots[seat_idx]
		var top_rect := Rect2(slot.position, Vector2(slot.size.x, 38.0))
		var bot_rect := Rect2(Vector2(slot.position.x, slot.position.y + 40.0), Vector2(slot.size.x, 34.0))
		var p_tag: String = "P%d" % (seat_idx + 1)

		# Upper cue badge: strictly identical single word "LOCKED" for ANY input during PICKING
		if _phase_timer.phase_name == PHASE_PICKING:
			if bool(_had_any_input.get(seat_idx, false)):
				var pulse: float = _secret.pulse_ratio(seat_idx)
				var b_rect: Rect2 = top_rect.grow(pulse * 5.0)
				draw_rect(b_rect, Palette.MUSTARD, true)
				draw_rect(b_rect, Palette.NAVY, false, 3.5)
				draw_string(font, Vector2(b_rect.position.x, b_rect.position.y + 28.0), "%s  LOCKED" % p_tag, HORIZONTAL_ALIGNMENT_CENTER, b_rect.size.x, 26, Palette.NAVY)
			else:
				draw_rect(top_rect, Palette.PAPER, true)
				draw_rect(top_rect, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.35), false, 2.0)
				draw_string(font, Vector2(top_rect.position.x, top_rect.position.y + 28.0), "%s  ..." % p_tag, HORIZONTAL_ALIGNMENT_CENTER, top_rect.size.x, 24, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.48))
		else:
			var pick: int = int(_secret.get_choice(seat_idx, SecretChoice.DIR_NONE))
			if pick == SecretChoice.DIR_NONE:
				draw_rect(top_rect, Palette.RED, true)
				draw_rect(top_rect, Palette.NAVY, false, 3.0)
				draw_string(font, Vector2(top_rect.position.x, top_rect.position.y + 28.0), "%s  NO PICK" % p_tag, HORIZONTAL_ALIGNMENT_CENTER, top_rect.size.x, 24, Palette.PAPER)
			else:
				var q: Dictionary = _current_question()
				var hit: bool = pick == int(q["correct"])
				var show_ans: bool = _phase_timer.phase_name == PHASE_ANSWER_REVEAL
				var bg: Color = Palette.NAVY if not show_ans else (Palette.DARK_TEAL if hit else Palette.RED)
				var label: String = "%s  %s" % [p_tag, DIR_LABELS[pick]]
				draw_rect(top_rect, bg, true)
				draw_rect(top_rect, Palette.NAVY, false, 3.0)
				draw_string(font, Vector2(top_rect.position.x, top_rect.position.y + 28.0), label, HORIZONTAL_ALIGNMENT_CENTER, top_rect.size.x, 24, Palette.PAPER)

		# Lower wager token availability indicator (never leaks armed status during PICKING)
		var avail: bool = bool(_wager_available.get(seat_idx, false))
		var show_armed: bool = _phase_timer.phase_name != PHASE_PICKING and bool(_wager_armed.get(seat_idx, false))
		if show_armed:
			draw_rect(bot_rect, Palette.MUSTARD, true)
			draw_rect(bot_rect, Palette.NAVY, false, 2.0)
			draw_string(font, Vector2(bot_rect.position.x, bot_rect.position.y + 27.0), "WAGER!", HORIZONTAL_ALIGNMENT_CENTER, bot_rect.size.x, 28, Palette.NAVY)
		elif avail:
			var w_bg: Color = Palette.MUSTARD if reminder_on else Color(Palette.DARK_TEAL.r, Palette.DARK_TEAL.g, Palette.DARK_TEAL.b, 0.14)
			var w_fg: Color = Palette.NAVY if reminder_on else Palette.DARK_TEAL
			draw_rect(bot_rect, w_bg, true)
			draw_rect(bot_rect, Palette.DARK_TEAL, false, 2.0)
			draw_string(font, Vector2(bot_rect.position.x, bot_rect.position.y + 27.0), "WAGER READY", HORIZONTAL_ALIGNMENT_CENTER, bot_rect.size.x, 28, w_fg)
		else:
			draw_rect(bot_rect, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.08), true)
			draw_rect(bot_rect, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.28), false, 1.5)
			draw_string(font, Vector2(bot_rect.position.x, bot_rect.position.y + 27.0), "SPENT", HORIZONTAL_ALIGNMENT_CENTER, bot_rect.size.x, 28, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.45))


func _draw_effects_layer() -> void:
	var font: Font = Palette.get_display_font()

	# Tilted "WAGER!" badges stamped onto revealed portraits that armed a wager
	if _phase_timer.phase_name == PHASE_PICKS_REVEAL or _phase_timer.phase_name == PHASE_ANSWER_REVEAL:
		var scale_f: float = lerpf(1.35, 1.0, 1.0 - pow(1.0 - clampf(_reveal_anim, 0.0, 1.0), 3.0))
		for seat_idx in _revealed_wager_seats.keys():
			var base_pos: Vector2 = _revealed_wager_seats[seat_idx]
			var badge_pos := base_pos + Vector2(0.0, 24.0)
			_effects_layer.draw_set_transform(badge_pos, deg_to_rad(-6.0), Vector2(scale_f, scale_f))
			var box := Rect2(Vector2(-36.0, -14.0), Vector2(72.0, 28.0))
			_effects_layer.draw_rect(box, Palette.MUSTARD, true)
			_effects_layer.draw_rect(box, Palette.NAVY, false, 2.5)
			_effects_layer.draw_string(font, Vector2(box.position.x, 8.0), "WAGER!", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 24, Palette.NAVY)
			_effects_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Rising signed score delta callouts in the clean band above bottom SeatPlates
	for c in _callouts:
		var age: float = float(c["age"])
		var dur: float = float(c["duration"])
		if age >= dur:
			continue
		var t: float = clampf(age / dur, 0.0, 1.0)
		var alpha: float = 1.0 - smoothstep(0.68, 1.0, t)
		var base_pos: Vector2 = c["pos"]
		var draw_pos := base_pos + Vector2(0.0, -32.0 * t)
		var col: Color = c["color"]
		col.a = alpha
		var bg_col := Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.94 * alpha)
		var border_col := Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, alpha)
		var pill := Rect2(draw_pos - Vector2(52.0, 36.0), Vector2(104.0, 44.0))
		_effects_layer.draw_rect(pill, bg_col, true)
		_effects_layer.draw_rect(pill, border_col, false, 3.0)
		_effects_layer.draw_string(font, Vector2(pill.position.x, pill.position.y + 34.0), str(c["text"]), HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 34, col)


func _fallback_questions() -> Array[Dictionary]:
	return [
		{
			"id": "fallback-1",
			"category": "Science",
			"difficulty": "Easy",
			"prompt": "Which planet is known as the Red Planet?",
			"answers": ["Mars", "Venus", "Mercury", "Saturn"],
			"correct": 0,
		},
		{
			"id": "fallback-2",
			"category": "Geography",
			"difficulty": "Easy",
			"prompt": "Which ocean is the largest on Earth?",
			"answers": ["Atlantic", "Pacific", "Indian", "Arctic"],
			"correct": 1,
		},
		{
			"id": "fallback-3",
			"category": "Food & Drink",
			"difficulty": "Medium",
			"prompt": "Which cheese is traditional on a Margherita pizza?",
			"answers": ["Cheddar", "Brie", "Mozzarella", "Gouda"],
			"correct": 2,
		},
	]
