extends Control
## Round picker. Opens on the games that are ready to play; the rest of the catalog is one press away.

var _ready_only: bool = true
var _ready_btn: Button
var _search_input: LineEdit
var _players_opt: OptionButton
var _genre_opt: OptionButton
var _format_opt: OptionButton
var _count_lbl: Label
var _list_box: GridContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var root := VBoxContainer.new()
	root.position = Vector2(56, 36)
	root.size = Vector2(1808, 1008)
	root.add_theme_constant_override("separation", 16)
	add_child(root)

	# Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 40)
	root.add_child(header)

	var title := Label.new()
	title.text = "MINIGAMES"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Palette.style_label(title, 88, Palette.NAVY)
	header.add_child(title)

	_count_lbl = Label.new()
	Palette.style_label(_count_lbl, 40, Palette.RED)
	header.add_child(_count_lbl)
	header.add_child(PromptButton.new("B", "BACK", SceneRouter.go_to.bind("title")))

	# Filter bar
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 12)
	root.add_child(filters)

	_ready_btn = Button.new()
	_ready_btn.custom_minimum_size = Vector2(360, 62)
	Palette.style_button(_ready_btn, 32, false)
	_ready_btn.pressed.connect(func() -> void:
		_ready_only = not _ready_only
		_rebuild_list()
	)
	filters.add_child(_ready_btn)

	_players_opt = _add_dropdown(filters, "ANY PLAYERS")
	for p in range(2, 9):
		_players_opt.add_item("%d PLAYERS" % p, p)
	_genre_opt = _add_dropdown(filters, "ALL GENRES")
	for g in MinigameRegistry.get_genres():
		_genre_opt.add_item(g)
	_format_opt = _add_dropdown(filters, "ALL FORMATS")
	for f in MinigameRegistry.get_formats():
		_format_opt.add_item(f)

	_search_input = LineEdit.new()
	_search_input.placeholder_text = "SEARCH"
	_search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_input.add_theme_font_override("font", Palette.get_display_font())
	_search_input.add_theme_font_size_override("font_size", 32)
	_search_input.add_theme_color_override("font_color", Palette.NAVY)
	_search_input.add_theme_color_override("caret_color", Palette.NAVY)
	_search_input.add_theme_color_override("font_placeholder_color", Palette.NAVY.lerp(Palette.PAPER, 0.45))
	_search_input.add_theme_stylebox_override("normal", Palette.make_flat_box(Palette.PAPER, Palette.NAVY, 3, 2, 18, 6))
	_search_input.add_theme_stylebox_override("focus", Palette.make_flat_box(Palette.PAPER, Palette.RED, 5, 2, 18, 6))
	_search_input.focus_entered.connect(_search_input.edit) # otherwise you must press Enter first, and WASD moves away
	_search_input.text_changed.connect(func(_t: String) -> void: _rebuild_list())
	filters.add_child(_search_input)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)

	_list_box = GridContainer.new()
	_list_box.columns = 3
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("h_separation", 16)
	_list_box.add_theme_constant_override("v_separation", 16)
	scroll.add_child(_list_box)

	_rebuild_list()
	_focus_first_game.call_deferred()
	# D-pad browsing has to scroll the list, but following the first focus, before the cards have a size, jumps to the end.
	scroll.set_deferred("follow_focus", true)


func _focus_first_game() -> void:
	var buttons := _list_box.find_children("*", "Button", true, false)
	(buttons[0] as Button if not buttons.is_empty() else _ready_btn).grab_focus()


func _add_dropdown(parent: Control, first_item: String) -> OptionButton:
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(250, 62)
	opt.fit_to_longest_item = false
	opt.add_item(first_item, 0)
	Palette.style_button(opt, 32, false)
	opt.add_theme_constant_override("modulate_arrow", 1) # the default arrow is white on paper
	opt.add_theme_constant_override("arrow_margin", 16)
	var popup := opt.get_popup()
	popup.add_theme_font_override("font", Palette.get_display_font())
	popup.add_theme_font_size_override("font_size", 32)
	popup.add_theme_color_override("font_color", Palette.NAVY)
	popup.add_theme_color_override("font_hover_color", Palette.PAPER)
	popup.add_theme_stylebox_override("panel", Palette.make_flat_box(Palette.PAPER, Palette.NAVY, 4, 2, 12, 10))
	popup.add_theme_stylebox_override("hover", Palette.make_flat_box(Palette.RED, Palette.RED, 0, 0, 8, 4))
	opt.item_selected.connect(func(_i: int) -> void: _rebuild_list())
	parent.add_child(opt)
	return opt


func _rebuild_list() -> void:
	for child in _list_box.get_children():
		child.queue_free()

	var p_count: int = _players_opt.get_selected_id()
	var genre: String = "" if _genre_opt.selected <= 0 else _genre_opt.get_item_text(_genre_opt.selected)
	var fmt: String = "" if _format_opt.selected <= 0 else _format_opt.get_item_text(_format_opt.selected)
	var games := MinigameRegistry.filter_games(p_count, genre, fmt, "", _search_input.text, _ready_only)

	_ready_btn.text = "SHOW: READY TO PLAY" if _ready_only else "SHOW: ALL %d" % MinigameRegistry.get_total_count()
	_count_lbl.text = "%d %s" % [games.size(), "GAME" if games.size() == 1 else "GAMES"]
	if games.is_empty():
		var none := Label.new()
		none.text = "NO GAMES MATCH THESE FILTERS."
		Palette.style_label(none, 48, Palette.NAVY)
		_list_box.add_child(none)

	for meta in games:
		_list_box.add_child(_build_game_card(meta))


func _build_game_card(meta: MinigameMeta) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(575, 280)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var border_col := Palette.DARK_TEAL if meta.has_implemented_scene() else Palette.NAVY
	panel.add_theme_stylebox_override("panel", Palette.make_flat_box(Palette.PAPER, border_col, 3, 6, 16, 12))

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var top := HBoxContainer.new()
	box.add_child(top)

	var title := Label.new()
	title.text = "#%d  %s" % [meta.catalog_idx, meta.title.to_upper()]
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Palette.style_label(title, 42, Palette.NAVY)
	top.add_child(title)

	var badge := Label.new()
	badge.text = meta.status.to_upper()
	var badge_bg := Palette.DARK_TEAL if meta.status == "playable" else (Palette.MUSTARD if meta.status == "prototype" else Palette.PAPER)
	var badge_fg := Palette.PAPER if meta.status == "playable" else Palette.NAVY
	Palette.style_label(badge, 24, badge_fg)
	badge.add_theme_stylebox_override("normal", Palette.make_flat_box(badge_bg, Palette.NAVY, 2, 4, 8, 2))
	top.add_child(badge)

	var sub := Label.new()
	sub.text = "%s · %ds · %s · %s" % [meta.get_sizes_label(), meta.duration_sec, meta.format, meta.genre]
	Palette.style_label(sub, 28, Palette.RED)
	box.add_child(sub)

	var rule := Label.new()
	rule.text = meta.rule
	rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rule.size_flags_vertical = Control.SIZE_EXPAND_FILL
	Palette.style_label(rule, 26, Palette.NAVY)
	box.add_child(rule)

	var btn_launch := Button.new()
	btn_launch.text = "PLAY" if meta.has_implemented_scene() else "TEST STUB"
	Palette.style_button(btn_launch, 34, meta.has_implemented_scene())
	btn_launch.pressed.connect(func() -> void:
		if SceneRouter.is_busy() or not SessionManager.start_single_minigame(meta):
			return
		SceneRouter.go_to("gameplay", "stamp")
	)
	btn_launch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var launch := HBoxContainer.new()
	launch.add_theme_constant_override("separation", 12)
	launch.add_child(btn_launch)
	box.add_child(launch)
	if meta.has_implemented_scene():
		var btn_practice := Button.new()
		btn_practice.text = "PRACTICE ALONE"
		Palette.style_button(btn_practice, 34, false)
		btn_practice.pressed.connect(func() -> void:
			if SceneRouter.is_busy():
				return
			SessionManager.start_practice(meta)
			SceneRouter.go_to("gameplay", "stamp")
		)
		launch.add_child(btn_practice)

	return panel
