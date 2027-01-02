extends "res://tools/tests/test_case.gd"
## Finds text too small for a Steam Deck. Valve's Deck check wants every character at least 9 px tall at 1280x800,
## which is 20 px for this font on the 1920x1080 canvas.
## With a game's number, plays it at its smallest and largest headcount. With no arguments, opens every screen.

const SMALLEST: int = 20
const SCREENS: Array = ["title", "join", "player_select", "settings", "game_pool", "minigame_picker", "gameplay", "standings", "round_pick", "finale"]

var _font: FontFile = Palette.get_display_font()


func run(args: PackedStringArray) -> void:
	if args.is_empty():
		await _check_screens()
	else:
		var meta := MinigameRegistry.get_by_idx(int(args[0]))
		for count: int in [meta.player_counts.min(), meta.player_counts.max()]:
			await _play(meta, count)


func _play(meta: MinigameMeta, count: int) -> void:
	var game := open_round(meta, range(count).map(func(_i: int) -> bool: return true), count, {})
	_font.clear_size_cache(0)
	game.start_round()
	for tick in ticks_in(meta):
		if not game.is_running:
			break
		game._physics_process(DT)
		if tick % 20 == 0:
			await get_tree().process_frame
			if not _check_sizes("%dp after %.0f s" % [count, tick * DT]):
				break
	game.free()


func _check_screens() -> void:
	SessionManager.reset_seats()
	await open_main()
	for i in 8:
		SessionManager.add_bot_seat()
		SessionManager.seats[i].is_bot = i > 3
	SessionManager.start_new_match()
	SessionManager.prepare_next_match_round()
	for i in 8:
		SessionManager.seats[i].total_score = 8 - i
	SessionManager.current_last_place_seat = 0
	for r in 10:
		SessionManager.history.append({"title": SessionManager.current_minigame.title, "points": {0: 1, 1: 2, 2: 2, 3: 2, 4: 2, 5: 2, 6: 3, 7: 3}, "loser": 0, "picked_by": -1, "tiebreaker": false})
	for screen: String in SCREENS:
		await go_to(screen)
		check(current_screen() == screen, "%s did not open" % screen)
		await _redraw_and_check(screen)
	add_child(PauseMenu.new(0, SessionManager.current_minigame))
	await wait_frames(30)
	await _redraw_and_check("the pause menu")


## Building a screen also measures text at sizes that never show, so only what is drawn from here on counts.
func _redraw_and_check(where: String) -> void:
	_font.clear_size_cache(0)
	for item: CanvasItem in find_children("*", "CanvasItem", true, false):
		item.queue_redraw()
	await wait_frames(90)
	_check_sizes(where)


## The font remembers every size it has drawn since clear_size_cache(). That is before any scaling, so scaled things are looked at one by one.
func _check_sizes(where: String) -> bool:
	var small: Array = _font.get_size_cache_list(0).filter(func(size: Vector2i) -> bool: return size.x < SMALLEST).map(func(size: Vector2i) -> String: return "drawn at %d" % size.x)
	for control: Control in find_children("*", "Control", true, false):
		if control.is_visible_in_tree() and (control is Label or control is Button or control is LineEdit) and not control.text.is_empty():
			var size: float = control.get_theme_font_size("font_size") * control.get_global_transform().get_scale().y
			if size < SMALLEST - 0.1:
				small.append("\"%s\" at %.1f" % [control.text, size])
	for rig: CharacterRig in find_children("*", "CharacterRig", true, false):
		if rig.is_visible_in_tree() and rig.show_seat_tag and rig.seat_index >= 0:
			var size: float = rig.TAG_TEXT_SIZE * rig.get_tag_scale() * rig.get_global_transform().get_scale().y
			if size < SMALLEST - 0.1:
				small.append("P%d's tag at %.1f" % [rig.seat_index + 1, size])
	return check(small.is_empty(), "%s: text under %d px, %s" % [where, SMALLEST, ", ".join(small)])
