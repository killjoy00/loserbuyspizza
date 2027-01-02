class_name PauseMenu
extends CanvasLayer
## Freezes the round or the standings until someone resumes, leaves or quits.
## Only the player who paused can use it, so a rival mashing A cannot unpause by accident.

const KEYBOARD: int = -1

var _owner_seat: int = KEYBOARD
var _game: MinigameMeta # its controls are repeated here; null between rounds


## Opens over `screen` when a joined pad presses START or a keyboard presses Escape.
static func open_for(event: InputEvent, screen: Node, game: MinigameMeta = null) -> PauseMenu:
	if not event.is_pressed() or event.is_echo() or SceneRouter.is_busy(): # never freeze a transition
		return null
	var seat: int = KEYBOARD
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START:
		seat = InputRouter.get_seat_for_device(event.device)
		if seat == -1:
			return null
	elif not (event is InputEventKey and event.keycode == KEY_ESCAPE):
		return null
	var menu := PauseMenu.new(seat, game)
	screen.add_child(menu)
	return menu


func _init(owner_seat: int = KEYBOARD, game: MinigameMeta = null) -> void:
	_owner_seat = owner_seat
	_game = game
	layer = 20 # above the HUD (10), below the paper grain (40)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	get_tree().paused = true

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Palette.make_flat_box(Palette.NAVY, Palette.PAPER, 6, 6, 56, 36))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	panel.add_child(box)

	var heading := Label.new()
	heading.text = "PAUSED" if _owner_seat == KEYBOARD else "P%d PAUSED" % (_owner_seat + 1)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Palette.style_label(heading, 96, Palette.PAPER)
	box.add_child(heading)
	if _game:
		box.add_child(HowToPlay.new(_game))
		if not SessionManager.current_rule.is_empty():
			box.add_child(HouseRules.make_tag(SessionManager.current_rule))

	var btn_resume := _add_button(box, "RESUME", close)
	if SessionManager.is_practice:
		_add_button(box, "START OVER", _close_and_go.bind("gameplay"))
		_add_button(box, "BACK TO MINIGAMES", _close_and_go.bind("minigame_picker"))
	else:
		var leavers := _seats_that_may_leave()
		var grid := GridContainer.new()
		grid.columns = 1 if leavers.size() < 2 else 2
		for spacing: String in ["h_separation", "v_separation"]:
			grid.add_theme_constant_override(spacing, 22)
		box.add_child(grid)
		grid.visible = not leavers.is_empty()
		for seat_index: int in leavers:
			_add_leave_button(grid, seat_index)
		# Say who is beside whom, or Godot 4.8 goes from one of these to RESUME or QUIT.
		for i in grid.get_child_count():
			var cell: Control = grid.get_child(i)
			var beside: Node = grid.get_child(i ^ 1) if i ^ 1 < grid.get_child_count() else cell
			if grid.columns == 2:
				cell.focus_neighbor_left = cell.get_path_to(beside if i % 2 == 1 else cell)
				cell.focus_neighbor_right = cell.get_path_to(beside if i % 2 == 0 else cell)
			else:
				cell.focus_neighbor_left = cell.get_path_to(cell)
				cell.focus_neighbor_right = cell.get_path_to(cell)
	_add_button(box, "QUIT TO TITLE", _close_and_go.bind("title"))

	# Stamp in, then hand over control
	panel.scale = Vector2(1.18, 1.18)
	await get_tree().process_frame
	panel.pivot_offset = panel.size * 0.5
	var fit: float = minf(1.0, 1040.0 / panel.size.y) # several missing pads make a long menu
	var tween := create_tween()
	tween.tween_property(panel, "scale", Vector2.ONE * fit, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(btn_resume.grab_focus)


func close() -> void:
	InputRouter.ignore_held_buttons() # the press that resumed must not also act in the round
	get_tree().paused = false
	queue_free()


func _input(event: InputEvent) -> void:
	if not InputRouter.may_control(event, _owner_seat) and not (event is InputEventKey and event.keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or _is_start_press(event):
		get_viewport().set_input_as_handled()
		close()


func _is_start_press(event: InputEvent) -> bool:
	return event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START


func _close_and_go(screen_key: String) -> void:
	var host := get_parent()
	if host and host.has_method("cancel_for_menu"):
		host.call("cancel_for_menu")
	close()
	SceneRouter.go_to(screen_key, "peel")


## Whoever paused, plus anyone whose pad is gone. Escape could be either keyboard player.
func _seats_that_may_leave() -> Array:
	return SessionManager.get_claimed_seats().map(func(s: Dictionary) -> int: return int(s["seat_index"])).filter(func(seat: int) -> bool:
		var by_keyboard: bool = _owner_seat == KEYBOARD and InputRouter.is_seat_connected(seat) and InputRouter.get_device_for_seat(seat) < 0
		return seat == _owner_seat or by_keyboard or InputRouter.get_waiting_seats().has(seat)
	)


## Takes two presses, because there is no way back into a match.
func _add_leave_button(box: Container, seat_index: int) -> void:
	var btn := _add_button(box, "P%d LEAVES" % (seat_index + 1), Callable())
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(func() -> void:
		if btn.get_meta(&"armed", false):
			close()
			SessionManager.leave_match(seat_index)
		else:
			btn.set_meta(&"armed", true)
			btn.text = "P%d OUT? PRESS AGAIN" % (seat_index + 1)
	)
	btn.focus_exited.connect(func() -> void:
		btn.set_meta(&"armed", false)
		btn.text = "P%d LEAVES" % (seat_index + 1)
	)


func _add_button(box: Container, text: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	Palette.style_button(btn, 48, false)
	btn.mouse_entered.connect(btn.grab_focus)
	if action.is_valid():
		btn.pressed.connect(action)
	box.add_child(btn)
	return btn
