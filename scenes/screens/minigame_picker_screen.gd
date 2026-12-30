extends Control
## Direct round picker for browsing, filtering, and launching all 93 catalog minigames.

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
	header.add_theme_constant_override("separation", 18)
	root.add_child(header)

	var title := Label.new()
	title.text = "ALL %d MINIGAMES" % MinigameRegistry.get_total_count()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Palette.style_label(title, 64, Palette.NAVY)
	header.add_child(title)

	_count_lbl = Label.new()
	Palette.style_label(_count_lbl, 34, Palette.RED)
	header.add_child(_count_lbl)

	var btn_back := Button.new()
	btn_back.text = "BACK"
	Palette.style_button(btn_back, 32, false)
	btn_back.pressed.connect(func() -> void:
		SceneRouter.go_to("title", "peel")
	)
	header.add_child(btn_back)
	btn_back.grab_focus.call_deferred()

	# Filter bar
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 12)
	root.add_child(filters)

	_search_input = LineEdit.new()
	_search_input.placeholder_text = "Search #number, title, rule, or reference..."
	_search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_input.custom_minimum_size = Vector2(420, 52)
	_search_input.text_changed.connect(func(_t: String) -> void: _rebuild_list())
	filters.add_child(_search_input)

	_players_opt = OptionButton.new()
	_players_opt.custom_minimum_size = Vector2(190, 52)
	_players_opt.add_item("Any players", 0)
	for p in range(2, 9):
		_players_opt.add_item("%d players" % p, p)
	_players_opt.item_selected.connect(func(_i: int) -> void: _rebuild_list())
	filters.add_child(_players_opt)

	_genre_opt = OptionButton.new()
	_genre_opt.custom_minimum_size = Vector2(210, 52)
	_genre_opt.add_item("All genres")
	for g in MinigameRegistry.get_genres():
		_genre_opt.add_item(g)
	_genre_opt.item_selected.connect(func(_i: int) -> void: _rebuild_list())
	filters.add_child(_genre_opt)

	_format_opt = OptionButton.new()
	_format_opt.custom_minimum_size = Vector2(220, 52)
	_format_opt.add_item("All formats")
	for f in MinigameRegistry.get_formats():
		_format_opt.add_item(f)
	_format_opt.item_selected.connect(func(_i: int) -> void: _rebuild_list())
	filters.add_child(_format_opt)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true # D-pad browsing has to scroll the list
	root.add_child(scroll)

	_list_box = GridContainer.new()
	_list_box.columns = 3
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("h_separation", 16)
	_list_box.add_theme_constant_override("v_separation", 16)
	scroll.add_child(_list_box)

	_rebuild_list()


func _rebuild_list() -> void:
	for child in _list_box.get_children():
		child.queue_free()

	var p_count: int = _players_opt.get_selected_id()
	var genre: String = "" if _genre_opt.selected <= 0 else _genre_opt.get_item_text(_genre_opt.selected)
	var fmt: String = "" if _format_opt.selected <= 0 else _format_opt.get_item_text(_format_opt.selected)
	var games := MinigameRegistry.filter_games(p_count, genre, fmt, "", _search_input.text, false)

	_count_lbl.text = "%d SHOWN · %d BUILT" % [games.size(), MinigameRegistry.get_implemented_count()]

	for meta in games:
		_list_box.add_child(_build_game_card(meta))


func _build_game_card(meta: MinigameMeta) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(575, 210)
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
	Palette.style_label(title, 34, Palette.NAVY)
	top.add_child(title)

	var badge := Label.new()
	badge.text = meta.status.to_upper()
	var badge_bg := Palette.DARK_TEAL if meta.status == "playable" else (Palette.MUSTARD if meta.status == "prototype" else Palette.PAPER)
	var badge_fg := Palette.PAPER if meta.status == "playable" else Palette.NAVY
	Palette.style_label(badge, 20, badge_fg)
	badge.add_theme_stylebox_override("normal", Palette.make_flat_box(badge_bg, Palette.NAVY, 2, 4, 8, 2))
	top.add_child(badge)

	var sub := Label.new()
	sub.text = "%s · %ds · %s · %s" % [meta.get_sizes_label(), meta.duration_sec, meta.format, meta.genre]
	Palette.style_label(sub, 22, Palette.RED)
	box.add_child(sub)

	var rule := Label.new()
	rule.text = meta.rule
	rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rule.size_flags_vertical = Control.SIZE_EXPAND_FILL
	Palette.style_label(rule, 20, Palette.NAVY)
	box.add_child(rule)

	var btn_launch := Button.new()
	btn_launch.text = "PLAY" if meta.has_implemented_scene() else "TEST STUB"
	Palette.style_button(btn_launch, 26, meta.has_implemented_scene())
	btn_launch.pressed.connect(func() -> void:
		if SceneRouter.is_busy() or not SessionManager.start_single_minigame(meta):
			return
		SceneRouter.go_to("gameplay", "stamp")
	)
	box.add_child(btn_launch)

	return panel
