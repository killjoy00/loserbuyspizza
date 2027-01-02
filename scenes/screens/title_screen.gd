extends Control
## Plate 01: Title screen.
## Stacked LOSER / BUYS / PIZZA wordmark flush left over PLAY, MINIGAMES, SETTINGS, QUIT.
## Seven players scramble over a muted pizza while Gus slips off the broken wedge with the bill.

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")
const PIZZA_CENTER := Vector2(1170, 520)
const PIZZA_RADII := Vector2(600, 430)
const SLICE: float = TAU / 8.0
const DEPTH := Vector2(0, 34)
const WEDGE_SHIFT := Vector2(78, 62) # how far the broken slice has slid

var _menu: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var wordmark := Palette.make_headline("LOSER\nBUYS\nPIZZA", 196)
	wordmark.position = Vector2(66, 20)
	add_child(wordmark)

	_menu = VBoxContainer.new()
	_menu.position = Vector2(0, 590)
	_menu.add_theme_constant_override("separation", 2)
	add_child(_menu)
	_add_item("PLAY", func() -> void:
		SessionManager.start_new_match()
		SceneRouter.go_to("join", "peel")
	)
	_add_item("MINIGAMES", SceneRouter.go_to.bind("minigame_picker"))
	_add_item("SETTINGS", SceneRouter.go_to.bind("settings"))
	if not OS.has_feature("web"): # a web page cannot close itself
		_add_item("QUIT", get_tree().quit)
	(_menu.get_child(0) as Button).grab_focus()

	_spawn_cast()


## Plain type until selected, then a red ribbon running in from the screen edge.
func _add_item(text: String, action: Callable) -> void:
	var btn := Button.new()
	btn.text = text
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(500, 92)
	btn.add_theme_font_override("font", Palette.get_display_font())
	btn.add_theme_font_size_override("font_size", 64)
	btn.add_theme_color_override("font_color", Palette.NAVY)
	btn.add_theme_color_override("font_hover_color", Palette.PAPER)
	btn.add_theme_color_override("font_focus_color", Palette.PAPER)
	btn.add_theme_color_override("font_pressed_color", Palette.PAPER)
	btn.add_theme_color_override("font_hover_pressed_color", Palette.PAPER)
	var plain := StyleBoxEmpty.new()
	plain.content_margin_left = 130.0
	var ribbon := Palette.make_flat_box(Palette.RED, Palette.RED, 0, 0, 130, 0)
	ribbon.skew = Vector2(0.22, 0.0)
	ribbon.expand_margin_left = 60.0
	for state: String in ["normal", "hover"]:
		btn.add_theme_stylebox_override(state, plain)
	for state: String in ["focus", "pressed", "hover_pressed"]:
		btn.add_theme_stylebox_override(state, ribbon)
	btn.mouse_entered.connect(btn.grab_focus)
	btn.pressed.connect(action)
	btn.draw.connect(func() -> void:
		if btn.has_focus():
			var y: float = btn.size.y * 0.5
			btn.draw_colored_polygon(PackedVector2Array([Vector2(74, y - 22), Vector2(110, y), Vector2(74, y + 22)]), Palette.PAPER)
	)
	_menu.add_child(btn)


func _spawn_cast() -> void:
	var cast := {0: "ace", 2: "diva", 3: "vex", 4: "spike", 5: "chip", 6: "chill", 7: "bolt"} # slice -> character
	for slice: int in cast:
		var rig := _add_rig(str(cast[slice]), _on_pizza(slice * SLICE, 0.66) - Vector2(0, 30), 1.25)
		rig.set_pose("win" if slice % 2 == 0 else "idle")

	add_child(Receipt.new(PackedVector2Array([
		Vector2(1640, 735), Vector2(1700, 610), Vector2(1810, 600), Vector2(1845, 710),
		Vector2(1770, 810), Vector2(1700, 900), Vector2(1740, 985), Vector2(1640, 1050),
	]), 92.0))
	_add_rig("gus", _on_pizza(SLICE, 0.6) + WEDGE_SHIFT - Vector2(0, 30), 1.6).set_pose("loss")


func _add_rig(character_id: String, pos: Vector2, size_scale: float) -> CharacterRig:
	var rig := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
	add_child(rig)
	rig.position = pos
	rig.configure(character_id, -1, false, size_scale)
	return rig


func _on_pizza(angle: float, radius: float) -> Vector2:
	return PIZZA_CENTER + Vector2(cos(angle), sin(angle)) * PIZZA_RADII * radius


func _draw() -> void:
	_draw_pizza(SLICE * 1.5, 7, Vector2.ZERO)
	_draw_pizza(SLICE * 0.5, 1, WEDGE_SHIFT)
	for crumb: Vector2 in [Vector2(1290, 1000), Vector2(1330, 1030), Vector2(620, 860), Vector2(650, 900)]:
		draw_circle(crumb, 11.0, Palette.NAVY)
		draw_circle(crumb, 6.5, Palette.MUSTARD)


## `slices` slices clockwise from `start`, kept quieter than the bright cast.
func _draw_pizza(start: float, slices: int, shift: Vector2) -> void:
	var cheese := Palette.MUSTARD.lerp(Palette.PAPER, 0.72)
	var crust := Palette.MUSTARD.lerp(Palette.PAPER, 0.3)
	var pepperoni := Palette.RED.lerp(Palette.PAPER, 0.5)
	var end: float = start + slices * SLICE
	var center: Vector2 = PIZZA_CENTER + shift
	var outer := _arc(start, end, 1.0, shift)
	var inner := _arc(start, end, 0.87, shift)

	var side := outer.duplicate()
	side.append(center)
	for i in side.size():
		side[i] += DEPTH
	draw_colored_polygon(side, Palette.MUSTARD)
	side.append(side[0])
	draw_polyline(side, Palette.NAVY, 6.0, true)

	for ring: Array in [[outer, crust], [inner, cheese]]:
		var face: PackedVector2Array = ring[0].duplicate()
		face.append(center)
		draw_colored_polygon(face, ring[1])
	draw_polyline(inner, Palette.NAVY, 3.0, true)
	for i in slices:
		for spot: Vector2 in [Vector2(0.2, 0.42), Vector2(0.78, 0.68)]: # share of the slice, radius
			var at: Vector2 = _on_pizza(start + (i + spot.x) * SLICE, spot.y) + shift
			draw_set_transform(at, 0.0, Vector2(1.0, 0.72))
			draw_circle(Vector2.ZERO, 38.0, pepperoni.darkened(0.12))
			draw_circle(Vector2.ZERO, 33.0, pepperoni)
			draw_set_transform(Vector2.ZERO)
	for i in slices + 1:
		draw_line(center, _on_pizza(start + i * SLICE, 1.0) + shift, Palette.NAVY, 5.0, true)
	draw_polyline(outer, Palette.NAVY, 6.0, true)


func _arc(from: float, to: float, radius: float, shift: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var steps: int = int((to - from) / 0.07)
	for i in steps + 1:
		pts.append(_on_pizza(lerpf(from, to, float(i) / steps), radius) + shift)
	return pts
