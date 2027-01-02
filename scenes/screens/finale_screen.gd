extends Control
## Plate 06: Finale screen.
## Uses the actual last-place character in the headline and illustration, beside their itemized receipt.
## Everyone who is not paying gets an award.
## Players still tied for last (SHARE THE BILL setting, or a single minigame) share the receipt.
## REMATCH preserves all seats and character picks intact.

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")
const SPLIT_Y: float = 640.0
const LOSER_AT := Vector2(1196, 620)

var _receipt: ItemizedBill # one loser
var _receipt_progress: float = 0.0
var _drawn_progress: float = -1.0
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
	var text: String = _headline_for(losers, ranked.size())
	var font_size: int = 190
	if losers.size() == 1: # keep clear of the receipt
		font_size = mini(190, int(190.0 * 1240.0 / Palette.get_display_font().get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 190).x))
	var headline := Palette.make_headline(text, font_size)
	headline.position = Vector2(66, -6)
	add_child(headline)

	# Winners celebrating on the left, each with an award
	var winners: Array[Dictionary] = []
	winners.assign(ranked.slice(0, ranked.size() - losers.size()))
	var awards := Awards.give(winners, SessionManager.history, SessionManager.seat_stats)
	var roomy: bool = losers.size() == 1 and winners.size() <= 3
	var step := Vector2(330, 0) if roomy else Vector2(245, 304) # row two's antenna clears row one's caption
	for i in range(winners.size()):
		var w: Dictionary = winners[i]
		var col: int = i % 4
		var row: int = int(i / 4)
		var rig := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
		add_child(rig)
		rig.position = (Vector2(200, 560) if roomy else Vector2(165, 462)) + step * Vector2(col, row)
		rig.configure(str(w["character_id"]), int(w["seat_index"]), false, 1.6 if roomy else 1.15)
		rig.set_pose("win")
		rig.holds_slice = true
		_add_award(rig.position + Vector2(0, 116 if roomy else 82), awards[int(w["seat_index"])], step.x - 24.0, 1.3 if roomy else 1.0)

	# Loser on the right holding the unrolling bill, or tied losers spread along it
	if losers.size() == 1:
		_receipt = ItemizedBill.new(losers[0], SessionManager.history, SessionManager.seat_stats)
		_receipt.position = Vector2(1378, 30)
		add_child(_receipt)
		_add_loser(losers[0], LOSER_AT, 2.3)
	else:
		var gap: float = maxf(560.0 / float(losers.size() - 1), 190.0)
		for i in range(losers.size()):
			_loser_xs.append(1740.0 - gap * float(losers.size() - 1 - i))
			_add_loser(losers[i], Vector2(_loser_xs[i], SPLIT_Y), minf(1.9, gap / 170.0))

	# Bottom-left REMATCH / MENU matching Plate 06. SceneRouter handles B.
	var actions := HBoxContainer.new()
	actions.position = Vector2(72, 966)
	actions.add_theme_constant_override("separation", 48)
	add_child(actions)
	var btn_rematch := PromptButton.new("A", "REMATCH", func() -> void:
		if SceneRouter.is_busy():
			return
		SessionManager.rematch_keeping_seats()
		if not SessionManager.is_single_minigame_mode:
			SessionManager.prepare_next_match_round()
		SceneRouter.go_to("gameplay", "stamp")
	, 60)
	btn_rematch.focus_mode = Control.FOCUS_ALL
	actions.add_child(btn_rematch)
	actions.add_child(PromptButton.new("B", "MENU", SceneRouter.go_to.bind("title"), 60))

	add_child(PadBanner.new(Vector2(690, 982)))

	create_tween().tween_callback(btn_rematch.grab_focus).set_delay(1.5)

	if SessionManager.reduced_motion:
		_receipt_progress = 1.0
	else:
		var tween := create_tween()
		tween.tween_property(self, "_receipt_progress", 1.0, 1.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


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


func _add_award(at: Vector2, award: Array, width: float, text_scale: float) -> void:
	var box := VBoxContainer.new()
	box.position = at - Vector2(width * 0.5, 0)
	box.add_theme_constant_override("separation", -4)
	add_child(box)
	for line: Array in [[award[0], 30, Palette.RED], [award[1], 26, Palette.NAVY]]:
		var lbl := Label.new()
		lbl.text = line[0]
		lbl.custom_minimum_size.x = width
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_constant_override("line_spacing", -6)
		Palette.style_label(lbl, int(line[1] * text_scale), line[2])
		box.add_child(lbl)


func _add_loser(seat: Dictionary, pos: Vector2, size_scale: float) -> void:
	var rig := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
	add_child(rig)
	rig.position = pos
	rig.configure(str(seat["character_id"]), int(seat["seat_index"]), false, size_scale)
	rig.set_pose("loss")


func _process(_delta: float) -> void:
	if _receipt:
		if _receipt.progress != _receipt_progress:
			_receipt.progress = _receipt_progress
	elif _drawn_progress != _receipt_progress:
		_drawn_progress = _receipt_progress
		queue_redraw()


func _draw() -> void:
	if _loser_xs.is_empty():
		Palette.draw_shock_lines(self, LOSER_AT, 205.0, [-125.0, -112.0, -68.0, -55.0])
	else:
		_draw_shared_receipt()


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
