class_name ScreenTransition
extends Control
## Fast stamp/slide/peel transition overlay (never fade, per visual design guide).

var _sheet: ColorRect
var _stripe: ColorRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

	_sheet = ColorRect.new()
	_sheet.color = Palette.NAVY
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_sheet)

	_stripe = ColorRect.new()
	_stripe.color = Palette.RED
	_stripe.custom_minimum_size = Vector2(28, 0)
	_stripe.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_sheet.add_child(_stripe)


func play_transition(mid_callback: Callable, style: String = "peel") -> void:
	visible = true
	var w: float = get_viewport_rect().size.x
	var h: float = get_viewport_rect().size.y

	var tween := create_tween()
	if style == "stamp":
		_sheet.position = Vector2(0.0, -h)
		tween.tween_property(_sheet, "position:y", 0.0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_callback(mid_callback)
		tween.tween_property(_sheet, "position:y", h, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	else:
		_sheet.position = Vector2(w, 0.0)
		tween.tween_property(_sheet, "position:x", 0.0, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_callback(mid_callback)
		tween.tween_property(_sheet, "position:x", -w, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	tween.tween_callback(func() -> void:
		visible = false
		_sheet.position = Vector2.ZERO
	)
