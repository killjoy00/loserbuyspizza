class_name MinigameBase
extends Node2D
## Base class extended by every one of the 93 minigames.
## GameplayHost manages the intro ribbon, top stopwatch, and bottom P1-P8 seat plates.

signal score_changed(seat_index: int, new_score: int)
signal round_finished(result: RoundResult)

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")

var meta: MinigameMeta
var active_seats: Array[Dictionary] = [] # [{seat_index, character_id, is_bot, team_id}]
var scores: Dictionary = {} # seat_index (int) -> int
var seat_teams: Dictionary = {} # seat_index (int) -> int
var is_running: bool = false
var time_remaining: float = 60.0

var _bot_brains: Dictionary = {} # seat_index -> BotBrain
var _finished: bool = false


func setup_round(game_meta: MinigameMeta, seats: Array[Dictionary]) -> void:
	meta = game_meta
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
			_bot_brains[seat_idx] = BotBrain.new(seat_idx)

	_on_minigame_setup()


func start_round() -> void:
	is_running = true
	_on_minigame_start()


func _process(delta: float) -> void:
	if not is_running or _finished:
		return
	for brain in _bot_brains.values():
		brain.step(delta)
	time_remaining = maxf(0.0, time_remaining - delta)
	_on_minigame_tick(delta)
	if time_remaining <= 0.0 and not _finished:
		_on_minigame_time_up()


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
	var mode: String = meta.scoring_mode if meta else "Individual"
	var res := RoundResult.from_raw_scores(meta, scores, seat_teams, coop_ok, mode)
	round_finished.emit(res)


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
		return _bot_brains[seat_index].consume_action_press()
	return InputRouter.is_action_just_pressed(seat_index)


func is_seat_secondary_just_pressed(seat_index: int) -> bool:
	if _bot_brains.has(seat_index):
		return false
	return InputRouter.is_secondary_just_pressed(seat_index)


func spawn_character_rig(seat: Dictionary, world_pos: Vector2) -> CharacterRig:
	var rig: CharacterRig = CHARACTER_RIG_SCENE.instantiate() as CharacterRig
	add_child(rig)
	rig.position = world_pos
	rig.configure(str(seat.get("character_id", "bolt")), int(seat.get("seat_index", 0)), true)
	return rig


func _default_team_for_seat(order_index: int, total: int) -> int:
	var fmt: String = meta.format if meta else "Free-for-all"
	match fmt:
		"Teams":
			return order_index % 2
		"Pairs":
			return int(order_index / 2)
		"One vs. the rest":
			return 0 if order_index == 0 else 1
		_:
			return order_index if total > 0 else 0
