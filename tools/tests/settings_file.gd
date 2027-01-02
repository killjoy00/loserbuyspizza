extends "res://tools/tests/test_case.gd"
## Settings survive a save and a load, and a damaged settings file never breaks the game. run.sh gives this its own home folder.

const DAMAGED: Array[String] = [
	'[match]\nexcluded_games="junk"\nrounds="x"\nloser_picks=[1]\nbot_level=7\ninstructions_wait={}\nhouse_rule=3\n[accessibility]\nreduced_motion="nope"\npattern_markers=42\n[system]\nrumble=false\n',
	'[match]\nexcluded_games=[7, "a", 62.5, null, 999, 98]\nrounds=7\n[system]\nrumble=false\n',
	'garbage {{{',
]


func run(_args: PackedStringArray) -> void:
	for text in DAMAGED:
		_set_defaults()
		var file := FileAccess.open(SessionManager.SETTINGS_PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		SessionManager.load_settings()
		check(SessionManager.rounds_per_match in [5, 7], "rounds: %s" % SessionManager.rounds_per_match)
		check(SessionManager.bot_level == "normal" and SessionManager.loser_picks and SessionManager.house_rule_setting == "", "a damaged value replaced a default")
		check(not SessionManager.reduced_motion and not SessionManager.pattern_markers, "damaged accessibility values should keep false defaults")
		check(SessionManager.excluded_games.all(func(idx: int) -> bool: return MinigameRegistry.get_by_idx(idx) != null), "excluded games: %s" % [SessionManager.excluded_games])
		check(not SessionManager.excluded_games.has(999), "invalid catalog ID 999 should be filtered out")
		check(InputRouter.rumble_enabled == text.begins_with("garbage"), "a good value after a damaged one was not read")
	_set_defaults()
	SessionManager.excluded_games.assign([5, 98, 3])
	SessionManager.loser_picks = false
	SessionManager.rounds_per_match = 10
	SessionManager.sudden_death_tiebreaker = false
	SessionManager.include_stubs = true
	SessionManager.instructions_wait = SessionManager.Wait.ONE_PLAYER
	SessionManager.house_rule_setting = "double_speed"
	SessionManager.bot_level = "hard"
	SessionManager.reduced_motion = true
	SessionManager.pattern_markers = true
	InputRouter.rumble_enabled = false
	SessionManager.save_settings()
	_set_defaults()
	SessionManager.load_settings()
	check(SessionManager.excluded_games == [5, 98, 3] and not SessionManager.loser_picks and SessionManager.rounds_per_match == 10, "core match settings did not survive a save and a load")
	check(not SessionManager.sudden_death_tiebreaker and SessionManager.include_stubs and SessionManager.instructions_wait == SessionManager.Wait.ONE_PLAYER, "extra match settings did not survive a save and a load")
	check(SessionManager.house_rule_setting == "double_speed" and SessionManager.bot_level == "hard", "house rule or bot level did not survive a save and a load")
	check(SessionManager.reduced_motion and SessionManager.pattern_markers and not InputRouter.rumble_enabled, "accessibility or rumble settings did not survive a save and a load")


func _set_defaults() -> void:
	SessionManager.rounds_per_match = 5
	SessionManager.excluded_games.clear()
	SessionManager.loser_picks = true
	SessionManager.sudden_death_tiebreaker = true
	SessionManager.include_stubs = false
	SessionManager.instructions_wait = SessionManager.Wait.EVERYONE
	SessionManager.bot_level = "normal"
	SessionManager.house_rule_setting = ""
	SessionManager.reduced_motion = false
	SessionManager.pattern_markers = false
	InputRouter.rumble_enabled = true
