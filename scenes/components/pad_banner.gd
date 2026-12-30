class_name PadBanner
extends Label
## Red notice while a joined player's pad is missing. Their seat waits; lobby screens can also free it.

var _in_lobby: bool


func _init(at: Vector2, in_lobby: bool = false) -> void:
	position = at
	_in_lobby = in_lobby
	Palette.style_label(self, 34, Palette.PAPER)
	add_theme_stylebox_override("normal", Palette.make_flat_box(Palette.RED, Palette.NAVY, 5, 4, 24, 8))


func _ready() -> void:
	SessionManager.seats_changed.connect(_refresh)
	_refresh() # a pad may already be out when the screen loads


func _refresh() -> void:
	var waiting: Array = InputRouter.get_waiting_seats()
	visible = not waiting.is_empty()
	if visible:
		text = "P%d LOST A PAD: %s" % [int(waiting.min()) + 1, "A REJOINS, Y REMOVES" if _in_lobby else "PRESS A TO REJOIN"]
