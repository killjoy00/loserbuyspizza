extends Node
## Production ink tokens, typography helpers, and cast loader.
## Values match docs/design/Loser-Buys-Pizza-Design.md verbatim.

const PAPER: Color = Color("#FBF4E1")
const NAVY: Color = Color("#212F3C")
const RED: Color = Color("#D85036")
const MUSTARD: Color = Color("#E3A73D")
const DARK_TEAL: Color = Color("#3D7674")
const LIGHT_TEAL: Color = Color("#549798")
const WATER: Color = Color("#5A9EB1")

const DISPLAY_FONT_PATH: String = "res://assets/fonts/BarlowCondensed_700Bold.ttf"
const CHARACTERS_DATA_PATH: String = "res://data/characters.json"

var _display_font: Font
var _characters: Array[CharacterData] = []
var _characters_by_id: Dictionary = {}


func _ready() -> void:
	_load_font()
	_load_characters()


func _load_font() -> void:
	if ResourceLoader.exists(DISPLAY_FONT_PATH):
		_display_font = load(DISPLAY_FONT_PATH) as Font
	if _display_font == null:
		_display_font = ThemeDB.fallback_font


func _load_characters() -> void:
	_characters.clear()
	_characters_by_id.clear()
	if not FileAccess.file_exists(CHARACTERS_DATA_PATH):
		push_error("Missing characters data at %s" % CHARACTERS_DATA_PATH)
		return
	var text: String = FileAccess.get_file_as_string(CHARACTERS_DATA_PATH)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid JSON in %s" % CHARACTERS_DATA_PATH)
		return
	for entry in parsed.get("characters", []):
		if typeof(entry) == TYPE_DICTIONARY:
			var c := CharacterData.from_dict(entry)
			_characters.append(c)
			_characters_by_id[c.id] = c


func get_display_font() -> Font:
	if _display_font == null:
		_load_font()
	return _display_font


func get_all_characters() -> Array[CharacterData]:
	return _characters


func get_character(character_id: String) -> CharacterData:
	if _characters_by_id.has(character_id):
		return _characters_by_id[character_id]
	return _characters[0] if not _characters.is_empty() else CharacterData.new()


func make_flat_box(bg: Color, border: Color = NAVY, border_width: int = 3, radius: int = 4, pad_h: int = 16, pad_v: int = 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.border_width_left = border_width
	box.border_width_top = border_width
	box.border_width_right = border_width
	box.border_width_bottom = border_width
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_right = radius
	box.corner_radius_bottom_left = radius
	box.content_margin_left = pad_h
	box.content_margin_right = pad_h
	box.content_margin_top = pad_v
	box.content_margin_bottom = pad_v
	return box


func style_button(btn: Button, font_size: int = 34, primary: bool = false) -> void:
	btn.add_theme_font_override("font", get_display_font())
	btn.add_theme_font_size_override("font_size", font_size)
	var normal_bg := RED if primary else PAPER
	var normal_fg := PAPER if primary else NAVY
	btn.add_theme_color_override("font_color", normal_fg)
	btn.add_theme_color_override("font_hover_color", PAPER)
	btn.add_theme_color_override("font_focus_color", PAPER)
	btn.add_theme_color_override("font_pressed_color", PAPER)
	btn.add_theme_stylebox_override("normal", make_flat_box(normal_bg, NAVY, 3, 2, 22, 10))
	btn.add_theme_stylebox_override("hover", make_flat_box(RED, NAVY, 4, 2, 22, 10))
	btn.add_theme_stylebox_override("focus", make_flat_box(RED, MUSTARD, 4, 2, 22, 10))
	btn.add_theme_stylebox_override("pressed", make_flat_box(NAVY, MUSTARD, 4, 2, 22, 10))
	btn.add_theme_stylebox_override("disabled", make_flat_box(PAPER, NAVY.lerp(PAPER, 0.6), 3, 2, 22, 10))
	btn.add_theme_color_override("font_disabled_color", NAVY.lerp(PAPER, 0.6))


func style_label(lbl: Label, font_size: int = 32, color: Color = NAVY) -> void:
	lbl.add_theme_font_override("font", get_display_font())
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)


## Big title with the red and mustard plates printed slightly off register behind it.
func make_headline(text: String, font_size: int, ink: Color = NAVY) -> Control:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var offset: float = maxf(3.0, font_size / 30.0)
	for plate: Array in [[MUSTARD, offset * 2.0], [RED, offset], [ink, 0.0]]:
		var lbl := Label.new()
		lbl.text = text
		lbl.position = Vector2.ONE * float(plate[1])
		style_label(lbl, font_size, plate[0])
		lbl.add_theme_constant_override("line_spacing", -int(font_size * 0.34))
		holder.add_child(lbl)
		holder.custom_minimum_size = lbl.get_combined_minimum_size()
	return holder


## Short comic wedges fanning out around a surprised character.
func draw_shock_lines(canvas: CanvasItem, center: Vector2, radius: float, degrees: Array) -> void:
	for deg: float in degrees:
		var dir := Vector2.from_angle(deg_to_rad(deg))
		var side: Vector2 = dir.orthogonal() * radius * 0.035
		var base: Vector2 = center + dir * radius
		canvas.draw_colored_polygon(PackedVector2Array([base, base + dir * radius * 0.26 + side, base + dir * radius * 0.26 - side]), NAVY)
