class_name BotBrain
extends RefCounted
## Simple deterministic-ish bot input stub so 2-8 player rounds can be solo-tested.

var seat_index: int = 0
var move_vector: Vector2 = Vector2.ZERO
var _rng := RandomNumberGenerator.new()
var _dir_timer: float = 0.0
var _action_timer: float = 0.0
var _pending_action: bool = false


func _init(p_seat_index: int) -> void:
	seat_index = p_seat_index
	_rng.seed = 1000 + p_seat_index * 97 + int(Time.get_ticks_msec() % 997)
	_pick_new_direction()
	_action_timer = _rng.randf_range(0.6, 1.8)


func step(delta: float) -> void:
	_dir_timer -= delta
	if _dir_timer <= 0.0:
		_pick_new_direction()

	_action_timer -= delta
	if _action_timer <= 0.0:
		_pending_action = true
		_action_timer = _rng.randf_range(0.8, 2.2)


func consume_action_press() -> bool:
	if _pending_action:
		_pending_action = false
		return true
	return false


func _pick_new_direction() -> void:
	var angle: float = _rng.randf_range(0.0, TAU)
	move_vector = Vector2(cos(angle), sin(angle)) * _rng.randf_range(0.45, 1.0)
	_dir_timer = _rng.randf_range(0.5, 1.5)
