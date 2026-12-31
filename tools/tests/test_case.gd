extends Node
## What every test here shares: counting checks, simulated pads, and rounds played faster than real time.

const DT: float = 1.0 / 60.0
const PAD_BUTTONS: Array[JoyButton] = [
	JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y,
	JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT,
]
const RULES: Array[String] = ["", "double_speed", "mirrored", "slippery"]
const BOT_LEVELS: Array[String] = ["easy", "normal", "hard"]

var checks: int = 0
var failures: int = 0
var rng := RandomNumberGenerator.new()


## Override this. args are whatever follows the test's name on the command line.
func run(_args: PackedStringArray) -> void:
	pass


func check(passed: bool, what: String) -> bool:
	checks += 1
	if not passed:
		failures += 1
		if failures <= 20:
			print("  FAIL ", what)
	return passed


# --- pads. Seat N uses pad N. These go through Godot's own input events, as a real pad would.

func press(pad: int, button: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = pad
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)


func push_stick(pad: int, to: Vector2) -> void:
	for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var event := InputEventJoypadMotion.new()
		event.device = pad
		event.axis = axis
		event.axis_value = to.x if axis == JOY_AXIS_LEFT_X else to.y
		Input.parse_input_event(event)


func release_pad(pad: int) -> void:
	push_stick(pad, Vector2.ZERO)
	for button in PAD_BUTTONS:
		press(pad, button, false)


## Godot only lists pads that are plugged in, so InputRouter will not sample these by itself.
func sample_pads(pads: Array) -> void:
	Input.flush_buffered_events()
	for pad: int in pads:
		InputRouter._prev_state[pad] = InputRouter._curr_state.get(pad, {})
		InputRouter._curr_state[pad] = InputRouter._sample_device_buttons(pad)


func mash(pads: Array) -> void:
	for pad: int in pads:
		if rng.randf() < 0.05:
			push_stick(pad, Vector2.from_angle(rng.randf() * TAU) * rng.randf())
		for button in PAD_BUTTONS:
			if rng.randf() < 0.12:
				press(pad, button, not Input.is_joy_button_pressed(pad, button))
	sample_pads(pads)


# --- rounds

## Sets up a round with one seat per entry of are_bots. Nothing ticks until you call _physics_process on it.
## points fills in when the round finishes.
func open_round(meta: MinigameMeta, are_bots: Array, round_seed: int, points: Dictionary, rule: String = "", bot_level: String = "normal") -> MinigameBase:
	InputRouter.set_physics_process(false)
	InputRouter.clear_all_assignments()
	InputRouter._curr_state.clear()
	InputRouter._prev_state.clear()
	var game: MinigameBase = (load(meta.scene_path) as PackedScene).instantiate()
	add_child(game)
	game.set_physics_process(false)
	var seats: Array[Dictionary] = []
	for i in are_bots.size():
		seats.append({"seat_index": i, "character_id": Palette.get_all_characters()[i].id, "is_bot": are_bots[i]})
		if not are_bots[i]:
			release_pad(i)
			InputRouter.assign_device_to_seat(i, i)
	Input.flush_buffered_events()
	game.round_finished.connect(func(result: RoundResult) -> void: points.merge(result.match_points))
	game.bot_level = bot_level
	game.house_rule = HouseRules.for_round(rule, meta)
	game.setup_round(meta, seats, round_seed)
	return game


func ticks_in(meta: MinigameMeta) -> int:
	return int((meta.duration_sec + 15) / DT)


func seat_list(points: Dictionary) -> Array:
	var seats := points.keys()
	seats.sort()
	return seats


# --- real screens

func open_main() -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await wait_frames(5)
	return main


## SceneRouter ignores a second screen change within 400 ms, and these tests run faster than that.
func wait_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
		SceneRouter._busy_until_ms = 0


func go_to(screen: String) -> void:
	SceneRouter._busy_until_ms = 0
	SceneRouter.go_to(screen)
	await wait_frames(30)


func current_screen() -> String:
	return SceneRouter._current_screen_key


func click_button(label: String) -> bool:
	for button: Button in find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.disabled and label in button.text:
			button.pressed.emit()
			return true
	return false
