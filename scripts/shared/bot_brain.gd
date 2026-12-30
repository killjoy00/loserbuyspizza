class_name BotBrain
extends RefCounted
## Seeded bot input stub (same seed -> same behavior) for solo 2-8p testing.

var seat_index: int = 0
var move_vector: Vector2 = Vector2.ZERO
var _rng := RandomNumberGenerator.new()
var _dir_timer: float = 0.0
var _action_timer: float = 0.0
var held: Dictionary = {} # button -> bool, set by game-specific bot logic
var _taps: Dictionary = {}


func _init(p_seat_index: int, p_seed: int = 0) -> void:
	seat_index = p_seat_index
	var base_seed: int = p_seed if p_seed != 0 else 1000
	_rng.seed = base_seed + p_seat_index * 97
	_pick_new_direction()
	_action_timer = _rng.randf_range(0.6, 1.8)


func step(delta: float) -> void:
	_dir_timer -= delta
	if _dir_timer <= 0.0:
		_pick_new_direction()

	_action_timer -= delta
	if _action_timer <= 0.0:
		tap("confirm")
		_action_timer = _rng.randf_range(0.8, 2.2)


func tap(button: String) -> void:
	_taps[button] = true


func consume_tap(button: String) -> bool:
	return _taps.erase(button)


func _pick_new_direction() -> void:
	var angle: float = _rng.randf_range(0.0, TAU)
	move_vector = Vector2(cos(angle), sin(angle)) * _rng.randf_range(0.45, 1.0)
	_dir_timer = _rng.randf_range(0.5, 1.5)
