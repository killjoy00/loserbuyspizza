extends "res://tools/tests/test_case.gd"
## Menu input through the real screens: one stick push is one step, WASD works beside the arrows, typing still types,
## and two people sharing a keyboard cannot touch each other's pick.


func run(_args: PackedStringArray) -> void:
	await open_main()
	await _check_settings()
	await _check_search_box()
	await _check_pause_menu()
	for holder: int in [InputRouter.DEVICE_KB_1, InputRouter.DEVICE_KB_2]:
		for is_shared: bool in [true, false]:
			await _check_loser_pick(holder, is_shared)


func _check_settings() -> void:
	SessionManager.rounds_per_match = 3
	await go_to("settings")
	var push: Array = [0.1, 0.3, 0.52, 0.7, 0.85, 1.0, 0.98, 1.0, 0.7, 0.45, 0.52, 0.8, 0.45, 0.2, 0.0]
	await _move_stick(1, push, 1)
	check(SessionManager.rounds_per_match == 5, "P2 pushed right once: rounds went from 3 to %d" % SessionManager.rounds_per_match)
	await _move_stick(1, push, 4)
	check(SessionManager.rounds_per_match == 7, "four stick events a frame: rounds went from 5 to %d" % SessionManager.rounds_per_match)
	await _move_stick(1, [-0.3, -0.8, -1.0, -0.9, 0.0], 1)
	check(SessionManager.rounds_per_match == 5, "one push left: rounds went from 7 to %d" % SessionManager.rounds_per_match)
	await _type(KEY_D)
	check(SessionManager.rounds_per_match == 7, "D should step right")
	await _type(KEY_LEFT)
	check(SessionManager.rounds_per_match == 5, "the left arrow should step left")
	var first_row := _focused()
	await _type(KEY_S)
	check(_focused() != first_row, "S should move down a row")
	await _type(KEY_W)
	check(_focused() == first_row, "W should move back up")
	await _tap_pad(3, JOY_BUTTON_DPAD_DOWN)
	check(_focused() != first_row, "P4's d-pad should move down a row")
	await _tap_pad(3, JOY_BUTTON_B)
	check(current_screen() == "title", "P4's B should go back")


func _check_search_box() -> void:
	await go_to("minigame_picker")
	var search: LineEdit = _screen_with("_search_input")._search_input
	await _type(KEY_UP)
	for i in 4:
		await _type(KEY_RIGHT)
	check(_focused() == search, "the arrow keys should reach the search box")
	for key: Key in [KEY_W, KEY_A, KEY_S, KEY_D]:
		await _type(key)
	check(search.text == "wasd" and _focused() == search, "typed wasd in the search box, got '%s'" % search.text)
	await _tap_pad(0, JOY_BUTTON_DPAD_LEFT)
	check(_focused() != search, "a pad should be able to leave the search box")


## Up to eight people can be on the list to leave, two to a row.
func _check_pause_menu() -> void:
	SessionManager.reset_seats()
	for seat in 3:
		SessionManager.add_bot_seat()
		SessionManager.seats[seat].is_bot = false
		InputRouter.assign_device_to_seat(seat, seat)
		if seat > 0:
			InputRouter._on_joy_connection_changed(seat, false)
	var menu := PauseMenu.new(0)
	add_child(menu)
	await wait_frames(30)
	check(_focused().text == "RESUME", "the pause menu should open on RESUME, not %s" % _focused().text)
	for step: Array in [[JOY_BUTTON_DPAD_DOWN, "P1 LEAVES"], [JOY_BUTTON_DPAD_RIGHT, "P2 LEAVES"], [JOY_BUTTON_DPAD_DOWN, "P3 LEAVES"], [JOY_BUTTON_DPAD_RIGHT, "P3 LEAVES"],
			[JOY_BUTTON_DPAD_UP, "P1 LEAVES"], [JOY_BUTTON_DPAD_RIGHT, "P2 LEAVES"], [JOY_BUTTON_DPAD_LEFT, "P1 LEAVES"], [JOY_BUTTON_DPAD_UP, "RESUME"]]:
		await _tap_pad(0, step[0])
		check(_focused().text == step[1], "pause menu: expected %s, got %s" % [step[1], _focused().text])
	menu.close()
	await wait_frames(2)


func _check_loser_pick(holder: int, is_shared: bool) -> void:
	var other: int = InputRouter.DEVICE_KB_2 if holder == InputRouter.DEVICE_KB_1 else InputRouter.DEVICE_KB_1
	SessionManager.reset_seats()
	for device: int in ([holder, other] if is_shared else [holder]):
		SessionManager.set_seat_ready(SessionManager.claim_seat_for_device(device), true)
	SessionManager.add_bot_seat()
	SessionManager.start_new_match()
	SessionManager.prepare_next_match_round()
	SessionManager.current_last_place_seat = 0
	await go_to("round_pick")
	await get_tree().create_timer(1.0).timeout # the cards ignore input while they are dealt
	var screen := _screen_with("_cards")
	var move: Dictionary = {InputRouter.DEVICE_KB_1: KEY_D, InputRouter.DEVICE_KB_2: KEY_RIGHT}
	var confirm: Dictionary = {InputRouter.DEVICE_KB_1: KEY_SPACE, InputRouter.DEVICE_KB_2: KEY_ENTER}
	var who: String = "%s has the bill, the other half is %s" % ["WASD" if holder == InputRouter.DEVICE_KB_1 else "arrows", "taken" if is_shared else "free"]
	await _type(move[other])
	check(screen._cards.find(_focused()) == (0 if is_shared else 1), "%s: the other half's move key" % who)
	if is_shared:
		await _type(confirm[other])
		check(not screen._picked, "%s: a rival picked for them" % who)
	var card: int = screen._cards.find(_focused())
	await _type(move[holder])
	check(screen._cards.find(_focused()) == card + 1, "%s: their own move key" % who)
	await _type(confirm[holder])
	check(screen._picked, "%s: their own confirm key" % who)
	await get_tree().create_timer(1.0).timeout


func _screen_with(property: String) -> Node:
	return find_children("*", "", true, false).filter(func(n: Node) -> bool: return property in n)[0]


func _focused() -> Control:
	return get_viewport().gui_get_focus_owner()


func _type(key: Key) -> void:
	for is_down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = is_down
		if is_down and key >= KEY_A and key <= KEY_Z:
			event.unicode = key + 32
		await _send(event)


func _tap_pad(pad: int, button: JoyButton) -> void:
	for is_down: bool in [true, false]:
		press(pad, button, is_down)
		await _settle()


func _move_stick(pad: int, values: Array, events_per_frame: int) -> void:
	for i in values.size():
		push_stick(pad, Vector2(values[i], 0.0))
		if (i + 1) % events_per_frame == 0:
			await get_tree().process_frame
	await _settle()


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	await _settle()


func _settle() -> void:
	for i in 2:
		await get_tree().physics_frame
	await wait_frames(1)
