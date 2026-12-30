class_name SeatPlate
extends PanelContainer
## Bottom Gameplay HUD plate: character portrait, P1-P8 seat tag, and clean score digit.
## Kept in fixed seat order even when someone takes the lead.

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")

var seat_index: int = 0
var character_id: String = "bolt"
var score_value: int = 0
var is_ready: bool = false: # confirmed the instructions
	set(value):
		is_ready = value
		queue_redraw()

var _tag_label: Label
var _score_label: Label
var _rig_anchor: Control
var _rig: CharacterRig


func _ready() -> void:
	custom_minimum_size = Vector2(200, 82)
	add_theme_stylebox_override("panel", Palette.make_flat_box(Palette.PAPER, Palette.NAVY, 4, 10, 10, 6))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)

	_rig_anchor = Control.new()
	_rig_anchor.custom_minimum_size = Vector2(58, 60)
	row.add_child(_rig_anchor)

	_rig = CHARACTER_RIG_SCENE.instantiate() as CharacterRig
	_rig_anchor.add_child(_rig)
	_rig.position = Vector2(29, 34)

	_tag_label = Label.new()
	Palette.style_label(_tag_label, 28, Palette.PAPER)
	_tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tag_label.custom_minimum_size = Vector2(46, 36)
	row.add_child(_tag_label)

	_score_label = Label.new()
	Palette.style_label(_score_label, 42, Palette.NAVY)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_score_label)

	_apply_visuals()


func setup(p_seat_index: int, p_character_id: String, initial_score: int = 0) -> void:
	seat_index = p_seat_index
	character_id = p_character_id
	score_value = initial_score
	if is_node_ready():
		_apply_visuals()


func set_score(new_score: int) -> void:
	score_value = new_score
	if _score_label:
		_score_label.text = str(score_value)


## READY tab standing on top of the plate.
func _draw() -> void:
	if not is_ready:
		return
	var tab := Rect2(size.x * 0.5 - 70.0, -46.0, 140.0, 50.0)
	draw_style_box(Palette.make_flat_box(Palette.DARK_TEAL, Palette.NAVY, 4, 8), tab)
	draw_string(Palette.get_display_font(), Vector2(tab.position.x, -10.0), "READY", HORIZONTAL_ALIGNMENT_CENTER, tab.size.x, 32, Palette.PAPER)


func _apply_visuals() -> void:
	var cdata := Palette.get_character(character_id)
	if _rig:
		_rig.configure(character_id, seat_index, false, 0.44)
	if _tag_label:
		_tag_label.text = "P%d" % (seat_index + 1)
		_tag_label.add_theme_color_override("font_color", cdata.get_contrast_color())
		_tag_label.add_theme_stylebox_override("normal", Palette.make_flat_box(cdata.color, Palette.NAVY, 2, 4, 6, 2))
	if _score_label:
		_score_label.text = str(score_value)
