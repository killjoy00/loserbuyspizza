class_name SecretChoice
extends RefCounted
## Per-seat absolute secret-choice store with identical neutral visual pulse,
## identical optional controller rumble, and dominant-axis cardinal input with
## a neutral-return gate so held sticks never auto-lock on a new prompt.

const PULSE_DURATION: float = 0.24

const DIR_NONE: int = -1
const DIR_UP: int = 0
const DIR_RIGHT: int = 1
const DIR_DOWN: int = 2
const DIR_LEFT: int = 3

var rumble_weak: float = 0.30
var rumble_sec: float = 0.07

var _choices: Dictionary = {} # seat_index (int) -> Variant
var _pulse_timers: Dictionary = {} # seat_index (int) -> float
var _needs_neutral: Dictionary = {} # seat_index (int) -> bool
var _last_cardinal: Dictionary = {} # seat_index (int) -> int


func configure_rumble(weak: float, sec: float) -> void:
	rumble_weak = clampf(weak, 0.0, 1.0)
	rumble_sec = maxf(0.0, sec)


func reset(seat_indices: Array[int]) -> void:
	_choices.clear()
	_pulse_timers.clear()
	_needs_neutral.clear()
	_last_cardinal.clear()
	for seat_idx in seat_indices:
		_pulse_timers[seat_idx] = 0.0
		_needs_neutral[seat_idx] = false
		_last_cardinal[seat_idx] = DIR_NONE


func arm_neutral_gate(seat_index: int, move_vec: Vector2, neutral_threshold: float) -> void:
	var held: bool = move_vec.length() >= neutral_threshold
	_needs_neutral[seat_index] = held
	_last_cardinal[seat_index] = DIR_NONE


func read_cardinal_edge(seat_index: int, move_vec: Vector2, lock_threshold: float, neutral_threshold: float) -> int:
	if bool(_needs_neutral.get(seat_index, false)):
		if move_vec.length() < neutral_threshold:
			_needs_neutral[seat_index] = false
		return DIR_NONE

	var ax: float = absf(move_vec.x)
	var ay: float = absf(move_vec.y)
	var prev_dir: int = int(_last_cardinal.get(seat_index, DIR_NONE))
	var cur_dir: int = DIR_NONE
	if ax >= lock_threshold or ay >= lock_threshold:
		if ax >= ay:
			cur_dir = DIR_RIGHT if move_vec.x > 0.0 else DIR_LEFT
		else:
			cur_dir = DIR_DOWN if move_vec.y > 0.0 else DIR_UP
	elif prev_dir != DIR_NONE and move_vec.length() >= neutral_threshold:
		cur_dir = prev_dir

	_last_cardinal[seat_index] = cur_dir
	if cur_dir != DIR_NONE and cur_dir != prev_dir:
		return cur_dir
	return DIR_NONE


func set_choice(seat_index: int, value: Variant, allow_rumble: bool = true) -> void:
	_choices[seat_index] = value
	trigger_cue(seat_index, allow_rumble)


func trigger_cue(seat_index: int, allow_rumble: bool = true) -> void:
	_pulse_timers[seat_index] = PULSE_DURATION
	if allow_rumble and rumble_weak > 0.0 and rumble_sec > 0.0:
		InputRouter.rumble(seat_index, rumble_weak, 0.0, rumble_sec)


func has_choice(seat_index: int) -> bool:
	return _choices.has(seat_index)


func get_choice(seat_index: int, default_value: Variant = null) -> Variant:
	if _choices.has(seat_index):
		return _choices[seat_index]
	return default_value


func pulse_ratio(seat_index: int) -> float:
	var t: float = float(_pulse_timers.get(seat_index, 0.0))
	if t <= 0.0 or PULSE_DURATION <= 0.0:
		return 0.0
	return clampf(t / PULSE_DURATION, 0.0, 1.0)


func step(delta: float) -> void:
	if delta <= 0.0:
		return
	for seat_idx in _pulse_timers.keys():
		var t: float = float(_pulse_timers[seat_idx])
		if t > 0.0:
			_pulse_timers[seat_idx] = maxf(0.0, t - delta)
