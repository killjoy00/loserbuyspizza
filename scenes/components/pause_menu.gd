class_name PauseMenu
extends CanvasLayer
## Freezes the round or the standings until someone resumes or quits.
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

	var btn_resume := _add_button(box, "RESUME", close)
	_add_button(box, "QUIT TO TITLE", _quit_to_title)

	# Stamp in, then hand over control
	panel.scale = Vector2(1.18, 1.18)
	await get_tree().process_frame
	panel.pivot_offset = panel.size * 0.5
	var tween := create_tween()
	tween.tween_property(panel, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(btn_resume.grab_focus)


func close() -> void:
	InputRouter.ignore_held_buttons() # the press that resumed must not also act in the round
	get_tree().paused = false
	queue_free()


func _input(event: InputEvent) -> void:
	if not _may_control(event):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or _is_start_press(event):
		get_viewport().set_input_as_handled()
		close()


func _may_control(event: InputEvent) -> bool:
	if event is InputEventMouse or (event is InputEventKey and event.keycode == KEY_ESCAPE):
		return true # always a way out if the owner has walked off
	var owner_gone: bool = _owner_seat != KEYBOARD and not InputRouter.is_seat_connected(_owner_seat)
	if event is InputEventKey:
		return _owner_seat == KEYBOARD or owner_gone or InputRouter.get_device_for_seat(_owner_seat) < 0
	var seat: int = InputRouter.get_seat_for_device(event.device)
	return seat != -1 and (seat == _owner_seat or owner_gone)


func _is_start_press(event: InputEvent) -> bool:
	return event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START


func _quit_to_title() -> void:
	close()
	SceneRouter.go_to("title", "peel")


func _add_button(box: VBoxContainer, text: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	Palette.style_button(btn, 48, false)
	btn.pressed.connect(action)
	box.add_child(btn)
	return btn
