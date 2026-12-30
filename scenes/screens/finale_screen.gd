extends Control
## Plate 06: Finale screen.
## Uses the actual last-place character in the headline and illustration.
## Players still tied for last (SHARE THE BILL setting, or a single minigame) share the receipt.
## REMATCH preserves all seats and character picks intact.

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")
const SPLIT_Y: float = 640.0

var _receipt_progress: float = 0.0
var _loser_xs: Array[float] = [] # two or more entries: they hold the receipt between them


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var ranked := SessionManager.get_ranked_seats()
	if ranked.is_empty():
		SessionManager.ensure_minimum_demo_players(4)
		ranked = SessionManager.get_ranked_seats()

	var tied := SessionManager.get_tied_last_place_seats()
	var losers: Array[Dictionary] = [ranked[ranked.size() - 1]]
	if not tied.is_empty():
		losers = ranked.filter(func(s: Dictionary) -> bool: return tied.has(int(s["seat_index"])))

	# Offset headline: "<LOSER> BUYS PIZZA." or "<A> & <B> SPLIT THE BILL."
	var headline_text := _headline_for(losers, ranked.size())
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
	winners.assign(ranked.slice(0, ranked.size() - losers.size()))
	for i in range(winners.size()):
		var w: Dictionary = winners[i]
		var col: int = i % 4
		var row: int = int(i / 4)
		var rig := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
		add_child(rig)
		rig.position = Vector2(180 + col * 215, 515 + row * 230)
		rig.configure(str(w["character_id"]), int(w["seat_index"]), false, 1.35)
		rig.set_pose("win")

	# Loser on the right holding the unrolling bill, or tied losers spread along it
	if losers.size() == 1:
		_add_loser(losers[0], Vector2(1465, 430), 2.3)
	else:
		var gap: float = maxf(560.0 / float(losers.size() - 1), 190.0)
		for i in range(losers.size()):
			_loser_xs.append(1740.0 - gap * float(losers.size() - 1 - i))
			_add_loser(losers[i], Vector2(_loser_xs[i], SPLIT_Y), minf(1.9, gap / 170.0))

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


func _headline_for(losers: Array[Dictionary], player_count: int) -> String:
	var names := losers.map(func(s: Dictionary) -> String:
		return Palette.get_character(str(s["character_id"])).display_name.to_upper()
	)
	if losers.size() == 1:
		return "%s BUYS\nPIZZA." % names[0]
	if losers.size() == 2:
		return "%s & %s\nSPLIT THE BILL." % names
	if losers.size() == player_count:
		return "EVERYONE\nSPLITS THE BILL."
	return "%d PLAYERS\nSPLIT THE BILL." % losers.size()


func _add_loser(seat: Dictionary, pos: Vector2, size_scale: float) -> void:
	var rig := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
	add_child(rig)
	rig.position = pos
	rig.configure(str(seat["character_id"]), int(seat["seat_index"]), false, size_scale)
	rig.set_pose("loss")


func _process(_delta: float) -> void:
	if _receipt_progress < 1.0:
		queue_redraw()


func _draw() -> void:
	if not _loser_xs.is_empty():
		_draw_shared_receipt()
		return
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


## One long bill sagging between the first and last tied player, unrolling left to right.
func _draw_shared_receipt() -> void:
	var from_x: float = _loser_xs[0]
	var span: float = (_loser_xs[-1] - from_x) * _receipt_progress
	if span <= 4.0:
		return
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	for i in range(25):
		var t: float = float(i) / 24.0
		var pt := Vector2(from_x + span * t, SPLIT_Y + sin(t * PI) * 70.0)
		top.append(pt)
		bottom.append(pt + Vector2(0.0, 120.0))
	bottom.reverse()
	var strip := top + bottom
	draw_colored_polygon(strip, Palette.PAPER)
	strip.append(strip[0])
	draw_polyline(strip, Palette.NAVY, 6.0, true)
	for i in range(1, int(span / 34.0)):
		var t: float = float(i) * 34.0 / span
		var pt := Vector2(from_x + span * t, SPLIT_Y + sin(t * PI) * 70.0)
		draw_line(pt + Vector2(0.0, 22.0), pt + Vector2(0.0, 98.0), Palette.NAVY, 4.0)
