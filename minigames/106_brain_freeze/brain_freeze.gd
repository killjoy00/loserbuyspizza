extends MinigameBase
class_name MinigameBrainFreeze
## #106 Brain Freeze!
## Spec: docs/games/106_brain_freeze.md
## Free-for-all (2-8p) UI-only rapid brain drills: 5 alternating Stroop color-word
## traps, Quick Sums, and animated Pizza House silhouette Head Counts. Secret cardinal
## picks score +2 (+1 fastest); wrong answers freeze you out of the very next drill.

enum DrillType {
	STROOP,
	QUICK_SUM,
	HEAD_COUNT,
}

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8
const DRILLS_PER_ROUND: int = 5
const PROMPT_WINDOW_SEC: float = 6.5
const REVEAL_WINDOW_SEC: float = 2.5
const DRILL_CYCLE_DURATION: float = PROMPT_WINDOW_SEC + REVEAL_WINDOW_SEC
const ROUND_DURATION: float = float(DRILLS_PER_ROUND) * DRILL_CYCLE_DURATION
const HEADCOUNT_ANIM_SEC: float = 3.2

const CORRECT_POINTS: int = 2
const FASTEST_BONUS: int = 1
const STICK_LOCK_THRESHOLD: float = 0.55
const STICK_NEUTRAL_THRESHOLD: float = 0.25
const INPUT_RUMBLE_WEAK: float = 0.30
const INPUT_RUMBLE_SEC: float = 0.07

const STAGE_PANEL_HEIGHT: float = 290.0
const CARD_AREA_HEIGHT: float = 340.0
const STATUS_STRIP_HEIGHT: float = 90.0
const PANEL_GAP: float = 16.0
const PANEL_GAP_COUNT: int = 2
const ARENA_WIDTH: float = 1560.0
const ARENA_HEIGHT: float = STAGE_PANEL_HEIGHT + CARD_AREA_HEIGHT + STATUS_STRIP_HEIGHT + float(PANEL_GAP_COUNT) * PANEL_GAP

const PORTRAIT_SCALE: float = 0.36
const BOT_BASE_ACCURACY: float = 0.72
const BOT_LOCK_TIME_MIN: float = 1.4
const BOT_LOCK_TIME_MAX: float = 4.8

const PHASE_PROMPT: String = "PROMPT"
const PHASE_REVEAL: String = "REVEAL"

const STROOP_COLORS: Array[Dictionary] = [
	{"name": "RED", "color": Palette.RED},
	{"name": "TEAL", "color": Palette.DARK_TEAL},
	{"name": "MUSTARD", "color": Palette.MUSTARD},
	{"name": "NAVY", "color": Palette.NAVY},
]

const DIR_LABELS: Array[String] = ["UP", "RIGHT", "DOWN", "LEFT"]

var _phase_timer := PhaseTimer.new()
var _secret := SecretChoice.new()

var _seat_order: Array[int] = []
var _seat_info: Dictionary = {}
var _rigs: Dictionary = {}
var _lock_time: Dictionary = {}
var _bot_plans: Dictionary = {}
var _frozen_this_drill: Dictionary = {}
var _frozen_next_drill: Dictionary = {}
var _fastest_seats: Array[int] = []

var _drill_schedule: Array[int] = []
var _drill_index: int = 0
var _drill: Dictionary = {}
var _drill_scored: bool = false
var _board_rect: Rect2 = Rect2(180, 140, ARENA_WIDTH, ARENA_HEIGHT)
var _fx: GameFx


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x106B4A1
	_seat_order.clear()
	_seat_info.clear()
	_lock_time.clear()
	_bot_plans.clear()
	_frozen_this_drill.clear()
	_frozen_next_drill.clear()
	_fastest_seats.clear()
	_drill_schedule.clear()
	_drill_index = 0
	_drill_scored = false

	for child in get_children():
		child.queue_free()
	_rigs.clear()

	z_index = ArenaController.Z_FLOOR
	_fx = GameFx.new(fx_rng)
	add_child(_fx)

	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var play: Rect2 = ArenaController.playable_rect(vp, 64.0)
	_board_rect = Rect2(
		Vector2(play.position.x + (play.size.x - ARENA_WIDTH) * 0.5, play.position.y + (play.size.y - ARENA_HEIGHT) * 0.5),
		Vector2(ARENA_WIDTH, ARENA_HEIGHT)
	)

	for seat in active_seats:
		var sidx: int = int(seat["seat_index"])
		_seat_order.append(sidx)
		_seat_info[sidx] = seat
		_frozen_this_drill[sidx] = false
		_frozen_next_drill[sidx] = false
		var rig: CharacterRig = CHARACTER_RIG_SCENE.instantiate() as CharacterRig
		add_child(rig)
		rig.z_index = ArenaController.Z_FOREGROUND
		rig.configure(str(seat.get("character_id", "bolt")), sidx, true, PORTRAIT_SCALE)
		rig.visible = false
		_rigs[sidx] = rig
		scores[sidx] = 0
		set_seat_score(sidx, 0)

	# Guarantee all three drill types appear in every round.
	var base_types: Array[int] = [DrillType.STROOP, DrillType.QUICK_SUM, DrillType.HEAD_COUNT]
	for i in range(base_types.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = base_types[i]
		base_types[i] = base_types[j]
		base_types[j] = tmp
	_drill_schedule = [
		base_types[0],
		base_types[1],
		base_types[2],
		base_types[rng.randi_range(0, 2)],
		base_types[rng.randi_range(0, 2)],
	]

	_secret.configure_rumble(INPUT_RUMBLE_WEAK, INPUT_RUMBLE_SEC)
	_phase_timer.configure([
		{"name": PHASE_PROMPT, "duration": PROMPT_WINDOW_SEC},
		{"name": PHASE_REVEAL, "duration": REVEAL_WINDOW_SEC},
	], DRILLS_PER_ROUND)

	_begin_drill(0)
	queue_redraw()


func _begin_drill(d_idx: int) -> void:
	_drill_index = d_idx
	_drill_scored = false
	_fastest_seats.clear()
	_lock_time.clear()
	_bot_plans.clear()

	# Apply freeze penalties from previous drill only; thaw anyone who sat out.
	for sidx in _seat_order:
		_frozen_this_drill[sidx] = bool(_frozen_next_drill.get(sidx, false))
		_frozen_next_drill[sidx] = false
		if _rigs.has(sidx):
			(_rigs[sidx] as CharacterRig).visible = false

	_secret.reset(_seat_order)
	for sidx in _seat_order:
		if not bool(_seat_info[sidx].get("is_bot", false)):
			_secret.arm_neutral_gate(sidx, get_seat_move_vector(sidx), STICK_NEUTRAL_THRESHOLD)

	var dtype: int = _drill_schedule[clampi(d_idx, 0, _drill_schedule.size() - 1)]
	_drill = _generate_drill(dtype, d_idx)

	# Plan bot answers.
	var correct_dir: int = int(_drill["correct_dir"])
	for sidx in _seat_order:
		if not bool(_seat_info[sidx].get("is_bot", false)):
			continue
		if bool(_frozen_this_drill.get(sidx, false)):
			continue
		var acc: float = clampf(BOT_BASE_ACCURACY * float(BOT_SKILL.get(bot_level, 0.8)), 0.25, 0.96)
		var pick_dir: int = correct_dir
		if rng.randf() > acc:
			var wrong: Array[int] = []
			for d in range(4):
				if d != correct_dir:
					wrong.append(d)
			pick_dir = wrong[rng.randi_range(0, wrong.size() - 1)]
		var min_t: float = HEADCOUNT_ANIM_SEC + 0.35 if dtype == DrillType.HEAD_COUNT else BOT_LOCK_TIME_MIN
		var delay: float = rng.randf_range(min_t, BOT_LOCK_TIME_MAX)
		_bot_plans[sidx] = {"delay": delay, "dir": pick_dir, "locked": false}


func _generate_drill(dtype: int, d_idx: int) -> Dictionary:
	if dtype == DrillType.STROOP:
		var word_i: int = rng.randi_range(0, 3)
		var ink_i: int = (word_i + rng.randi_range(1, 3)) % 4
		var ask_ink: bool = rng.randf() < 0.55
		var target_i: int = ink_i if ask_ink else word_i
		var order: Array[int] = [0, 1, 2, 3]
		for i in range(3, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: int = order[i]
			order[i] = order[j]
			order[j] = tmp
		var choices: Array[Dictionary] = []
		var correct_dir: int = 0
		for d in range(4):
			var ci: int = order[d]
			choices.append({"label": str(STROOP_COLORS[ci]["name"]), "swatch": STROOP_COLORS[ci]["color"]})
			if ci == target_i:
				correct_dir = d
		return {
			"type": DrillType.STROOP,
			"rule": "PICK THE INK COLOR!" if ask_ink else "PICK THE WORD!",
			"word": str(STROOP_COLORS[word_i]["name"]),
			"ink": STROOP_COLORS[ink_i]["color"],
			"choices": choices,
			"correct_dir": correct_dir,
		}

	if dtype == DrillType.QUICK_SUM:
		var a: int = rng.randi_range(6 + d_idx * 2, 18 + d_idx * 3)
		var b: int = rng.randi_range(4 + d_idx, 14 + d_idx * 2)
		var ans: int = a + b
		var prompt_txt: String = "%d + %d = ?" % [a, b]
		if d_idx >= 2 and rng.randf() < 0.5:
			var c: int = rng.randi_range(2, mini(9, a + b - 2))
			ans = a + b - c
			prompt_txt = "%d + %d - %d = ?" % [a, b, c]
		var vals: Array[int] = [ans]
		var offsets: Array[int] = [-3, -2, -1, 1, 2, 3, 10, -10]
		while vals.size() < 4:
			var cand: int = ans + offsets[rng.randi_range(0, offsets.size() - 1)]
			if cand > 0 and not vals.has(cand):
				vals.append(cand)
		for i in range(3, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: int = vals[i]
			vals[i] = vals[j]
			vals[j] = tmp
		var choices: Array[Dictionary] = []
		var correct_dir: int = 0
		for d in range(4):
			choices.append({"label": str(vals[d]), "swatch": Color(0, 0, 0, 0)})
			if vals[d] == ans:
				correct_dir = d
		return {
			"type": DrillType.QUICK_SUM,
			"rule": "QUICK SUM!",
			"prompt": prompt_txt,
			"choices": choices,
			"correct_dir": correct_dir,
		}

	# DrillType.HEAD_COUNT: Pizza House animated silhouettes.
	var start_inside: int = rng.randi_range(2, 4)
	var cur_inside: int = start_inside
	var waves: Array[Dictionary] = []
	var wave_count: int = 4 if d_idx < 3 else 5
	for w in range(wave_count):
		var enter: bool = (cur_inside <= 1) or (cur_inside < 7 and rng.randf() < 0.58)
		var qty: int = rng.randi_range(1, 2) if enter else rng.randi_range(1, mini(2, cur_inside - 1))
		if enter:
			cur_inside += qty
		else:
			cur_inside -= qty
		var t0: float = 0.45 + float(w) * ((HEADCOUNT_ANIM_SEC - 0.6) / float(wave_count))
		waves.append({"enter": enter, "qty": qty, "t0": t0, "dur": 0.55})

	var ans_hc: int = cur_inside
	var vals_hc: Array[int] = [ans_hc]
	var hc_offs: Array[int] = [-2, -1, 1, 2, 3]
	while vals_hc.size() < 4:
		var cand: int = ans_hc + hc_offs[rng.randi_range(0, hc_offs.size() - 1)]
		if cand >= 1 and not vals_hc.has(cand):
			vals_hc.append(cand)
	for i in range(3, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = vals_hc[i]
		vals_hc[i] = vals_hc[j]
		vals_hc[j] = tmp
	var choices_hc: Array[Dictionary] = []
	var correct_hc: int = 0
	for d in range(4):
		choices_hc.append({"label": "%d INSIDE" % vals_hc[d], "swatch": Color(0, 0, 0, 0)})
		if vals_hc[d] == ans_hc:
			correct_hc = d
	return {
		"type": DrillType.HEAD_COUNT,
		"rule": "HOW MANY ARE INSIDE THE PIZZA HOUSE?",
		"start_inside": start_inside,
		"waves": waves,
		"choices": choices_hc,
		"correct_dir": correct_hc,
	}


func _on_minigame_start() -> void:
	queue_redraw()


func _on_minigame_tick(delta: float) -> void:
	_secret.step(delta)
	_fx.step(delta)

	if _phase_timer.phase_name == PHASE_PROMPT:
		_poll_humans()
		_step_bots()

	var events: Array[Dictionary] = _phase_timer.step(delta)
	for ev in events:
		var et: String = str(ev["type"])
		var ph: String = str(ev["phase"])
		if et == "phase_changed" and ph == PHASE_REVEAL:
			_score_drill()
		elif et == "cycle_changed":
			_begin_drill(int(ev["cycle"]))
		elif et == "finished":
			if not _drill_scored:
				_score_drill()
			finish_with_current_scores()
			return

	queue_redraw()


func _poll_humans() -> void:
	for sidx in _seat_order:
		if bool(_seat_info[sidx].get("is_bot", false)):
			continue
		if bool(_frozen_this_drill.get(sidx, false)):
			continue
		var dir: int = _secret.read_cardinal_edge(sidx, get_seat_move_vector(sidx), STICK_LOCK_THRESHOLD, STICK_NEUTRAL_THRESHOLD)
		if dir != SecretChoice.DIR_NONE:
			var first_lock: bool = not _secret.has_choice(sidx)
			_secret.set_choice(sidx, dir, true)
			if first_lock:
				_lock_time[sidx] = _phase_timer.phase_elapsed
			stats[sidx]["presses"] += 1


func _step_bots() -> void:
	for sidx in _seat_order:
		if not _bot_plans.has(sidx):
			continue
		var plan: Dictionary = _bot_plans[sidx]
		if bool(plan["locked"]):
			continue
		if _phase_timer.phase_elapsed >= float(plan["delay"]):
			plan["locked"] = true
			_secret.set_choice(sidx, int(plan["dir"]), false)
			_lock_time[sidx] = _phase_timer.phase_elapsed
			stats[sidx]["presses"] += 1


func _score_drill() -> void:
	if _drill_scored:
		return
	_drill_scored = true

	var correct_dir: int = int(_drill["correct_dir"])
	var best_t: float = INF
	var correct_seats: Array[int] = []

	for sidx in _seat_order:
		if bool(_frozen_this_drill.get(sidx, false)):
			continue
		if not _secret.has_choice(sidx):
			continue
		var pick: int = int(_secret.get_choice(sidx, -1))
		if pick == correct_dir:
			correct_seats.append(sidx)
			var lt: float = float(_lock_time.get(sidx, PROMPT_WINDOW_SEC))
			if lt < best_t:
				best_t = lt
		else:
			# Wrong answer freezes this seat for the next drill!
			_frozen_next_drill[sidx] = true

	_fastest_seats.clear()
	for sidx in correct_seats:
		var lt: float = float(_lock_time.get(sidx, PROMPT_WINDOW_SEC))
		if absf(lt - best_t) <= 0.02:
			_fastest_seats.append(sidx)

	var status_rect: Rect2 = _status_rect()
	var count: int = maxi(1, _seat_order.size())
	var slot_w: float = status_rect.size.x / float(count)

	for i in range(_seat_order.size()):
		var sidx: int = _seat_order[i]
		var slot_center := Vector2(status_rect.position.x + (float(i) + 0.5) * slot_w, status_rect.position.y - 12.0)
		if correct_seats.has(sidx):
			var pts: int = CORRECT_POINTS + (FASTEST_BONUS if _fastest_seats.has(sidx) else 0)
			scores[sidx] = int(scores.get(sidx, 0)) + pts
			set_seat_score(sidx, int(scores[sidx]))
			_fx.score_card(slot_center, pts, Palette.DARK_TEAL, 1.5)
		elif bool(_frozen_next_drill.get(sidx, false)):
			_fx.callout(slot_center + Vector2(0, -14), "FROZEN NEXT!", Palette.LIGHT_TEAL, 1.4, true)

	_place_reveal_portraits()


func _place_reveal_portraits() -> void:
	var card_rects: Array[Rect2] = _choice_rects()
	var buckets: Dictionary = {0: [], 1: [], 2: [], 3: []}
	for sidx in _seat_order:
		if not _rigs.has(sidx):
			continue
		var rig: CharacterRig = _rigs[sidx]
		if _secret.has_choice(sidx) and not bool(_frozen_this_drill.get(sidx, false)):
			var d: int = int(_secret.get_choice(sidx, -1))
			if buckets.has(d):
				buckets[d].append(sidx)
				continue
		rig.visible = false

	for d in range(4):
		var list: Array = buckets[d]
		var rect: Rect2 = card_rects[d]
		var n: int = list.size()
		for k in range(n):
			var sidx: int = int(list[k])
			var rig: CharacterRig = _rigs[sidx]
			var px: float = rect.position.x + rect.size.x * (float(k) + 1.0) / float(n + 1)
			var py: float = rect.end.y - 38.0
			rig.position = Vector2(px, py)
			rig.visible = true
			rig.set_pose("win" if d == int(_drill["correct_dir"]) else "loss")


func _on_minigame_time_up() -> void:
	if not _drill_scored:
		_score_drill()
	finish_with_current_scores()


func _on_seat_leaving(seat_index: int) -> void:
	for d: Dictionary in [_seat_info, _lock_time, _bot_plans, _frozen_this_drill, _frozen_next_drill]:
		d.erase(seat_index)
	_fastest_seats.erase(seat_index)


func _stage_rect() -> Rect2:
	return Rect2(_board_rect.position, Vector2(ARENA_WIDTH, STAGE_PANEL_HEIGHT))


func _cards_area_rect() -> Rect2:
	return Rect2(
		Vector2(_board_rect.position.x, _board_rect.position.y + STAGE_PANEL_HEIGHT + PANEL_GAP),
		Vector2(ARENA_WIDTH, CARD_AREA_HEIGHT)
	)


func _status_rect() -> Rect2:
	return Rect2(
		Vector2(_board_rect.position.x, _board_rect.position.y + STAGE_PANEL_HEIGHT + CARD_AREA_HEIGHT + PANEL_GAP * 2.0),
		Vector2(ARENA_WIDTH, STATUS_STRIP_HEIGHT)
	)


func _choice_rects() -> Array[Rect2]:
	var area: Rect2 = _cards_area_rect()
	var cw: float = (area.size.x - 48.0) * 0.5
	var ch: float = (area.size.y - 24.0) * 0.5
	# 0=UP (top-left), 1=RIGHT (top-right), 2=DOWN (bot-left), 3=LEFT (bot-right)
	return [
		Rect2(area.position.x + 12.0, area.position.y + 6.0, cw, ch),
		Rect2(area.position.x + 36.0 + cw, area.position.y + 6.0, cw, ch),
		Rect2(area.position.x + 12.0, area.position.y + 18.0 + ch, cw, ch),
		Rect2(area.position.x + 36.0 + cw, area.position.y + 18.0 + ch, cw, ch),
	]


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)

	var font: Font = Palette.get_display_font()
	var stage: Rect2 = _stage_rect()
	var status: Rect2 = _status_rect()
	var is_reveal: bool = (_phase_timer.phase_name == PHASE_REVEAL)

	# Top Drill Stage panel.
	draw_rect(stage, Palette.PAPER)
	draw_rect(stage, Palette.NAVY, false, 4.0)
	var drill_tag: String = "DRILL %d / %d" % [_drill_index + 1, DRILLS_PER_ROUND]
	draw_string(font, Vector2(stage.position.x + 24.0, stage.position.y + 38.0), drill_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.DARK_TEAL)
	draw_string(font, Vector2(stage.position.x, stage.position.y + 42.0), str(_drill.get("rule", "")), HORIZONTAL_ALIGNMENT_CENTER, stage.size.x, 30, Palette.NAVY)

	# Draining timer bar along bottom of Stage panel.
	var rem_frac: float = 1.0 - _phase_timer.phase_progress()
	var bar_bg := Rect2(stage.position.x + 24.0, stage.end.y - 22.0, stage.size.x - 48.0, 12.0)
	draw_rect(bar_bg, Color(Palette.NAVY, 0.16))
	draw_rect(Rect2(bar_bg.position, Vector2(bar_bg.size.x * rem_frac, bar_bg.size.y)), Palette.DARK_TEAL if is_reveal else Palette.RED)

	# Render active drill visual inside Stage panel.
	var dtype: int = int(_drill.get("type", DrillType.STROOP))
	var scenter: Vector2 = stage.get_center() + Vector2(0, 12.0)
	if dtype == DrillType.STROOP:
		draw_string(font, Vector2(stage.position.x, scenter.y + 34.0), str(_drill.get("word", "")), HORIZONTAL_ALIGNMENT_CENTER, stage.size.x, 96, _drill.get("ink", Palette.NAVY))
	elif dtype == DrillType.QUICK_SUM:
		draw_string(font, Vector2(stage.position.x, scenter.y + 32.0), str(_drill.get("prompt", "")), HORIZONTAL_ALIGNMENT_CENTER, stage.size.x, 86, Palette.NAVY)
	else:
		_draw_headcount_stage(stage, font, is_reveal)

	# Four Cardinal Choice Cards.
	var rects: Array[Rect2] = _choice_rects()
	var choices: Array = _drill.get("choices", [])
	var correct_dir: int = int(_drill.get("correct_dir", 0))
	for d in range(4):
		var cr: Rect2 = rects[d]
		var fill: Color = Palette.PAPER
		var border: Color = Palette.NAVY
		var bw: float = 3.5
		if is_reveal:
			if d == correct_dir:
				fill = Color(Palette.DARK_TEAL, 0.24)
				border = Palette.DARK_TEAL
				bw = 6.0
			else:
				fill = Color(Palette.NAVY, 0.06)
		draw_rect(cr, fill)
		draw_rect(cr, border, false, bw)

		# Direction triangle badge on left of card.
		var badge_c := Vector2(cr.position.x + 56.0, cr.get_center().y)
		draw_circle(badge_c, 30.0, Palette.NAVY)
		_draw_dir_tri(badge_c, d, 14.0, Palette.MUSTARD)
		draw_string(font, Vector2(cr.position.x + 98.0, cr.position.y + 36.0), DIR_LABELS[d], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(Palette.NAVY, 0.65))

		if d < choices.size():
			var ch: Dictionary = choices[d]
			var sw: Color = ch.get("swatch", Color(0, 0, 0, 0))
			var text_x: float = cr.position.x + 110.0
			if sw.a > 0.5:
				draw_rect(Rect2(text_x, cr.get_center().y - 18.0, 36.0, 36.0), sw)
				draw_rect(Rect2(text_x, cr.get_center().y - 18.0, 36.0, 36.0), Palette.NAVY, false, 2.5)
				text_x += 48.0
			draw_string(font, Vector2(text_x, cr.get_center().y + 14.0), str(ch.get("label", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Palette.NAVY)

	# Bottom Status Strip (neutral LOCKED / FROZEN OUT! / REVEAL badges).
	draw_rect(status, Palette.PAPER)
	draw_rect(status, Palette.NAVY, false, 3.5)
	var count: int = maxi(1, _seat_order.size())
	var slot_w: float = status.size.x / float(count)
	for i in range(_seat_order.size()):
		var sidx: int = _seat_order[i]
		var srect := Rect2(status.position.x + float(i) * slot_w + 6.0, status.position.y + 8.0, slot_w - 12.0, status.size.y - 16.0)
		var is_frozen: bool = bool(_frozen_this_drill.get(sidx, false))
		var pulse: float = _secret.pulse_ratio(sidx)
		var sbg: Color = Palette.PAPER
		var stxt: String = "..."
		var scol: Color = Palette.NAVY

		if is_frozen:
			sbg = Color(Palette.LIGHT_TEAL, 0.35)
			stxt = "FROZEN OUT!"
			scol = Palette.NAVY
		elif is_reveal:
			if _secret.has_choice(sidx):
				var pdir: int = int(_secret.get_choice(sidx, -1))
				if pdir == correct_dir:
					sbg = Color(Palette.DARK_TEAL, 0.25)
					stxt = "FASTEST!" if _fastest_seats.has(sidx) else "CORRECT"
					scol = Palette.DARK_TEAL
				else:
					sbg = Color(Palette.RED, 0.22)
					stxt = "FROZEN NEXT"
					scol = Palette.RED
			else:
				stxt = "NO PICK"
		elif _secret.has_choice(sidx):
			sbg = Palette.MUSTARD.lerp(Palette.PAPER, 1.0 - (0.35 + pulse * 0.45))
			stxt = "LOCKED"
			scol = Palette.NAVY

		draw_rect(srect, sbg)
		draw_rect(srect, Palette.NAVY, false, 2.5)
		draw_string(font, Vector2(srect.position.x, srect.position.y + 28.0), "P%d" % (sidx + 1), HORIZONTAL_ALIGNMENT_CENTER, srect.size.x, 22, Palette.NAVY)
		draw_string(font, Vector2(srect.position.x, srect.end.y - 12.0), stxt, HORIZONTAL_ALIGNMENT_CENTER, srect.size.x, 22, scol)


func _draw_headcount_stage(stage: Rect2, font: Font, is_reveal: bool) -> void:
	var t: float = _phase_timer.phase_elapsed if not is_reveal else HEADCOUNT_ANIM_SEC + 1.0
	var cx: float = stage.get_center().x
	var hy: float = stage.position.y + 72.0
	var house := Rect2(cx - 110.0, hy, 220.0, 150.0)
	# Roof triangle + Pizza House body.
	var roof := PackedVector2Array([
		Vector2(house.position.x - 18.0, house.position.y + 12.0),
		Vector2(cx, house.position.y - 24.0),
		Vector2(house.end.x + 18.0, house.position.y + 12.0),
	])
	draw_colored_polygon(roof, Palette.RED)
	draw_rect(house, Palette.MUSTARD)
	draw_rect(house, Palette.NAVY, false, 4.0)
	var door := Rect2(cx - 28.0, house.end.y - 68.0, 56.0, 68.0)
	draw_rect(door, Palette.NAVY)

	var start_in: int = int(_drill.get("start_inside", 2))
	if t < 0.7:
		draw_string(font, Vector2(house.position.x, house.position.y + 52.0), "START: %d" % start_in, HORIZONTAL_ALIGNMENT_CENTER, house.size.x, 28, Palette.NAVY)
	elif is_reveal:
		var ans_lbl: String = str((_drill["choices"][int(_drill["correct_dir"])] as Dictionary)["label"])
		draw_string(font, Vector2(house.position.x, house.position.y + 56.0), ans_lbl, HORIZONTAL_ALIGNMENT_CENTER, house.size.x, 30, Palette.NAVY)
	else:
		draw_string(font, Vector2(house.position.x, house.position.y + 52.0), "PIZZA HOUSE", HORIZONTAL_ALIGNMENT_CENTER, house.size.x, 26, Palette.NAVY)

	# Animated silhouettes walking in from left or out to right.
	var waves: Array = _drill.get("waves", [])
	for w in waves:
		var t0: float = float(w["t0"])
		var dur: float = float(w["dur"])
		if t >= t0 and t <= t0 + dur:
			var frac: float = clampf((t - t0) / dur, 0.0, 1.0)
			var enter: bool = bool(w["enter"])
			var qty: int = int(w["qty"])
			for k in range(qty):
				var sx: float = lerpf(house.position.x - 240.0 - float(k) * 44.0, cx, frac) if enter else lerpf(cx, house.end.x + 240.0 + float(k) * 44.0, frac)
				var sy: float = house.end.y - 26.0
				draw_circle(Vector2(sx, sy - 20.0), 11.0, Palette.NAVY)
				draw_rect(Rect2(sx - 10.0, sy - 8.0, 20.0, 26.0), Palette.NAVY)


func _draw_dir_tri(center: Vector2, dir: int, r: float, col: Color) -> void:
	var pts: PackedVector2Array
	match dir:
		0:
			pts = PackedVector2Array([center + Vector2(0, -r), center + Vector2(r, r * 0.7), center + Vector2(-r, r * 0.7)])
		1:
			pts = PackedVector2Array([center + Vector2(r, 0), center + Vector2(-r * 0.7, r), center + Vector2(-r * 0.7, -r)])
		2:
			pts = PackedVector2Array([center + Vector2(0, r), center + Vector2(r, -r * 0.7), center + Vector2(-r, -r * 0.7)])
		_:
			pts = PackedVector2Array([center + Vector2(-r, 0), center + Vector2(r * 0.7, r), center + Vector2(r * 0.7, -r)])
	draw_colored_polygon(pts, col)
