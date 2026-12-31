extends MinigameBase
class_name MinigameSplitTheBill
## #98 Split the Bill!
## Spec: docs/games/098_split_the_bill.md
## Five checks in 45s. Secret Pay (A) or Dodge (B). Dodgers score big when the check covers,
## but if too few people pay, the check bounces and Dodgers lose the most.

const MIN_PLAYERS: int = 3
const MAX_PLAYERS: int = 8
const CHECKS_PER_ROUND: int = 5
const PICK_WINDOW_SEC: float = 5.5
const REVEAL_SEC: float = 1.5
const SETTLE_SEC: float = 2.0
const CHECK_DURATION: float = PICK_WINDOW_SEC + REVEAL_SEC + SETTLE_SEC
const ROUND_DURATION: float = float(CHECKS_PER_ROUND) * CHECK_DURATION

const INITIAL_SCORE: int = 0
const PAY_COVERED_POINTS: int = 1
const DODGE_COVERED_POINTS: int = 4
const PAY_BOUNCED_POINTS: int = 0
const DODGE_BOUNCED_POINTS: int = -2
const NO_PICK_COVERED_POINTS: int = 0
const NO_PICK_BOUNCED_POINTS: int = -2

const CHECK_MULT_EARLY: int = 1
const CHECK_MULT_MID: int = 2
const CHECK_MULT_FINAL: int = 3
const EARLY_CHECK_COUNT: int = 2
const MID_CHECK_COUNT: int = 2
const FINAL_CHECK_PULSE_HZ: float = 2.0

const INPUT_RUMBLE_WEAK: float = 0.30
const INPUT_RUMBLE_SEC: float = 0.07

const COLUMN_WIDTH: float = 760.0
const COLUMN_GAP: float = 40.0
const COLUMN_COUNT: int = 2
const HEADER_PANEL_HEIGHT: float = 150.0
const SPLIT_BOARD_HEIGHT: float = 480.0
const STATUS_STRIP_HEIGHT: float = 90.0
const PANEL_GAP: float = 20.0
const PANEL_GAP_COUNT: int = 2
const ARENA_WIDTH: float = float(COLUMN_COUNT) * COLUMN_WIDTH + COLUMN_GAP
const ARENA_HEIGHT: float = HEADER_PANEL_HEIGHT + SPLIT_BOARD_HEIGHT + STATUS_STRIP_HEIGHT + float(PANEL_GAP_COUNT) * PANEL_GAP

const TRAY_COLS: int = 4
const TRAY_ROWS: int = 2

const BOT_LOCK_TIME_MIN: float = 0.9
const BOT_LOCK_TIME_MAX: float = 4.3
const BOT_PAY_PROB_MIN: float = 0.15
const BOT_PAY_PROB_MAX: float = 0.85
const BOT_PAY_BIAS_SPREAD: float = 0.18
const BOT_BOUNCE_SHIFT: float = 0.14
const BOT_COVER_SHIFT: float = -0.10

const CHOICE_NONE: int = 0
const CHOICE_PAY: int = 1
const CHOICE_DODGE: int = 2

const PHASE_PICKING: String = "PICKING"
const PHASE_REVEAL: String = "REVEAL"
const PHASE_SETTLE: String = "SETTLE"

# Equilibrium pay probabilities by headcount (from Nash calculation in spec)
const EQUILIBRIUM_PAY_RATE: Dictionary = {
	3: 0.70,
	4: 0.48,
	5: 0.60,
	6: 0.48,
	7: 0.56,
	8: 0.48,
}

var _phase_timer := PhaseTimer.new()
var _secret := SecretChoice.new()

var _seat_order: Array[int] = []
var _seat_info: Dictionary = {} # seat_idx -> seat dict
var _checks_paid: Dictionary = {} # seat_idx -> int
var _last_delta: Dictionary = {} # seat_idx -> int
var _rigs: Dictionary = {} # seat_idx -> CharacterRig

var _bot_bias: Dictionary = {} # seat_idx -> float
var _bot_plans: Dictionary = {} # seat_idx -> {delay: float, choice: int, locked: bool}

var _payers_required: int = 2
var _current_mult: int = 1
var _last_check_covered: int = 0 # 0 = none yet, 1 = covered, -1 = bounced
var _revealed_payers: int = 0
var _revealed_dodgers: int = 0
var _revealed_no_picks: int = 0
var _revealed_covered: bool = false
var _check_settled: bool = false

var _effects_layer: Node2D
var _visual_time: float = 0.0
var _stamp_anim: float = 0.0
var _shake_timer: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _callouts: Array[Dictionary] = [] # {pos: Vector2, text: String, color: Color, age: float, duration: float}


func _on_minigame_setup() -> void:
	fx_rng.seed = rng_seed ^ 0x51A7B11
	_seat_order.clear()
	_seat_info.clear()
	_checks_paid.clear()
	_last_delta.clear()
	_bot_bias.clear()
	_bot_plans.clear()
	_callouts.clear()
	_last_check_covered = 0
	_visual_time = 0.0
	_stamp_anim = 0.0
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
		_checks_paid[seat_idx] = INITIAL_SCORE
		_last_delta[seat_idx] = 0
		if bool(seat.get("is_bot", false)):
			_bot_bias[seat_idx] = rng.randf_range(-BOT_PAY_BIAS_SPREAD, BOT_PAY_BIAS_SPREAD)

		var rig: CharacterRig = CHARACTER_RIG_SCENE.instantiate() as CharacterRig
		add_child(rig)
		rig.z_index = ArenaController.Z_FOREGROUND
		rig.configure(str(seat.get("character_id", "bolt")), seat_idx, true, 0.56)
		rig.visible = false
		_rigs[seat_idx] = rig

	_payers_required = _compute_payers_required(active_seats.size())
	_secret.configure_rumble(INPUT_RUMBLE_WEAK, INPUT_RUMBLE_SEC)
	_phase_timer.configure([
		{"name": PHASE_PICKING, "duration": PICK_WINDOW_SEC},
		{"name": PHASE_REVEAL, "duration": REVEAL_SEC},
		{"name": PHASE_SETTLE, "duration": SETTLE_SEC},
	], CHECKS_PER_ROUND)

	_begin_check(0)
	queue_redraw()
	_effects_layer.queue_redraw()


func _on_seat_leaving(seat_index: int) -> void:
	_bot_plans.erase(seat_index)
	if _phase_timer.phase_name == PHASE_PICKING: # a check already revealed keeps the number it was judged by
		_payers_required = _compute_payers_required(active_seats.size() - 1)

func _on_minigame_start() -> void:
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
			if next_phase == PHASE_REVEAL:
				_enter_reveal()
			elif next_phase == PHASE_SETTLE:
				_enter_settle()
		elif ev_type == "cycle_changed":
			_begin_check(int(ev["cycle"]))
		elif ev_type == "finished":
			_finish_round()
			return

	queue_redraw()
	_effects_layer.queue_redraw()


func _on_minigame_time_up() -> void:
	if not _check_settled:
		if _phase_timer.phase_name == PHASE_PICKING:
			_enter_reveal()
		_enter_settle()
	_finish_round()


func _compute_payers_required(player_count: int) -> int:
	return int((maxi(MIN_PLAYERS, player_count) + 1) / COLUMN_COUNT)


func _multiplier_for_check(check_idx: int) -> int:
	if check_idx < EARLY_CHECK_COUNT:
		return CHECK_MULT_EARLY
	if check_idx < EARLY_CHECK_COUNT + MID_CHECK_COUNT:
		return CHECK_MULT_MID
	return CHECK_MULT_FINAL


func _begin_check(check_idx: int) -> void:
	_current_mult = _multiplier_for_check(check_idx)
	_payers_required = _compute_payers_required(active_seats.size())
	_check_settled = false
	_revealed_payers = 0
	_revealed_dodgers = 0
	_revealed_no_picks = 0
	_revealed_covered = false
	_stamp_anim = 0.0
	_secret.reset(_seat_order)
	_callouts.clear()

	for seat_idx in _seat_order:
		_last_delta[seat_idx] = 0
		var rig: CharacterRig = _rigs.get(seat_idx) as CharacterRig
		if rig:
			rig.visible = false
			rig.set_pose("idle")

	_plan_bots_for_check()


func _plan_bots_for_check() -> void:
	_bot_plans.clear()
	var n: int = clampi(active_seats.size(), MIN_PLAYERS, MAX_PLAYERS)
	var base_prob: float = float(EQUILIBRIUM_PAY_RATE.get(n, 0.50))
	var history_shift: float = 0.0
	if _last_check_covered < 0:
		history_shift = BOT_BOUNCE_SHIFT
	elif _last_check_covered > 0:
		history_shift = BOT_COVER_SHIFT

	for seat_idx in _seat_order:
		var seat: Dictionary = _seat_info[seat_idx]
		if not bool(seat.get("is_bot", false)):
			continue
		var prob: float = clampf(base_prob + float(_bot_bias.get(seat_idx, 0.0)) + history_shift, BOT_PAY_PROB_MIN, BOT_PAY_PROB_MAX)
		var delay: float = rng.randf_range(BOT_LOCK_TIME_MIN, BOT_LOCK_TIME_MAX)
		var pick: int = CHOICE_PAY if rng.randf() < prob else CHOICE_DODGE
		_bot_plans[seat_idx] = {
			"delay": delay,
			"choice": pick,
			"locked": false,
		}


func _poll_human_inputs() -> void:
	for seat_idx in _seat_order:
		var seat: Dictionary = _seat_info[seat_idx]
		if bool(seat.get("is_bot", false)):
			continue
		var pressed_pay: bool = is_seat_just_pressed(seat_idx, "confirm")
		var pressed_dodge: bool = is_seat_just_pressed(seat_idx, "cancel")
		if pressed_pay:
			_secret.set_choice(seat_idx, CHOICE_PAY, true)
		elif pressed_dodge:
			_secret.set_choice(seat_idx, CHOICE_DODGE, true)


func _step_bots() -> void:
	var elapsed: float = _phase_timer.phase_elapsed
	for seat_idx in _bot_plans.keys():
		var plan: Dictionary = _bot_plans[seat_idx]
		if bool(plan["locked"]):
			continue
		if elapsed >= float(plan["delay"]):
			plan["locked"] = true
			_secret.set_choice(seat_idx, int(plan["choice"]), false)


func _enter_reveal() -> void:
	var pay_seats: Array[int] = []
	var dodge_seats: Array[int] = []
	var no_pick_seats: Array[int] = []

	for seat_idx in _seat_order:
		var choice: int = int(_secret.get_choice(seat_idx, CHOICE_NONE))
		if choice == CHOICE_PAY:
			pay_seats.append(seat_idx)
		elif choice == CHOICE_DODGE:
			dodge_seats.append(seat_idx)
		else:
			no_pick_seats.append(seat_idx)

	_revealed_payers = pay_seats.size()
	_revealed_dodgers = dodge_seats.size()
	_revealed_no_picks = no_pick_seats.size()
	_revealed_covered = _revealed_payers >= _payers_required
	_stamp_anim = 0.0
	_shake_timer = 0.22

	var layout: Dictionary = _compute_layout()
	_place_column_portraits(pay_seats, layout["pay_tray"])
	_place_column_portraits(dodge_seats, layout["dodge_tray"])
	for seat_idx in no_pick_seats:
		var rig: CharacterRig = _rigs.get(seat_idx) as CharacterRig
		if rig:
			rig.visible = false


func _place_column_portraits(seats: Array[int], tray_rect: Rect2) -> void:
	if seats.is_empty():
		return
	var count: int = seats.size()
	var cols: int = mini(TRAY_COLS, count)
	var rows: int = 1 if count <= TRAY_COLS else TRAY_ROWS
	var cell_w: float = tray_rect.size.x / float(cols)
	var cell_h: float = tray_rect.size.y / float(rows)

	for i in range(count):
		var seat_idx: int = seats[i]
		var col: int = i % TRAY_COLS
		var row: int = int(i / TRAY_COLS)
		var row_items: int = mini(TRAY_COLS, count - row * TRAY_COLS)
		var row_w: float = cell_w * float(row_items)
		var row_start_x: float = tray_rect.position.x + (tray_rect.size.x - row_w) * 0.5
		var pos := Vector2(
			row_start_x + (float(col) + 0.5) * cell_w,
			tray_rect.position.y + (float(row) + 0.56) * cell_h
		)
		var rig: CharacterRig = _rigs.get(seat_idx) as CharacterRig
		if rig:
			rig.position = pos
			rig.visible = true
			rig.set_pose("idle")
			rig.trigger_squash(Vector2(1.26, 0.78))


func _enter_settle() -> void:
	if _check_settled:
		return
	_check_settled = true
	_last_check_covered = 1 if _revealed_covered else -1

	var layout: Dictionary = _compute_layout()
	var strip_slots: Dictionary = layout["strip_slots"]

	for seat_idx in _seat_order:
		var choice: int = int(_secret.get_choice(seat_idx, CHOICE_NONE))
		var base_pts: int = 0
		if choice == CHOICE_PAY:
			_checks_paid[seat_idx] = int(_checks_paid.get(seat_idx, 0)) + 1
			base_pts = PAY_COVERED_POINTS if _revealed_covered else PAY_BOUNCED_POINTS
		elif choice == CHOICE_DODGE:
			base_pts = DODGE_COVERED_POINTS if _revealed_covered else DODGE_BOUNCED_POINTS
		else:
			base_pts = NO_PICK_COVERED_POINTS if _revealed_covered else NO_PICK_BOUNCED_POINTS

		var pts: int = base_pts * _current_mult
		_last_delta[seat_idx] = pts
		if pts != 0:
			add_seat_score(seat_idx, pts)

		var rig: CharacterRig = _rigs.get(seat_idx) as CharacterRig
		if rig and rig.visible:
			if pts > 0:
				rig.set_pose("win")
				rig.trigger_squash(Vector2(0.84, 1.24))
			elif pts < 0:
				rig.set_pose("loss")
				rig.trigger_squash(Vector2(1.22, 0.76))
			else:
				rig.set_pose("idle")

		var slot_rect: Rect2 = strip_slots.get(seat_idx, Rect2(960, 820, 120, 60))
		var label_text: String = "+%d" % pts if pts > 0 else str(pts)
		var label_col: Color = Palette.DARK_TEAL if pts > 0 else (Palette.RED if pts < 0 else Palette.NAVY)
		_callouts.append({
			"pos": Vector2(slot_rect.get_center().x, slot_rect.end.y + 52.0),
			"text": label_text,
			"color": label_col,
			"age": 0.0,
			"duration": SETTLE_SEC * 0.9,
		})


func _finish_round() -> void:
	var sort_keys: Dictionary = {}
	for seat_idx in _seat_order:
		sort_keys[seat_idx] = [
			float(scores.get(seat_idx, 0)),
			float(_checks_paid.get(seat_idx, 0)),
		]
	finish_with_sort_keys(sort_keys)


func _step_visual_fx(delta: float) -> void:
	if _phase_timer.phase_name == PHASE_REVEAL or _phase_timer.phase_name == PHASE_SETTLE:
		_stamp_anim = minf(1.0, _stamp_anim + delta / 0.18)

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var mag: float = 7.0 * (_shake_timer / 0.22)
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
	var board_y: float = header_rect.end.y + PANEL_GAP
	var pay_rect := Rect2(Vector2(origin.x, board_y), Vector2(COLUMN_WIDTH, SPLIT_BOARD_HEIGHT))
	var dodge_rect := Rect2(Vector2(origin.x + COLUMN_WIDTH + COLUMN_GAP, board_y), Vector2(COLUMN_WIDTH, SPLIT_BOARD_HEIGHT))

	var tray_top_offset: float = 148.0
	var tray_bottom_pad: float = 44.0
	var pay_tray := Rect2(
		Vector2(pay_rect.position.x + 20.0, pay_rect.position.y + tray_top_offset),
		Vector2(pay_rect.size.x - 40.0, pay_rect.size.y - tray_top_offset - tray_bottom_pad)
	)
	var dodge_tray := Rect2(
		Vector2(dodge_rect.position.x + 20.0, dodge_rect.position.y + tray_top_offset),
		Vector2(dodge_rect.size.x - 40.0, dodge_rect.size.y - tray_top_offset - tray_bottom_pad)
	)

	var strip_rect := Rect2(
		Vector2(origin.x, pay_rect.end.y + PANEL_GAP),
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
			Vector2(start_x + float(i) * (slot_w + slot_gap), strip_rect.position.y + 10.0),
			Vector2(slot_w, STATUS_STRIP_HEIGHT - 20.0)
		)

	return {
		"vp": vp,
		"header": header_rect,
		"pay": pay_rect,
		"dodge": dodge_rect,
		"pay_tray": pay_tray,
		"dodge_tray": dodge_tray,
		"strip": strip_rect,
		"strip_slots": strip_slots,
	}


func _draw() -> void:
	var layout: Dictionary = _compute_layout()
	var vp: Vector2 = layout["vp"]
	var font: Font = Palette.get_display_font()

	# Warm paper backdrop with subtle poster frame
	draw_rect(Rect2(Vector2.ZERO, vp), Palette.PAPER, true)
	_draw_receipt_header(layout["header"], font)
	_draw_choice_column(layout["pay"], layout["pay_tray"], true, font)
	_draw_choice_column(layout["dodge"], layout["dodge_tray"], false, font)
	_draw_status_strip(layout["strip"], layout["strip_slots"], font)


func _draw_receipt_header(rect: Rect2, font: Font) -> void:
	var r: Rect2 = Rect2(rect.position + _shake_offset * 0.3, rect.size)
	# Screen-print offset shadow
	draw_rect(Rect2(r.position + Vector2(6.0, 6.0), r.size), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.16), true)
	draw_rect(r, Palette.PAPER, true)
	draw_rect(r, Palette.NAVY, false, 5.0)

	# Decorative receipt teeth along bottom inside border
	var tooth_w: float = 26.0
	var tooth_count: int = int(r.size.x / tooth_w)
	for i in range(tooth_count):
		var tx: float = r.position.x + float(i) * tooth_w
		var pts := PackedVector2Array([
			Vector2(tx + 3.0, r.end.y),
			Vector2(tx + tooth_w * 0.5, r.end.y - 8.0),
			Vector2(tx + tooth_w - 3.0, r.end.y),
		])
		draw_colored_polygon(pts, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.12))

	var check_num: int = mini(_phase_timer.cycle_index + 1, CHECKS_PER_ROUND)
	var check_text: String = "CHECK %d / %d" % [check_num, CHECKS_PER_ROUND]
	draw_string(font, Vector2(r.position.x + 28.0, r.position.y + 62.0), check_text, HORIZONTAL_ALIGNMENT_LEFT, 360.0, 52, Palette.NAVY)

	var need_text: String = "NEED %d OF %d TO PAY" % [_payers_required, active_seats.size()]
	draw_string(font, Vector2(r.position.x + 28.0, r.position.y + 102.0), need_text, HORIZONTAL_ALIGNMENT_LEFT, 480.0, 30, Palette.DARK_TEAL)

	# Stakes badge in center
	var is_final: bool = check_num == CHECKS_PER_ROUND
	var pulse_scale: float = 1.0
	if is_final:
		pulse_scale = 1.0 + 0.04 * sin(_visual_time * TAU * flash_hz(FINAL_CHECK_PULSE_HZ))
	var badge_w: float = 340.0 * pulse_scale
	var badge_h: float = 72.0 * pulse_scale
	var badge_rect := Rect2(
		Vector2(r.get_center().x - badge_w * 0.5, r.position.y + 22.0 + (72.0 - badge_h) * 0.5),
		Vector2(badge_w, badge_h)
	)
	var badge_bg: Color = Palette.RED if is_final else Palette.MUSTARD
	var badge_fg: Color = Palette.PAPER if is_final else Palette.NAVY
	draw_rect(badge_rect, badge_bg, true)
	draw_rect(badge_rect, Palette.NAVY, false, 4.0)
	var stakes_text: String = "x%d FINAL CHECK!" % _current_mult if is_final else "x%d STAKES" % _current_mult
	draw_string(font, Vector2(badge_rect.position.x, badge_rect.position.y + badge_rect.size.y * 0.72), stakes_text, HORIZONTAL_ALIGNMENT_CENTER, badge_rect.size.x, 42, badge_fg)

	# Right-hand phase pill
	var phase_label: String = "SECRET PICK"
	var phase_bg: Color = Palette.DARK_TEAL
	var phase_fg: Color = Palette.PAPER
	if _phase_timer.phase_name == PHASE_REVEAL:
		phase_label = "REVEAL!"
		phase_bg = Palette.MUSTARD
		phase_fg = Palette.NAVY
	elif _phase_timer.phase_name == PHASE_SETTLE:
		phase_label = "SCORE UPDATE"
		phase_bg = Palette.NAVY
		phase_fg = Palette.PAPER

	var pill_rect := Rect2(Vector2(r.end.x - 290.0, r.position.y + 24.0), Vector2(262.0, 68.0))
	draw_rect(pill_rect, phase_bg, true)
	draw_rect(pill_rect, Palette.NAVY, false, 4.0)
	draw_string(font, Vector2(pill_rect.position.x, pill_rect.position.y + 47.0), phase_label, HORIZONTAL_ALIGNMENT_CENTER, pill_rect.size.x, 34, phase_fg)

	# Draining phase progress bar at bottom of header
	var bar_rect := Rect2(Vector2(r.position.x + 24.0, r.end.y - 28.0), Vector2(r.size.x - 48.0, 16.0))
	draw_rect(bar_rect, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.14), true)
	var fill_ratio: float = clampf(1.0 - _phase_timer.phase_progress(), 0.0, 1.0)
	var bar_col: Color = Palette.DARK_TEAL if _phase_timer.phase_name == PHASE_PICKING else (Palette.MUSTARD if _phase_timer.phase_name == PHASE_REVEAL else Palette.NAVY)
	if _phase_timer.phase_name == PHASE_PICKING and fill_ratio < 0.25:
		bar_col = Palette.RED
	draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * fill_ratio, bar_rect.size.y)), bar_col, true)
	draw_rect(bar_rect, Palette.NAVY, false, 2.5)


func _draw_choice_column(rect: Rect2, tray_rect: Rect2, is_pay: bool, font: Font) -> void:
	var r: Rect2 = Rect2(rect.position + _shake_offset * 0.45, rect.size)
	draw_rect(Rect2(r.position + Vector2(6.0, 6.0), r.size), Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.16), true)
	draw_rect(r, Palette.PAPER, true)

	# Column header band
	var head_h: float = 76.0
	var head_rect := Rect2(r.position, Vector2(r.size.x, head_h))
	var head_col: Color = Palette.DARK_TEAL if is_pay else Palette.RED
	draw_rect(head_rect, head_col, true)
	var title: String = "A : PAY THE CHECK" if is_pay else "B : DODGE THE CHECK"
	draw_string(font, Vector2(head_rect.position.x, head_rect.position.y + 54.0), title, HORIZONTAL_ALIGNMENT_CENTER, head_rect.size.x, 46, Palette.PAPER)

	# Scaled payoff rule bar
	var sub_rect := Rect2(Vector2(r.position.x, head_rect.end.y), Vector2(r.size.x, 46.0))
	draw_rect(sub_rect, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.08), true)
	draw_line(Vector2(r.position.x, head_rect.end.y), Vector2(r.end.x, head_rect.end.y), Palette.NAVY, 3.0)
	draw_line(Vector2(r.position.x, sub_rect.end.y), Vector2(r.end.x, sub_rect.end.y), Palette.NAVY, 3.0)

	var cov_pts: int = (PAY_COVERED_POINTS if is_pay else DODGE_COVERED_POINTS) * _current_mult
	var bnc_pts: int = (PAY_BOUNCED_POINTS if is_pay else DODGE_BOUNCED_POINTS) * _current_mult
	var cov_str: String = "+%d" % cov_pts if cov_pts > 0 else str(cov_pts)
	var bnc_str: String = "+%d" % bnc_pts if bnc_pts > 0 else str(bnc_pts)
	var rule_line: String = "COVERED: %s   /   BOUNCED: %s" % [cov_str, bnc_str]
	draw_string(font, Vector2(sub_rect.position.x, sub_rect.position.y + 33.0), rule_line, HORIZONTAL_ALIGNMENT_CENTER, sub_rect.size.x, 28, Palette.NAVY)

	# Interior content: strictly sealed during PICKING
	if _phase_timer.phase_name == PHASE_PICKING:
		var inner := Rect2(tray_rect.position + _shake_offset * 0.45, tray_rect.size)
		draw_rect(inner, Color(head_col.r, head_col.g, head_col.b, 0.06), true)
		draw_rect(inner, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.22), false, 2.5)
		var seal_title: String = "PICKS SEALED"
		var seal_sub: String = "PRESS A TO PAY" if is_pay else "PRESS B TO DODGE"
		draw_string(font, Vector2(inner.position.x, inner.get_center().y - 8.0), seal_title, HORIZONTAL_ALIGNMENT_CENTER, inner.size.x, 42, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.42))
		draw_string(font, Vector2(inner.position.x, inner.get_center().y + 36.0), seal_sub, HORIZONTAL_ALIGNMENT_CENTER, inner.size.x, 28, head_col)
	else:
		# Footer count bar during REVEAL and SETTLE
		var count_val: int = _revealed_payers if is_pay else _revealed_dodgers
		var footer_text: String = "%d PAID" % count_val if is_pay else "%d DODGED" % count_val
		draw_string(font, Vector2(r.position.x, r.end.y - 14.0), footer_text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 30, head_col)

	# Outer column border
	draw_rect(r, Palette.NAVY, false, 5.0)


func _draw_status_strip(strip_rect: Rect2, strip_slots: Dictionary, font: Font) -> void:
	draw_rect(strip_rect, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.05), true)
	draw_rect(strip_rect, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.20), false, 2.5)

	for seat_idx in _seat_order:
		var base_rect: Rect2 = strip_slots[seat_idx]
		var has_pick: bool = _secret.has_choice(seat_idx)
		var p_tag: String = "P%d" % (seat_idx + 1)

		if _phase_timer.phase_name == PHASE_PICKING:
			if has_pick:
				# Identical neutral cue regardless of PAY vs DODGE
				var pulse: float = _secret.pulse_ratio(seat_idx)
				var grow_px: float = pulse * 6.0
				var badge_rect: Rect2 = base_rect.grow(grow_px)
				draw_rect(badge_rect, Palette.MUSTARD, true)
				draw_rect(badge_rect, Palette.NAVY, false, 4.0)
				draw_string(font, Vector2(badge_rect.position.x, badge_rect.position.y + badge_rect.size.y * 0.68), "%s  LOCKED" % p_tag, HORIZONTAL_ALIGNMENT_CENTER, badge_rect.size.x, 30, Palette.NAVY)
			else:
				draw_rect(base_rect, Palette.PAPER, true)
				draw_rect(base_rect, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.35), false, 2.5)
				draw_string(font, Vector2(base_rect.position.x, base_rect.position.y + base_rect.size.y * 0.68), "%s  ..." % p_tag, HORIZONTAL_ALIGNMENT_CENTER, base_rect.size.x, 28, Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, 0.48))
		else:
			if not has_pick:
				draw_rect(base_rect, Palette.RED, true)
				draw_rect(base_rect, Palette.NAVY, false, 3.5)
				draw_string(font, Vector2(base_rect.position.x, base_rect.position.y + base_rect.size.y * 0.68), "%s  NO PICK" % p_tag, HORIZONTAL_ALIGNMENT_CENTER, base_rect.size.x, 26, Palette.PAPER)
			else:
				var choice: int = int(_secret.get_choice(seat_idx, CHOICE_NONE))
				var bg: Color = Palette.DARK_TEAL if choice == CHOICE_PAY else Palette.RED
				var tag_txt: String = "%s  PAID" % p_tag if choice == CHOICE_PAY else "%s  DODGED" % p_tag
				draw_rect(base_rect, bg, true)
				draw_rect(base_rect, Palette.NAVY, false, 3.5)
				draw_string(font, Vector2(base_rect.position.x, base_rect.position.y + base_rect.size.y * 0.68), tag_txt, HORIZONTAL_ALIGNMENT_CENTER, base_rect.size.x, 26, Palette.PAPER)


func _draw_effects_layer() -> void:
	var font: Font = Palette.get_display_font()
	var layout: Dictionary = _compute_layout()

	# Verdict rubber stamp across the upper center seam during REVEAL and SETTLE (never obscures portraits)
	if _phase_timer.phase_name == PHASE_REVEAL or _phase_timer.phase_name == PHASE_SETTLE:
		var pay_rect: Rect2 = layout["pay"]
		var center := Vector2(pay_rect.end.x + COLUMN_GAP * 0.5, pay_rect.position.y + 42.0) + _shake_offset
		var slam_t: float = clampf(_stamp_anim, 0.0, 1.0)
		var scale_f: float = lerpf(1.45, 1.0, 1.0 - pow(1.0 - slam_t, 3.0))
		var stamp_col: Color = Palette.DARK_TEAL if _revealed_covered else Palette.RED
		var stamp_title: String = "COVERED!" if _revealed_covered else "BOUNCED!"
		var stamp_sub: String = "%d / %d PAID" % [_revealed_payers, _payers_required]

		_effects_layer.draw_set_transform(center, deg_to_rad(-5.0), Vector2(scale_f, scale_f))
		var box := Rect2(Vector2(-156.0, -52.0), Vector2(312.0, 104.0))
		_effects_layer.draw_rect(box.grow(7.0), Palette.PAPER, true)
		_effects_layer.draw_rect(box, stamp_col, true)
		_effects_layer.draw_rect(box, Palette.NAVY, false, 5.0)
		_effects_layer.draw_rect(box.grow(-7.0), Palette.PAPER, false, 2.0)
		_effects_layer.draw_string(font, Vector2(box.position.x, 6.0), stamp_title, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 50, Palette.PAPER)
		_effects_layer.draw_string(font, Vector2(box.position.x, 38.0), stamp_sub, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 26, Palette.PAPER)
		_effects_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Rising signed score delta callouts during SETTLE
	for c in _callouts:
		var age: float = float(c["age"])
		var dur: float = float(c["duration"])
		if age >= dur:
			continue
		var t: float = clampf(age / dur, 0.0, 1.0)
		var alpha: float = 1.0 - smoothstep(0.65, 1.0, t)
		var base_pos: Vector2 = c["pos"]
		var draw_pos := base_pos + Vector2(0.0, -32.0 * t)
		var col: Color = c["color"]
		col.a = alpha
		var bg_col := Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.92 * alpha)
		var border_col := Color(Palette.NAVY.r, Palette.NAVY.g, Palette.NAVY.b, alpha)
		var pill := Rect2(draw_pos - Vector2(54.0, 36.0), Vector2(108.0, 44.0))
		_effects_layer.draw_rect(pill, bg_col, true)
		_effects_layer.draw_rect(pill, border_col, false, 3.0)
		_effects_layer.draw_string(font, Vector2(pill.position.x, pill.position.y + 34.0), str(c["text"]), HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 34, col)
