extends Control
## Game selector: which built games may turn up in a match. Saved between launches; new games start switched on.

const PRESETS: Array = ["EVERYTHING", "NO TRIVIA", "NO TEAMS", "QUICK ONES", "NOTHING"]
const QUICK_SEC: int = 45

var _games: Array[MinigameMeta] = MinigameRegistry.filter_games(0, "", "", "", "", true)
var _tiles: Array[Button] = []
var _count_lbl: Label
var _warning: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var title := Palette.make_headline("GAMES IN THE MIX", 120)
	title.position = Vector2(66, 6)
	add_child(title)
	_count_lbl = Label.new()
	_count_lbl.position = Vector2(1364, 48)
	_count_lbl.size = Vector2(500, 90)
	_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	Palette.style_label(_count_lbl, 64, Palette.RED)
	add_child(_count_lbl)

	var presets := HBoxContainer.new()
	presets.position = Vector2(72, 176)
	presets.add_theme_constant_override("separation", 14)
	add_child(presets)
	for preset: String in PRESETS:
		var btn := Button.new()
		btn.text = preset
		btn.custom_minimum_size = Vector2(344, 70)
		Palette.style_button(btn, 36, false)
		btn.mouse_entered.connect(btn.grab_focus)
		btn.pressed.connect(func() -> void:
			SessionManager.excluded_games.assign(_games.filter(func(m: MinigameMeta) -> bool: return not _preset_keeps(preset, m)).map(func(m: MinigameMeta) -> int: return m.catalog_idx))
			_changed()
		)
		presets.add_child(btn)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(72, 270)
	scroll.size = Vector2(1792, 610)
	add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(grid)
	for meta in _games:
		grid.add_child(_build_tile(meta))
	scroll.set_deferred("follow_focus", true) # not before the tiles have a size, or it jumps to the end

	_warning = Label.new()
	_warning.position = Vector2(72, 892)
	Palette.style_label(_warning, 34, Palette.RED)
	add_child(_warning)

	var footer := HBoxContainer.new()
	footer.position = Vector2(72, 962)
	footer.add_theme_constant_override("separation", 48)
	add_child(footer)
	var toggle := PromptButton.new("A", "ON / OFF", func() -> void: pass)
	toggle.mouse_filter = Control.MOUSE_FILTER_IGNORE # a mouse clicks the games themselves
	footer.add_child(toggle)
	footer.add_child(PromptButton.new("B", "BACK", SceneRouter.go_back))

	_changed()
	(presets.get_child(0) as Button).grab_focus()


func _preset_keeps(preset: String, meta: MinigameMeta) -> bool:
	match preset:
		"NO TRIVIA":
			return meta.genre != "Trivia"
		"NO TEAMS":
			return meta.format in ["Free-for-all", "Duel"]
		"QUICK ONES":
			return meta.duration_sec <= QUICK_SEC
	return preset == "EVERYTHING"


func _build_tile(meta: MinigameMeta) -> Button:
	var tile := Button.new()
	tile.custom_minimum_size = Vector2(428, 118)
	for state: String in ["normal", "hover", "focus", "pressed"]:
		tile.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	tile.mouse_entered.connect(tile.grab_focus)
	tile.pressed.connect(func() -> void:
		if SessionManager.excluded_games.has(meta.catalog_idx):
			SessionManager.excluded_games.erase(meta.catalog_idx)
		else:
			SessionManager.excluded_games.append(meta.catalog_idx)
		_changed()
	)
	tile.draw.connect(_draw_tile.bind(tile, meta))
	_tiles.append(tile)
	return tile


## On: teal with a tick. Off: bare paper, struck through.
func _draw_tile(tile: Button, meta: MinigameMeta) -> void:
	var on: bool = not SessionManager.excluded_games.has(meta.catalog_idx)
	var ink: Color = Palette.PAPER if on else Palette.NAVY.lerp(Palette.PAPER, 0.4)
	var border: Color = Palette.RED if tile.has_focus() else (Palette.NAVY if on else ink)
	tile.draw_style_box(Palette.make_flat_box(Palette.DARK_TEAL if on else Palette.PAPER, border, 9 if tile.has_focus() else 4, 6), Rect2(Vector2.ZERO, tile.size))
	var font := Palette.get_display_font()
	var title: String = meta.title.to_upper()
	tile.draw_string(font, Vector2(84, 56), title, HORIZONTAL_ALIGNMENT_LEFT, 336, 38, ink)
	tile.draw_string(font, Vector2(84, 96), "%s · %dS" % [meta.genre.to_upper(), meta.duration_sec], HORIZONTAL_ALIGNMENT_LEFT, 336, 28, ink)
	if on:
		tile.draw_polyline(PackedVector2Array([Vector2(26, 60), Vector2(42, 78), Vector2(68, 40)]), Palette.MUSTARD, 11.0)
	else:
		var width: float = minf(font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 38).x, 336.0)
		tile.draw_line(Vector2(80, 43), Vector2(88 + width, 43), Palette.RED, 5.0)


func _changed() -> void:
	SessionManager.save_settings()
	for tile in _tiles:
		tile.queue_redraw()
	var on: Array = _games.filter(func(m: MinigameMeta) -> bool: return not SessionManager.excluded_games.has(m.catalog_idx))
	_count_lbl.text = "%d OF %d ON" % [on.size(), _games.size()]

	var short: Array = [] # headcounts with nothing switched on
	for count in range(2, SessionManager.MAX_SEATS + 1):
		if not on.any(func(m: MinigameMeta) -> bool: return m.supports_player_count(count)):
			short.append(str(count))
	_warning.text = ""
	if on.is_empty():
		_warning.text = "NOTHING IS ON, SO EVERY GAME CAN TURN UP."
	elif not short.is_empty():
		_warning.text = "NONE OF THESE WORK WITH %s PLAYERS. THAT MANY GET THE FULL MENU." % " OR ".join(short)
