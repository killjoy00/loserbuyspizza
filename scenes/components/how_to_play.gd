class_name HowToPlay
extends VBoxContainer
## A round's name, goal and controls, sized to read from the couch. Used by the intro ribbon and the pause menu.

const WIDTH: float = 730.0
const LONG_GOAL: int = 90 # characters; games without a short intro_objective show their full rule


func _init(meta: MinigameMeta, title_prefix: String = "") -> void:
	add_theme_constant_override("separation", 10)

	var title := Label.new()
	title.text = title_prefix + meta.title.to_upper()
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.x = WIDTH
	Palette.style_label(title, 72, Palette.PAPER)
	add_child(title)

	var goal := Label.new()
	goal.text = meta.intro_objective if not meta.intro_objective.is_empty() else meta.rule
	goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal.custom_minimum_size.x = WIDTH
	Palette.style_label(goal, 46 if goal.text.length() <= LONG_GOAL else 36, Palette.PAPER)
	add_child(goal)

	var controls := Label.new()
	controls.text = "\n".join(Array(meta.controls_hint.split("   ", false)).map(func(c: String) -> String: return c.strip_edges()))
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.custom_minimum_size.x = WIDTH
	Palette.style_label(controls, 42, Palette.NAVY)
	controls.add_theme_stylebox_override("normal", Palette.make_flat_box(Palette.PAPER, Palette.NAVY, 0, 4, 20, 8))
	add_child(controls)
