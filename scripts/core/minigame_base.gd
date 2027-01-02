class_name MinigameBase
extends Node2D
## Base class extended by every minigame.
## GameplayHost manages the intro ribbon, top stopwatch, and bottom P1-P8 seat plates.

signal score_changed(seat_index: int, new_score: int)
signal round_finished(result: RoundResult)

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")
const OVERTIME_CAP: float = 12.0 # longest reveal a game may play after 0:00
const BOT_REACTION: Dictionary = {"easy": 0.45, "normal": 0.18} # seconds behind the play; hard bots act at once
const BOT_FUMBLE: Dictionary = {"easy": 0.5, "normal": 0.15} # share of button presses that never happen
const BOT_PACE: Dictionary = {"easy": 0.65, "normal": 0.85} # share of full stick
const BOT_SKILL: Dictionary = {"easy": 0.55, "normal": 0.8, "hard": 1.0} # scales a chance to be right, e.g. trivia
const SLIDE_SEC: float = 0.28 # SLIPPERY house rule: how long a stick takes to catch up

var meta: MinigameMeta
var active_seats: Array[Dictionary] = [] # [{seat_index, character_id, is_bot, team_id}]
var scores: Dictionary = {} # seat_index (int) -> int
var seat_teams: Dictionary = {} # seat_index (int) -> int
var is_running: bool = false
var time_remaining: float = 60.0
var rng_seed: int = 0 # same seed + same inputs = same round
var format: String = "Free-for-all" # resolved for this headcount
var scoring_mode: String = "Individual" # resolved for this headcount
var rng := RandomNumberGenerator.new() # gameplay only
var fx_rng := RandomNumberGenerator.new() # shake, sparks: must never change an outcome
var house_rule: String = "" # HouseRules key, set before setup_round()
var bot_level: String = "hard" # easy | normal | hard, set before setup_round()
var stats: Dictionary = {} # seat_index -> {presses, moving, time}, for the awards

var _overtime: float = 0.0
var _bot_brains: Dictionary = {} # seat_index -> BotBrain
var _finished: bool = false
var _clock: float = 0.0
var _repeat_tick: bool = false # second tick of a DOUBLE SPEED frame
var _slides: Dictionary = {} # "seat:input" -> current value under SLIPPERY
var _bot_hands: Dictionary = {} # "seat:input" -> what a slower bot is doing or about to press
var _bot_rng := RandomNumberGenerator.new()
var _bot_pressing: Dictionary = {} # "seat:input" -> true while a bot keeps the button down
var _stick_counted_at: Dictionary = {} # seat_index -> _clock, so a stick read twice in a tick counts once
var _tick_delta: float = 1.0 / 60.0


func setup_round(game_meta: MinigameMeta, seats: Array[Dictionary], p_seed: int = 0) -> void:
	meta = game_meta
	rng_seed = p_seed if p_seed != 0 else randi()
	rng.seed = rng_seed
	fx_rng.seed = rng_seed + 2
	set(&"round_seed", rng_seed) # no-op unless the game keeps its own seed, as Last Float does
	format = meta.format_for(seats.size()) if meta else "Free-for-all"
	scoring_mode = meta.scoring_for(seats.size()) if meta else "Individual"
	_overtime = 0.0
	_clock = 0.0
	_repeat_tick = false
	_slides.clear()
	_bot_hands.clear()
	_bot_pressing.clear()
	_stick_counted_at.clear()
	active_seats.assign(seats.duplicate(true))
	time_remaining = float(meta.duration_sec) if meta else 60.0
	scores.clear()
	seat_teams.clear()
	_bot_brains.clear()
	_bot_rng.seed = rng_seed + 1
	stats.clear()
	_finished = false
	is_running = false

	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var seat_idx: int = int(seat["seat_index"])
		scores[seat_idx] = 0
		stats[seat_idx] = {"presses": 0, "moving": 0.0, "time": 0.0}
		if seat.has("team_id"):
			seat_teams[seat_idx] = int(seat["team_id"])
		else:
			seat_teams[seat_idx] = _default_team_for_seat(i, active_seats.size())
		if bool(seat.get("is_bot", false)):
			_bot_brains[seat_idx] = BotBrain.new(seat_idx, rng_seed)

	_on_minigame_setup()


func start_round() -> void:
	is_running = true
	_on_minigame_start()
	_end_if_no_contest() # someone may have left during the instructions


## DOUBLE SPEED plays two normal ticks a frame. One long tick would let fast things pass through each other.
func _physics_process(delta: float) -> void:
	for i in _ticks_per_frame():
		_repeat_tick = i > 0
		_tick(delta)
	_repeat_tick = false


func _ticks_per_frame() -> int:
	return 2 if house_rule == "double_speed" else 1


func _tick(delta: float) -> void:
	if not is_running or _finished:
		return
	_tick_delta = delta
	_clock += delta
	_count_human_presses()
	for brain in _bot_brains.values():
		brain.step(delta)
	time_remaining = maxf(0.0, time_remaining - delta)
	_on_minigame_tick(delta)
	if time_remaining > 0.0 or _finished:
		return
	if _overtime == 0.0:
		_on_minigame_time_up() # once; a game may keep ticking to play out a reveal
	_overtime += delta
	if _overtime > OVERTIME_CAP and not _finished:
		push_error("%s never finished after time-up" % name)
		finish_with_current_scores()


## Override in each minigame to build the arena and place players before the intro peels away.
func _on_minigame_setup() -> void:
	pass


## Override in each minigame when the stopwatch starts and controls unlock.
func _on_minigame_start() -> void:
	pass


## Override in each minigame for per-frame gameplay updates.
func _on_minigame_tick(_delta: float) -> void:
	pass


## Override if the round resolves differently when the timer reaches 0.
func _on_minigame_time_up() -> void:
	finish_with_current_scores()


## Override if the game holds anything of a seat's beyond `_seat_order`, `_players` and `_rigs`:
## projectiles they own, a role someone else must take over. Runs while the seat is still in place.
func _on_seat_leaving(_seat_index: int) -> void:
	pass


## A player left the match, so they vanish and the round goes on without them.
func remove_seat(seat_index: int) -> void:
	if not scores.has(seat_index):
		return
	_on_seat_leaving(seat_index)
	active_seats.assign(active_seats.filter(func(s: Dictionary) -> bool: return int(s["seat_index"]) != seat_index))
	for per_seat: Dictionary in [scores, seat_teams, stats, _bot_brains, _stick_counted_at]:
		per_seat.erase(seat_index)
	var prefix: String = "%d:" % seat_index
	for cache: Dictionary in [_slides, _bot_hands, _bot_pressing]:
		for k in cache.keys():
			if str(k).begins_with(prefix):
				cache.erase(k)
	var order: Variant = get(&"_seat_order")
	if order is Array:
		order.erase(seat_index)
	for holder: StringName in [&"_players", &"_rigs"]:
		var by_seat: Variant = get(holder)
		if by_seat is Dictionary and by_seat.has(seat_index):
			var entry: Variant = by_seat[seat_index]
			var rig: Variant = entry.get("rig") if (holder == &"_players" and entry is Dictionary) else entry
			if rig is Node and is_instance_valid(rig):
				(rig as Node).queue_free()
			by_seat.erase(seat_index)
	queue_redraw() # nothing ticks during the instructions, so their name tag would stay on screen
	for child in get_children():
		if child is CanvasItem:
			child.queue_redraw()
	_end_if_no_contest()


func _end_if_no_contest() -> void:
	if is_running and (active_seats.size() < 2 or _sides_left() < 2):
		finish_with_current_scores()


## How many players or teams still compete. Override if partners share a side in a way `seat_teams` does not say.
func _sides_left() -> int:
	if not scoring_mode in ["Fixed Teams", "Fixed 1vRest", "Pairs"]:
		return active_seats.size()
	var sides: Dictionary = {}
	for team: int in seat_teams.values():
		sides[team] = true
	return sides.size()


func set_seat_score(seat_index: int, value: int) -> void:
	if not scores.has(seat_index):
		return
	scores[seat_index] = value
	score_changed.emit(seat_index, value)


func add_seat_score(seat_index: int, delta_points: int) -> void:
	if not scores.has(seat_index):
		return
	set_seat_score(seat_index, int(scores[seat_index]) + delta_points)


func finish_with_current_scores(coop_ok: bool = true) -> void:
	if _finished:
		return
	_finished = true
	is_running = false
	round_finished.emit(RoundResult.from_raw_scores(meta, scores, seat_teams, coop_ok, scoring_mode))


static func _sort_key_less(a: Array, b: Array) -> bool:
	var n: int = mini(a.size(), b.size())
	for i in range(n):
		var fa: float = float(a[i])
		var fb: float = float(b[i])
		if not is_equal_approx(fa, fb):
			return fa < fb
	return a.size() < b.size()


## For survival, races, and secondary tiebreaks, where the SeatPlate number alone is not the ranking.
## keys: seat_index -> Array of floats, compared left to right, higher is better. Equal arrays tie.
func finish_with_sort_keys(keys: Dictionary) -> void:
	var ranks: Dictionary = {}
	var key_seats: Array = keys.keys()
	for a in key_seats:
		var better_than: int = 0
		for b in key_seats:
			if _sort_key_less(keys[b], keys[a]):
				better_than += 1
		var rank_val: float = float(better_than)
		if scoring_mode in ["Pairs", "Fixed Teams"] and seat_teams.has(a):
			var members: int = maxi(1, seat_teams.values().count(seat_teams[a]))
			rank_val /= float(members)
		ranks[a] = rank_val
	finish_with_result(RoundResult.from_raw_scores(meta, ranks, seat_teams, true, scoring_mode))


## For team games. Ranks teams by the totals on screen. Adding up seat scores instead would rob a team that lost a player.
## totals: team id -> score.
func finish_with_team_totals(totals: Dictionary) -> void:
	var shares: Dictionary = {}
	for seat_index: int in seat_teams:
		var team: int = seat_teams[seat_index]
		var members: int = maxi(1, seat_teams.values().count(team))
		shares[seat_index] = float(totals.get(team, 0.0)) / float(members)
	finish_with_result(RoundResult.from_raw_scores(meta, shares, seat_teams, true, scoring_mode))


func finish_with_result(result: RoundResult) -> void:
	if _finished:
		return
	_finished = true
	is_running = false
	round_finished.emit(result)


func get_seat_move_vector(seat_index: int) -> Vector2:
	if _bot_brains.has(seat_index):
		return _bot_brains[seat_index].move_vector
	var move: Vector2 = InputRouter.get_move_vector(seat_index)
	_count_stick(seat_index, move.length())
	if house_rule == "mirrored":
		move.x = -move.x
	return _slip(seat_index, "move", move)


func is_seat_action_just_pressed(seat_index: int) -> bool:
	if _bot_brains.has(seat_index):
		return _bot_brains[seat_index].consume_tap("confirm")
	return not _repeat_tick and InputRouter.is_action_just_pressed(seat_index)


func is_seat_secondary_just_pressed(seat_index: int) -> bool:
	return is_seat_just_pressed(seat_index, "cancel")


func is_seat_just_pressed(seat_index: int, button: String) -> bool:
	if _bot_brains.has(seat_index):
		return _bot_brains[seat_index].consume_tap(button)
	return not _repeat_tick and InputRouter.is_just_pressed(seat_index, button)


func is_seat_held(seat_index: int, button: String) -> bool:
	if _bot_brains.has(seat_index):
		return bool(_bot_brains[seat_index].held.get(button, false))
	return InputRouter.is_held(seat_index, button)


func is_seat_connected(seat_index: int) -> bool:
	return _bot_brains.has(seat_index) or InputRouter.is_seat_connected(seat_index)


## Every bot decision goes through here once a tick, so BOTS: EASY / NORMAL / HARD works in every game.
## wanted: what a perfect bot would do now: a Vector2, float or bool, or a Dictionary of them.
## A bool counts as a button press unless its key is in `held`.
func bot_play(seat_index: int, wanted: Variant, held: Array = [], channel: String = "") -> Variant:
	if not wanted is Dictionary:
		var k: String = channel if not channel.is_empty() else str(typeof(wanted))
		return _bot_input(seat_index, k, wanted, false)
	var out: Dictionary = {}
	for key: String in wanted:
		out[key] = _bot_input(seat_index, key, wanted[key], held.has(key))
	return out


func _bot_input(seat_index: int, key: String, wanted: Variant, is_held: bool) -> Variant:
	var id: String = "%d:%s" % [seat_index, key]
	var is_press: bool = wanted is bool and not is_held
	var out: Variant = wanted
	if BOT_REACTION.has(bot_level):
		var hand: Dictionary = _bot_hands.get_or_add(id, {"at": -1.0, "value": wanted})
		if not is_press: # keeps doing the last thing until it notices the change
			if _clock >= float(hand["at"]):
				hand["at"] = _clock + float(BOT_REACTION[bot_level]) * _bot_rng.randf_range(0.7, 1.3)
				hand["value"] = wanted
			out = hand["value"] if hand["value"] is bool else hand["value"] * float(BOT_PACE[bot_level])
		elif float(hand["at"]) < 0.0: # sees the moment, then presses late
			if wanted:
				hand["at"] = _clock + float(BOT_REACTION[bot_level]) * _bot_rng.randf_range(0.7, 1.3)
			out = false
		else:
			out = _clock >= float(hand["at"]) and _bot_rng.randf() >= float(BOT_FUMBLE[bot_level])
			if _clock >= float(hand["at"]):
				hand["at"] = -1.0
	if is_press:
		if out and not _bot_pressing.get(id, false) and stats.has(seat_index):
			stats[seat_index]["presses"] += 1
		_bot_pressing[id] = out
		return out
	if out is bool:
		return out
	if out is Vector2 or out is float:
		_count_stick(seat_index, (out as Vector2).length() if out is Vector2 else absf(out))
	return _slip(seat_index, key, out)


## SLIPPERY: the stick eases toward where it points instead of getting there at once.
func _slip(seat_index: int, key: String, target: Variant) -> Variant:
	if house_rule != "slippery":
		return target
	var id: String = "%d:%s" % [seat_index, key]
	var slide: Dictionary = _slides.get_or_add(id, {"at": _clock, "value": target * 0.0})
	slide["value"] = lerp(slide["value"], target, 1.0 - exp(-(_clock - float(slide["at"])) / SLIDE_SEC))
	slide["at"] = _clock
	return slide["value"]


## Anything that flashes multiplies time by this, so DOUBLE SPEED cannot push it past the 3 Hz safety limit.
func flash_hz(hz: float) -> float:
	return hz / float(_ticks_per_frame())


## Bots are counted in bot_play().
func _count_human_presses() -> void:
	for seat_index: int in stats:
		if _repeat_tick or _bot_brains.has(seat_index):
			continue
		for button: String in ["confirm", "cancel"]:
			stats[seat_index]["presses"] += int(InputRouter.is_just_pressed(seat_index, button))


## Time counts only while the game reads this stick: a player who is knocked out is not standing still.
func _count_stick(seat_index: int, push: float) -> void:
	if not stats.has(seat_index) or HouseRules.is_reading_game(meta) or _stick_counted_at.get(seat_index, -1.0) == _clock:
		return
	_stick_counted_at[seat_index] = _clock
	stats[seat_index]["time"] += _tick_delta
	stats[seat_index]["moving"] += _tick_delta * float(push > 0.3)


func spawn_character_rig(seat: Dictionary, world_pos: Vector2) -> CharacterRig:
	var rig: CharacterRig = CHARACTER_RIG_SCENE.instantiate() as CharacterRig
	add_child(rig)
	rig.position = world_pos
	rig.configure(str(seat.get("character_id", "bolt")), int(seat.get("seat_index", 0)), true)
	return rig


func _default_team_for_seat(order_index: int, total: int) -> int:
	match format:
		"Teams":
			return order_index % 2
		"Pairs":
			return int(order_index / 2)
		"One vs. the rest":
			return 0 if order_index == 0 else 1
		_:
			return order_index if total > 0 else 0
