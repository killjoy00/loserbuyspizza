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

# seat_index (0..7) -> device_id (joypad id >= 0, or DEVICE_KB_1 / DEVICE_KB_2)
var _seat_to_device: Dictionary = {}
var _device_to_seat: Dictionary = {}
# Remember disconnected joypad GUID/name per seat to keep seat continuity on reconnect.
var _disconnected_seat_guid: Dictionary = {}

# Edge-triggered button states per device_id
var _prev_state: Dictionary = {}
var _curr_state: Dictionary = {}


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _process(_delta: float) -> void:
	var devices := get_all_active_device_ids()
	for dev_id in devices:
		var prev: Dictionary = _curr_state.get(dev_id, {})
		_prev_state[dev_id] = prev
		var curr: Dictionary = _sample_device_buttons(dev_id)
		_curr_state[dev_id] = curr

		# Emit join request when an unassigned device presses A / confirm
		if not _device_to_seat.has(dev_id) and bool(curr.get("confirm", false)) and not bool(prev.get("confirm", false)):
			device_join_requested.emit(dev_id)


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
	_seat_to_device[seat_index] = device_id
	_device_to_seat[device_id] = seat_index
	_disconnected_seat_guid.erase(seat_index)
	seat_connection_changed.emit(seat_index, true)
	return true


func unassign_seat(seat_index: int) -> void:
	if _seat_to_device.has(seat_index):
		var dev_id: int = int(_seat_to_device[seat_index])
		_device_to_seat.erase(dev_id)
		_seat_to_device.erase(seat_index)
	_disconnected_seat_guid.erase(seat_index)


func clear_all_assignments() -> void:
	_seat_to_device.clear()
	_device_to_seat.clear()
	_disconnected_seat_guid.clear()


func get_seat_for_device(device_id: int) -> int:
	return int(_device_to_seat.get(device_id, -1))


func get_device_for_seat(seat_index: int) -> int:
	return int(_seat_to_device.get(seat_index, -999))


func get_device_label(device_id: int) -> String:
	if device_id == DEVICE_KB_1:
		return "KB1 (WASD)"
	if device_id == DEVICE_KB_2:
		return "KB2 (ARROWS)"
	if device_id >= 0:
		var joy_name := Input.get_joy_name(device_id)
		return "PAD %d (%s)" % [device_id + 1, joy_name.left(14)]
	return "UNASSIGNED"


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
		"left": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_DPAD_LEFT) or sx < -0.55,
		"right": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_DPAD_RIGHT) or sx > 0.55,
		"up": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_DPAD_UP) or sy < -0.55,
		"down": Input.is_joy_button_pressed(dev_id, JOY_BUTTON_DPAD_DOWN) or sy > 0.55,
	}


func _on_joy_connection_changed(device_id: int, connected: bool) -> void:
	if not connected:
		if _device_to_seat.has(device_id):
			var seat_idx: int = int(_device_to_seat[device_id])
			_disconnected_seat_guid[seat_idx] = Input.get_joy_guid(device_id)
			seat_connection_changed.emit(seat_idx, false)
	else:
		var guid := Input.get_joy_guid(device_id)
		# Re-bind reconnecting controller to its original seat without moving its bottom plate.
		for seat_idx in _disconnected_seat_guid.keys():
			if str(_disconnected_seat_guid[seat_idx]) == guid or int(_seat_to_device.get(seat_idx, -1)) == device_id:
				var old_dev: int = int(_seat_to_device.get(seat_idx, -999))
				_device_to_seat.erase(old_dev)
				_seat_to_device[seat_idx] = device_id
				_device_to_seat[device_id] = seat_idx
				_disconnected_seat_guid.erase(seat_idx)
				seat_connection_changed.emit(seat_idx, true)
				return
