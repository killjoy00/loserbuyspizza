extends Control
## Plate 06: Finale screen.
## Uses the actual last-place character in the headline and illustration.
## REMATCH preserves all seats and character picks intact.

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")

var _receipt_progress: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var ranked := SessionManager.get_ranked_seats()
	if ranked.is_empty():
		SessionManager.ensure_minimum_demo_players(4)
		ranked = SessionManager.get_ranked_seats()

	var loser_seat: Dictionary = ranked[ranked.size() - 1]
	var loser_char := Palette.get_character(str(loser_seat["character_id"]))

	# Offset headline: "<LOSER> BUYS PIZZA."
	var headline_text := "%s BUYS\nPIZZA." % loser_char.display_name.to_upper()
	var off_m := Label.new()
	off_m.text = headline_text
	off_m.position = Vector2(76, 62)
	Palette.style_label(off_m, 134, Palette.MUSTARD)
	add_child(off_m)

	var off_r := Label.new()
	off_r.text = headline_text
	off_r.position = Vector2(72, 58)
	Palette.style_label(off_r, 134, Palette.RED)
	add_child(off_r)

	var headline := Label.new()
	headline.text = headline_text
	headline.position = Vector2(68, 54)
	Palette.style_label(headline, 134, Palette.NAVY)
	add_child(headline)

	# Winners celebrating on the left
	var winners: Array[Dictionary] = []
	winners.assign(ranked.slice(0, ranked.size() - 1))
	for i in range(winners.size()):
		var w: Dictionary = winners[i]
		var col: int = i % 4
		var row: int = int(i / 4)
		var rig := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
		add_child(rig)
		rig.position = Vector2(180 + col * 215, 515 + row * 230)
		rig.configure(str(w["character_id"]), int(w["seat_index"]), false, 1.35)
		rig.set_pose("win")

	# Loser on the right holding the unrolling bill
	var loser_rig := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
	add_child(loser_rig)
	loser_rig.position = Vector2(1465, 430)
	loser_rig.configure(loser_char.id, int(loser_seat["seat_index"]), false, 2.3)
	loser_rig.set_pose("loss")

	# Bottom-left REMATCH / MENU buttons matching Plate 06
	var actions := HBoxContainer.new()
	actions.position = Vector2(72, 946)
	actions.add_theme_constant_override("separation", 24)
	add_child(actions)

	var btn_rematch := Button.new()
	btn_rematch.text = "A  REMATCH"
	Palette.style_button(btn_rematch, 44, true)
	btn_rematch.pressed.connect(func() -> void:
		if SceneRouter.is_busy():
			return
		SessionManager.rematch_keeping_seats()
		if not SessionManager.is_single_minigame_mode:
			SessionManager.prepare_next_match_round()
		SceneRouter.go_to("gameplay", "stamp")
	)
	actions.add_child(btn_rematch)

	var btn_menu := Button.new()
	btn_menu.text = "B  MENU"
	Palette.style_button(btn_menu, 44, false)
	btn_menu.pressed.connect(func() -> void:
		SceneRouter.go_to("title", "peel")
	)
	actions.add_child(btn_menu)

	create_tween().tween_callback(btn_rematch.grab_focus).set_delay(1.5)

	var tween := create_tween()
	tween.tween_property(self, "_receipt_progress", 1.0, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _process(_delta: float) -> void:
	if _receipt_progress < 1.0:
		queue_redraw()


func _draw() -> void:
	# Unrolling receipt pooling at the loser's feet (leaving their silhouette clearly visible)
	var h: float = 470.0 * _receipt_progress
	if h <= 4.0:
		return
	var strip := Rect2(1260, 490, 190, h)
	draw_rect(strip, Palette.PAPER, true)
	draw_rect(strip, Palette.NAVY, false, 6.0)
	var line_count: int = int(h / 34.0)
	for i in range(line_count):
		var y := strip.position.y + 24.0 + float(i) * 34.0
		draw_line(Vector2(strip.position.x + 26.0, y), Vector2(strip.position.x + 164.0, y), Palette.NAVY, 4.0)
