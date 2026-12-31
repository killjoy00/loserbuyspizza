extends Control
## Main scene of the browser-test build: the real game, plus one "ST ..." console line ten times a second for the tests to read.
## Also keeps the game's own clock in window.gameMs, which runs slower than real time on a slow machine.
## F2 ends the round, F3 opens the finale, F4 has P2 lose and pick, F5 makes this the last round, F6 ends the round with P1 and P2 tied for last.


var _clock: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(game)
	var timer := Timer.new()
	timer.wait_time = 0.1
	timer.autostart = true
	timer.timeout.connect(_report)
	add_child(timer)


func _process(delta: float) -> void:
	_clock += delta
	JavaScriptBridge.eval("window.gameMs = %d" % (_clock * 1000.0))


func _screen() -> Node:
	return get_child(0)._active_screen


func _game() -> MinigameBase:
	return _screen()._minigame if is_instance_valid(_screen()) and "_minigame" in _screen() else null


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_F2:
			_game().finish_with_current_scores()
		KEY_F3:
			SceneRouter.go_to("finale")
		KEY_F4:
			SessionManager.current_last_place_seat = 1
			SceneRouter.go_to("round_pick")
		KEY_F5:
			SessionManager.current_round_number = SessionManager.rounds_per_match
		KEY_F6:
			_game().scores[0] = -5
			_game().scores[1] = -5
			_game().finish_with_current_scores()


func _report() -> void:
	var screen: String = SceneRouter._current_screen_key
	var focused := get_viewport().gui_get_focus_owner()
	var seats: Array = SessionManager.get_claimed_seats().map(func(s: Dictionary) -> String: return "P%d%s%s" % [s.seat_index + 1, "b" if s.is_bot else "", "+" if s.ready else "-"])
	var buttons: Array = []
	if screen == "title" or get_tree().paused:
		buttons = get_child(0).find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree()).map(func(b: Button) -> String: return b.text)
	var parts: Array = [
		screen,
		"focus=%s" % (focused.text if focused is Button else "-"),
		"paused=%s" % get_tree().paused,
		"seats=%s" % ",".join(seats),
		"lost=%s" % [InputRouter.get_waiting_seats()],
		"buttons=%s" % [buttons],
		"round=%d hist=%d bill=P%d tiebreak=%s" % [SessionManager.current_round_number, SessionManager.history.size(), SessionManager.current_last_place_seat + 1, SessionManager.tiebreaker_active],
		"game=%d" % (SessionManager.current_minigame.catalog_idx if SessionManager.current_minigame else 0),
		"SET rounds=%d tie=%s wait=%d picks=%s off=%s rule=%s bots=%s rumble=%s" % [SessionManager.rounds_per_match, SessionManager.sudden_death_tiebreaker, SessionManager.instructions_wait, SessionManager.loser_picks, SessionManager.excluded_games, SessionManager.house_rule_setting, SessionManager.bot_level, InputRouter.rumble_enabled],
	]
	if screen == "gameplay" and _game():
		var marks: Array = _screen()._plates_by_seat.keys().filter(func(i: int) -> bool: return _screen()._plates_by_seat[i].is_ready).map(func(i: int) -> int: return i + 1)
		var prompt: String = _screen()._ready_prompt.text if _screen()._ready_prompt else "none"
		parts.append("ROUND intro=%s run=%s marks=%s prompt=%s in=%s practice=%s rule=%s bots=%s" % [_screen()._in_intro, _game().is_running, marks, prompt, _game().scores.keys().map(func(i: int) -> int: return i + 1), SessionManager.is_practice, SessionManager.current_rule, _game().bot_level])
	if screen == "round_pick" and is_instance_valid(_screen()) and "_cards" in _screen():
		parts.append("PICK card=%d picked=%s" % [_screen()._cards.find(focused), _screen()._picked])
	print("ST ", " ".join(parts))
