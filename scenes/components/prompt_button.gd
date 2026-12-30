class_name PromptButton
extends Button
## A pad button and what it does, e.g. (A) REMATCH. Also clickable with a mouse.

var _glyph: String
var _glyph_size: Vector2


func _init(glyph: String, label: String, action: Callable, font_size: int = 40, ink: Color = Palette.NAVY) -> void:
	_glyph = glyph
	text = label
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	focus_mode = Control.FOCUS_NONE
	pressed.connect(action)
	add_theme_font_override("font", Palette.get_display_font())
	add_theme_font_size_override("font_size", font_size)
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		add_theme_color_override(state, ink)

	var h: float = font_size * 1.25
	var text_w: float = Palette.get_display_font().get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * 0.62)).x
	_glyph_size = Vector2(maxf(h, text_w + h * 0.6), h)
	for state: String in ["normal", "hover", "focus", "pressed"]:
		var box := StyleBoxFlat.new()
		box.draw_center = false
		box.content_margin_left = _glyph_size.x + font_size * 0.35
		box.content_margin_right = 6.0
		box.content_margin_top = 4.0
		box.content_margin_bottom = 4.0
		if state != "normal":
			box.border_width_bottom = 5
			box.border_color = Palette.MUSTARD
		add_theme_stylebox_override(state, box)


func _draw() -> void:
	var rect := Rect2(Vector2(0.0, (size.y - _glyph_size.y) * 0.5), _glyph_size)
	draw_style_box(Palette.make_flat_box(Palette.RED, Palette.RED, 0, int(_glyph_size.y * 0.5)), rect)
	var font := Palette.get_display_font()
	var fs: int = int(_glyph_size.y * 0.62)
	var baseline: float = rect.get_center().y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	draw_string(font, Vector2(0.0, baseline), _glyph, HORIZONTAL_ALIGNMENT_CENTER, _glyph_size.x, fs, Palette.PAPER)
