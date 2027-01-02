extends Control
## Whoever holds the bill chooses the next game from three. Only their pad works here; the clock picks if they stall.

const CHARACTER_RIG_SCENE: PackedScene = preload("res://scenes/components/character_rig.tscn")
const PICK_SEC: float = 12.0
const BOT_PICK_SEC: float = 1.8
const OPENING_BEAT: float = 0.6 # so the press that left the standings cannot also pick

var _seat: Dictionary
var _games: Array[MinigameMeta] = []
var _cards: Array[Button] = []
var _clock_lbl: Label
var _time_left: float = PICK_SEC
var _picked: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not SessionManager.pending_loser_choices.is_empty():
		_games.assign(SessionManager.pending_loser_choices)
		SessionManager.pending_loser_choices.clear()
	else:
		_games = SessionManager.get_loser_choices()
	if _games.is_empty() or SessionManager.current_last_place_seat < 0 or SessionManager.current_last_place_seat >= SessionManager.seats.size():
		_picked = true
		SessionManager.prepare_next_match_round()
		SceneRouter.go_to("gameplay", "peel")
		return
	_seat = SessionManager.seats[SessionManager.current_last_place_seat]
	var is_bot: bool = bool(_seat["is_bot"])
	if is_bot:
		_time_left = BOT_PICK_SEC

	var who: String = Palette.get_character(str(_seat["character_id"])).display_name.to_upper()
	var headline := Palette.make_headline("%s HAS THE BILL.\n%s PICKS." % [who, who], 130)
	headline.position = Vector2(66, 0)
	add_child(headline)
	var rig := CHARACTER_RIG_SCENE.instantiate() as CharacterRig
	add_child(rig)
	rig.position = Vector2(1650, 190)
	rig.configure(str(_seat["character_id"]), int(_seat["seat_index"]), false, 1.7)

	var row := HBoxContainer.new()
	row.position = Vector2(66, 390)
	row.size = Vector2(1788, 470)
	row.add_theme_constant_override("separation", 30)
	add_child(row)
	for meta in _games:
		row.add_child(_build_card(meta))
	(_cards.pick_random() if is_bot else _cards[0]).grab_focus()

	_clock_lbl = Label.new()
	_clock_lbl.position = Vector2(72, 930)
	Palette.style_label(_clock_lbl, 56, Palette.RED)
	add_child(_clock_lbl)
	var prompt := PromptButton.new("A", "PLAY THIS ONE", func() -> void: pass, 52)
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE # a mouse clicks a card
	prompt.position = Vector2(1330, 924)
	prompt.visible = not is_bot
	add_child(prompt)

	add_child(PadBanner.new(Vector2(66, 1004)))


func _build_card(meta: MinigameMeta) -> Button:
	var count: int = SessionManager.get_active_round_seats().size()
	var card := Button.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("normal", Palette.make_flat_box(Palette.PAPER, Palette.NAVY, 6, 8))
	card.add_theme_stylebox_override("hover", Palette.make_flat_box(Palette.PAPER, Palette.NAVY, 6, 8))
	card.add_theme_stylebox_override("focus", Palette.make_flat_box(Palette.RED, Palette.NAVY, 10, 8))
	card.add_theme_stylebox_override("pressed", Palette.make_flat_box(Palette.RED, Palette.NAVY, 10, 8))
	card.pressed.connect(_pick.bind(meta))

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 34)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 14)
	card.add_child(box)
	var goal: String = meta.intro_objective if not meta.intro_objective.is_empty() else meta.rule
	var lines: Array[Label] = []
	for line: Array in [[meta.title.to_upper(), 68], [goal, 42], ["%s · %d SECONDS" % [meta.format_for(count).to_upper(), meta.duration_sec], 32]]:
		var lbl := Label.new()
		lbl.text = line[0]
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		Palette.style_label(lbl, line[1])
		box.add_child(lbl)
		lines.append(lbl)
	lines[1].size_flags_vertical = Control.SIZE_EXPAND_FILL

	var recolor := func() -> void:
		for lbl in lines:
			lbl.add_theme_color_override("font_color", Palette.PAPER if card.has_focus() else Palette.NAVY)
	card.focus_entered.connect(recolor)
	card.focus_exited.connect(recolor)
	card.mouse_entered.connect(func() -> void:
		if not bool(_seat["is_bot"]):
			card.grab_focus()
	)
	_cards.append(card)
	return card


func _process(delta: float) -> void:
	if _picked:
		return
	_time_left -= delta
	_clock_lbl.text = "" if bool(_seat["is_bot"]) else "PICKS ITSELF IN %d" % maxi(1, ceili(_time_left))
	if _time_left <= 0.0:
		_pick(_games[maxi(_cards.find(get_viewport().gui_get_focus_owner()), 0)])


## Everybody else's pad is ignored, so a rival cannot choose for them.
func _input(event: InputEvent) -> void:
	var opening: bool = _time_left > PICK_SEC - OPENING_BEAT
	if bool(_seat["is_bot"]) or opening or not InputRouter.may_control(event, int(_seat["seat_index"])):
		get_viewport().set_input_as_handled()


func _pick(meta: MinigameMeta) -> void:
	if _picked:
		return
	_picked = true
	SessionManager.prepare_next_match_round(meta)
	SceneRouter.go_to("gameplay", "stamp")
