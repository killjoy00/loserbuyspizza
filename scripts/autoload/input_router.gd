extends Node
## Local 8-seat controller & keyboard router.
## Designed for docked Steam Deck + up to 8 physical pads (via SDL2 / Steam Input),
## preserving seat indices across controller disconnects and reconnects.

signal device_join_requested(device_id: int)
signal seat_connection_changed(seat_index: int, connected: bool)

const MAX_SEATS: int = 8
const DEVICE_KB_1: int = -101 # WASD + Space / E / Q
const DEVICE_KB_2: int = -102 # Arrows + Enter / Shift / Backspace
const DEADZONE: float = 0.28
const KEYS: Dictionary = { # whose half of a shared keyboard a key is on
	DEVICE_KB_1: [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE, KEY_E, KEY_Q],
	DEVICE_KB_2: [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT, KEY_ENTER, KEY_KP_ENTER, KEY_BACKSPACE],
}

# seat_index (0..7) -> device_id (joypad id >= 0, or DEVICE_KB_1 / DEVICE_KB_2)
var _seat_to_device: Dictionary = {}
var _device_to_seat: Dictionary = {}
var _identity_by_seat: Dictionary = {} # seat -> id captured while the pad is still connected
var last_confirm_device: int = DEVICE_KB_1 # whoever launches from the picker becomes P1
var _waiting_seats: Dictionary = {} # seat -> identity it is waiting for

# Edge-triggered button states per device_id
var _prev_state: Dictionary = {}
var _curr_state: Dictionary = {}

var rumble_enabled: bool = true # Settings


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # pads can still reconnect while the round is paused
	# Godot's built-in menu directions do not know WASD.
	var wasd: Dictionary = {&"ui_up": KEY_W, &"ui_left": KEY_A, &"ui_down": KEY_S, &"ui_right": KEY_D}
	for action: StringName in wasd:
		var key := InputEventKey.new()
		key.keycode = wasd[action]
		InputMap.action_add_event(action, key)
	# And ui_accept / ui_cancel have no joypad button.
	_add_pad_button(&"ui_accept", JOY_BUTTON_A)
	_add_pad_button(&"ui_cancel", JOY_BUTTON_B)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _add_pad_button(action: StringName, button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = -1 # any pad
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _physics_process(_delta: float) -> void:
	for dev_id in get_all_active_device_ids():
		var prev: Dictionary = _curr_state.get(dev_id, {})
		var curr: Dictionary = _sample_device_buttons(dev_id)
		_prev_state[dev_id] = prev
		_curr_state[dev_id] = curr
		if not curr["confirm"] or prev.get("confirm", false):
			continue
		last_confirm_device = dev_id
		if _device_to_seat.has(dev_id):
			continue
		if _waiting_seats.is_empty() or dev_id < 0:
			device_join_requested.emit(dev_id)
		else:
			_bind(_waiting_seats.keys().min(), dev_id) # banner asks this seat to press A
		_prev_state[dev_id] = curr # the press that took a seat must not also act for it


func get_all_active_device_ids() -> Array[int]:
	var ids: Array[int] = [DEVICE_KB_1, DEVICE_KB_2]
	for joy_id in Input.get_connected_joypads():
		ids.append(int(joy_id))
	return ids


func assign_device_to_seat(device_id: int, seat_index: int) -> bool:
	if seat_index < 0 or seat_index >= MAX_SEATS:
		return false
	if _device_to_seat.has(device_id):
		return false
	if _seat_to_device.has(seat_index):
		return false
	_bind(seat_index, device_id)
	return true


func _bind(seat_index: int, device_id: int) -> void:
	_seat_to_device[seat_index] = device_id
	_device_to_seat[device_id] = seat_index
	_identity_by_seat[seat_index] = _device_identity(device_id)
	_waiting_seats.erase(seat_index)
	seat_connection_changed.emit(seat_index, true)


## Every Steam virtual pad shares one GUID, so prefer Steam's own slot index.
func _device_identity(device_id: int) -> String:
	if device_id < 0:
		return "kb%d" % device_id
	var slot: int = int(Input.get_joy_info(device_id).get("steam_input_index", -1))
	return "steam%d" % slot if slot >= 0 else Input.get_joy_guid(device_id)


func is_seat_connected(seat_index: int) -> bool:
	return _seat_to_device.has(seat_index)


func get_waiting_seats() -> Array:
	return _waiting_seats.keys()


func unassign_seat(seat_index: int) -> void:
	if _seat_to_device.has(seat_index):
		var dev_id: int = int(_seat_to_device[seat_index])
		_device_to_seat.erase(dev_id)
		_seat_to_device.erase(seat_index)
	_waiting_seats.erase(seat_index)


func clear_all_assignments() -> void:
	_seat_to_device.clear()
	_device_to_seat.clear()
	_identity_by_seat.clear()
	_waiting_seats.clear()


func get_seat_for_device(device_id: int) -> int:
	return int(_device_to_seat.get(device_id, -1))


func get_device_for_seat(seat_index: int) -> int:
	return int(_seat_to_device.get(seat_index, -999))


func get_move_vector(seat_index: int) -> Vector2:
	if not _seat_to_device.has(seat_index):
		return Vector2.ZERO
	var dev_id: int = int(_seat_to_device[seat_index])
	if dev_id == DEVICE_KB_1:
		var x := float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
		var y := float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
		return Vector2(x, y).limit_length(1.0)
	if dev_id == DEVICE_KB_2:
		var x := float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))
		var y := float(Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_UP))
		return Vector2(x, y).limit_length(1.0)

	var sx := Input.get_joy_axis(dev_id, JOY_AXIS_LEFT_X)
	var sy := Input.get_joy_axis(dev_id, JOY_AXIS_LEFT_Y)
	var vec := Vector2(sx, sy)
	if vec.length() < DEADZONE:
		vec = Vector2.ZERO
	# D-pad fallback
	if vec == Vector2.ZERO:
		var dx := float(Input.is_joy_button_pressed(dev_id, JOY_BUTTON_DPAD_RIGHT)) - float(Input.is_joy_button_pressed(dev_id, JOY_BUTTON_DPAD_LEFT))
		var dy := float(Input.is_joy_button_pressed(dev_id, JOY_BUTTON_DPAD_DOWN)) - float(Input.is_joy_button_pressed(dev_id, JOY_BUTTON_DPAD_UP))
		vec = Vector2(dx, dy)
	return vec.limit_length(1.0)


func is_action_just_pressed(seat_index: int) -> bool:
	return _was_just_pressed(seat_index, "confirm")


func is_secondary_just_pressed(seat_index: int) -> bool:
	return _was_just_pressed(seat_index, "cancel")


func is_dir_just_pressed(seat_index: int, dir_name: String) -> bool:
	return _was_just_pressed(seat_index, dir_name)


## button: confirm, cancel, x, y, lb, rb, lt, rt, start, left, right, up, down
func is_just_pressed(seat_index: int, button: String) -> bool:
	return _was_just_pressed(seat_index, button)


func is_held(seat_index: int, button: String) -> bool:
	return bool(_curr_state.get(get_device_for_seat(seat_index), {}).get(button, false))


## Buttons held right now will not count as "just pressed" on the next tick.
func ignore_held_buttons() -> void:
	for dev_id in get_all_active_device_ids():
		var sampled: Dictionary = _sample_device_buttons(dev_id)
		_prev_state[dev_id] = sampled
		_curr_state[dev_id] = sampled


## True if this event may drive a menu belonging to one seat (-1: whoever is on the keyboard).
## The mouse always may, and anyone may once that player's pad is gone.
## Two players sharing the keyboard each have only their own half.
func may_control(event: InputEvent, owner_seat: int) -> bool:
	if event is InputEventMouse:
		return true
	var owner_gone: bool = owner_seat != -1 and not is_seat_connected(owner_seat)
	if event is InputEventKey:
		var device: int = get_device_for_seat(owner_seat)
		var other_half: int = DEVICE_KB_2 if device == DEVICE_KB_1 else DEVICE_KB_1
		var is_rivals_key: bool = _device_to_seat.has(other_half) and KEYS[other_half].has(event.keycode)
		return owner_seat == -1 or owner_gone or (device < 0 and not is_rivals_key)
	var seat: int = get_seat_for_device(event.device)
	return seat != -1 and (seat == owner_seat or owner_gone)


## Any button or direction down right now, seated or not.
func is_device_active(device_id: int) -> bool:
	return _sample_device_buttons(device_id).values().has(true)


func rumble(seat_index: int, weak: float, strong: float, sec: float) -> void:
	var dev_id: int = get_device_for_seat(seat_index)
	if rumble_enabled and dev_id >= 0:
		Input.start_joy_vibration(dev_id, weak, strong, sec)


func _was_just_pressed(seat_index: int, key: String) -> bool:
	if not _seat_to_device.has(seat_index):
		return false
	var dev_id: int = int(_seat_to_device[seat_index])
	var curr: Dictionary = _curr_state.get(dev_id, {})
	var prev: Dictionary = _prev_state.get(dev_id, {})
	return bool(curr.get(key, false)) and not bool(prev.get(key, false))


func _sample_device_buttons(dev_id: int) -> Dictionary:
	if dev_id == DEVICE_KB_1:
		return {
			"confirm": Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_E),
			"cancel": Input.is_key_pressed(KEY_Q),
			"left": Input.is_key_pressed(KEY_A),
			"right": Input.is_key_pressed(KEY_D),
			"up": Input.is_key_pressed(KEY_W),
			"down": Input.is_key_pressed(KEY_S),
		}
	if dev_id == DEVICE_KB_2:
		return {
			"confirm": Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_KP_ENTER),
			"cancel": Input.is_key_pressed(KEY_BACKSPACE),
			"left": Input.is_key_pressed(KEY_LEFT),
			"right": Input.is_key_pressed(KEY_RIGHT),
			"up": Input.is_key_pressed(KEY_UP),
			"down": Input.is_key_pressed(KEY_DOWN),
		}
	var sx := Input.get_joy_axis(dev_id, JOY_AXIS_LEFT_X)
	var sy := Input.get_joy_axis(dev_id, JOY_AXIS_LEFT_Y)
	return {
		"confirm": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_A),
		"cancel": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_B),
		"x": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_X),
		"y": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_Y),
		"lb": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_LEFT_SHOULDER),
		"rb": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_RIGHT_SHOULDER),
		"lt": Input.get_joy_axis(dev_id, JOY_AXIS_TRIGGER_LEFT) > 0.5,
		"rt": Input.get_joy_axis(dev_id, JOY_AXIS_TRIGGER_RIGHT) > 0.5,
		"start": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_START),
		"left": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_DPAD_LEFT) or sx < -0.55,
		"right": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_DPAD_RIGHT) or sx > 0.55,
		"up": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_DPAD_UP) or sy < -0.55,
		"down": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_DPAD_DOWN) or sy > 0.55,
	}


func _on_joy_connection_changed(device_id: int, connected: bool) -> void:
	if connected:
		if _device_to_seat.has(device_id):
			return
		var identity := _device_identity(device_id)
		var matches: Array = _waiting_seats.keys().filter(func(s) -> bool: return _waiting_seats[s] == identity)
		if matches.size() == 1: # 2+ identical pads out: wait for an A press instead of guessing
			var sampled: Dictionary = _sample_device_buttons(device_id)
			_prev_state[device_id] = sampled
			_curr_state[device_id] = sampled
			_bind(matches[0], device_id)
		return
	_prev_state.erase(device_id) # a stale edge would read as "just pressed" forever
	_curr_state.erase(device_id)
	if last_confirm_device == device_id:
		last_confirm_device = DEVICE_KB_1
	if _device_to_seat.has(device_id):
		var seat_idx: int = int(_device_to_seat[device_id])
		_device_to_seat.erase(device_id)
		_seat_to_device.erase(seat_idx)
		# Godot blanks the GUID before this signal fires, so use the one saved in _bind().
		_waiting_seats[seat_idx] = _identity_by_seat.get(seat_idx, "")
		seat_connection_changed.emit(seat_idx, false)
