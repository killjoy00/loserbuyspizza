extends Control
## Plate 01: Title screen.
## Stacked LOSER / BUYS / PIZZA wordmark flush left over PLAY, MINIGAMES, SETTINGS, QUIT.

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var left_col := VBoxContainer.new()
	left_col.position = Vector2(96, 86)
	left_col.custom_minimum_size = Vector2(560, 900)
	left_col.add_theme_constant_override("separation", 22)
	add_child(left_col)

	var wordmark_holder := Control.new()
	wordmark_holder.custom_minimum_size = Vector2(540, 410)
	left_col.add_child(wordmark_holder)
	_build_stacked_wordmark(wordmark_holder)

	var subtitle := Label.new()
	subtitle.text = "2-8 PLAYERS · %d GAMES · LAST PLACE PAYS" % MinigameRegistry.get_total_count()
	Palette.style_label(subtitle, 28, Palette.DARK_TEAL)
	left_col.add_child(subtitle)

	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 14)
	menu.custom_minimum_size = Vector2(360, 300)
	left_col.add_child(menu)

	var btn_play := Button.new()
	btn_play.text = "▶  PLAY"
	Palette.style_button(btn_play, 44, true)
	btn_play.pressed.connect(func() -> void:
		SessionManager.start_new_match()
		SceneRouter.go_to("join", "peel")
	)
	menu.add_child(btn_play)

	var btn_games := Button.new()
	btn_games.text = "MINIGAMES (%d)" % MinigameRegistry.get_total_count()
	Palette.style_button(btn_games, 38, false)
	btn_games.pressed.connect(func() -> void:
		SceneRouter.go_to("minigame_picker", "peel")
	)
	menu.add_child(btn_games)

	var btn_settings := Button.new()
	btn_settings.text = "SETTINGS"
	Palette.style_button(btn_settings, 38, false)
	btn_settings.pressed.connect(func() -> void:
		SceneRouter.go_to("settings", "peel")
	)
	menu.add_child(btn_settings)

	var btn_quit := Button.new()
	btn_quit.text = "QUIT"
	Palette.style_button(btn_quit, 38, false)
	btn_quit.pressed.connect(func() -> void:
		get_tree().quit()
	)
	menu.add_child(btn_quit)

	btn_play.grab_focus()

	# Showcase cast scrambling around a muted single pizza on the right
	_spawn_title_cast()


func _build_stacked_wordmark(parent: Control) -> void:
	var lines := ["LOSER", "BUYS", "PIZZA"]
	for i in range(lines.size()):
		var y: float = float(i) * 124.0
		var mustard_lbl := Label.new()
		mustard_lbl.text = lines[i]
		mustard_lbl.position = Vector2(8, y + 8)
		Palette.style_label(mustard_lbl, 134, Palette.MUSTARD)
		parent.add_child(mustard_lbl)

		var red_lbl := Label.new()
		red_lbl.text = lines[i]
		red_lbl.position = Vector2(4, y + 4)
		Palette.style_label(red_lbl, 134, Palette.RED)
		parent.add_child(red_lbl)

		var navy_lbl := Label.new()
		navy_lbl.text = lines[i]
		navy_lbl.position = Vector2(0, y)
		Palette.style_label(navy_lbl, 134, Palette.NAVY)
		parent.add_child(navy_lbl)


func _spawn_title_cast() -> void:
	var center := Vector2(1300, 540)
	var cast_ids := ["spike", "chip", "chill", "bolt", "ace", "diva", "vex"]
	for i in range(cast_ids.size()):
		var a: float = -PI * 0.85 + float(i) * (TAU / 8.0)
		var rig := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
		add_child(rig)
		rig.position = center + Vector2(cos(a) * 290.0, sin(a) * 250.0)
		rig.configure(cast_ids[i], -1, false, 1.15)
		rig.set_pose("win" if i % 2 == 0 else "idle")

	# Gus slipping off the broken wedge with the bill
	var gus := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
	add_child(gus)
	gus.position = center + Vector2(245, 225)
	gus.configure("gus", -1, false, 1.4)
	gus.set_pose("loss")


func _draw() -> void:
	# Muted 8-slice key-art pizza (kept quieter than the bright cast)
	var center := Vector2(1300, 540)
	var outer_r := 395.0
	var inner_r := 340.0
	draw_circle(center, outer_r, Color("#E3A73D").lerp(Palette.PAPER, 0.35))
	draw_circle(center, inner_r, Color("#FBF4E1").lerp(Color("#E3A73D"), 0.18))
	draw_arc(center, outer_r, 0.0, TAU, 64, Palette.NAVY, 6.0, true)
	draw_arc(center, inner_r, 0.0, TAU, 64, Palette.NAVY, 4.0, true)
	for i in range(8):
		var a := float(i) * (TAU / 8.0)
		draw_line(center, center + Vector2(cos(a), sin(a)) * outer_r, Palette.NAVY, 4.0)
