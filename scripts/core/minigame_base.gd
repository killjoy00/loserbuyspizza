class_name MinigameBase
extends Node2D
## Base class extended by every one of the 93 minigames.
## GameplayHost manages the intro ribbon, top stopwatch, and bottom P1-P8 seat plates.

signal score_changed(seat_index: int, new_score: int)
signal round_finished(result: RoundResult)

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")
const OVERTIME_CAP: float = 12.0 # longest reveal a game may play after 0:00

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

var _overtime: float = 0.0
var _bot_brains: Dictionary = {} # seat_index -> BotBrain
var _finished: bool = false


func setup_round(game_meta: MinigameMeta, seats: Array[Dictionary], p_seed: int = 0) -> void:
	meta = game_meta
	rng_seed = p_seed if p_seed != 0 else randi()
	rng.seed = rng_seed
	set(&"round_seed", rng_seed) # no-op unless the game keeps its own seed, as Last Float does
	format = meta.format_for(seats.size())
	scoring_mode = meta.scoring_for(seats.size())
	_overtime = 0.0
	active_seats.assign(seats.duplicate(true))
	time_remaining = float(meta.duration_sec) if meta else 60.0
	scores.clear()
	seat_teams.clear()
	_bot_brains.clear()
	_finished = false
	is_running = false

	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var seat_idx: int = int(seat["seat_index"])
		scores[seat_idx] = 0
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


func _physics_process(delta: float) -> void:
	if not is_running or _finished:
		return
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


func set_seat_score(seat_index: int, value: int) -> void:
	scores[seat_index] = value
	score_changed.emit(seat_index, value)


func add_seat_score(seat_index: int, delta_points: int) -> void:
	set_seat_score(seat_index, int(scores.get(seat_index, 0)) + delta_points)


func finish_with_current_scores(coop_ok: bool = true) -> void:
	if _finished:
		return
	_finished = true
	is_running = false
	round_finished.emit(RoundResult.from_raw_scores(meta, scores, seat_teams, coop_ok, scoring_mode))


## For survival, races, and secondary tiebreaks, where the SeatPlate number alone is not the ranking.
## keys: seat_index -> Array of floats, compared left to right, higher is better. Equal arrays tie.
func finish_with_sort_keys(keys: Dictionary) -> void:
	var ranks: Dictionary = {}
	for a in keys:
		ranks[a] = float(keys.keys().filter(func(b) -> bool: return keys[b] < keys[a]).size())
	finish_with_result(RoundResult.from_raw_scores(meta, ranks, seat_teams, true, scoring_mode))


func finish_with_result(result: RoundResult) -> void:
	if _finished:
		return
	_finished = true
	is_running = false
	round_finished.emit(result)


func get_seat_move_vector(seat_index: int) -> Vector2:
	if _bot_brains.has(seat_index):
		return _bot_brains[seat_index].move_vector
	return InputRouter.get_move_vector(seat_index)


func is_seat_action_just_pressed(seat_index: int) -> bool:
	if _bot_brains.has(seat_index):
		return _bot_brains[seat_index].consume_tap("confirm")
	return InputRouter.is_action_just_pressed(seat_index)


func is_seat_secondary_just_pressed(seat_index: int) -> bool:
	return is_seat_just_pressed(seat_index, "cancel")


func is_seat_just_pressed(seat_index: int, button: String) -> bool:
	if _bot_brains.has(seat_index):
		return _bot_brains[seat_index].consume_tap(button)
	return InputRouter.is_just_pressed(seat_index, button)


func is_seat_held(seat_index: int, button: String) -> bool:
	if _bot_brains.has(seat_index):
		return bool(_bot_brains[seat_index].held.get(button, false))
	return InputRouter.is_held(seat_index, button)


func is_seat_connected(seat_index: int) -> bool:
	return _bot_brains.has(seat_index) or InputRouter.is_seat_connected(seat_index)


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
