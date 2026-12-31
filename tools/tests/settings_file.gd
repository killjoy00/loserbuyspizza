extends "res://tools/tests/test_case.gd"
## Settings survive a save and a load, and a damaged settings file never breaks the game. run.sh gives this its own home folder.

const DAMAGED: Array[String] = [
	'[match]\nexcluded_games="junk"\nrounds="x"\nloser_picks=[1]\nbot_level=7\ninstructions_wait={}\nhouse_rule=3\n[system]\nrumble=false\n',
	'[match]\nexcluded_games=[7, "a", 62.5, null, 98]\nrounds=7\n[system]\nrumble=false\n',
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
		check(SessionManager.excluded_games.all(func(idx: int) -> bool: return MinigameRegistry.get_by_idx(idx) != null), "excluded games: %s" % [SessionManager.excluded_games])
		check(InputRouter.rumble_enabled == text.begins_with("garbage"), "a good value after a damaged one was not read")
	_set_defaults()
	SessionManager.excluded_games.assign([5, 98, 3])
	SessionManager.loser_picks = false
	SessionManager.rounds_per_match = 10
	SessionManager.save_settings()
	_set_defaults()
	SessionManager.load_settings()
	check(SessionManager.excluded_games == [5, 98, 3] and not SessionManager.loser_picks and SessionManager.rounds_per_match == 10, "settings did not survive a save and a load")


func _set_defaults() -> void:
	SessionManager.rounds_per_match = 5
	SessionManager.excluded_games.clear()
	SessionManager.loser_picks = true
	SessionManager.bot_level = "normal"
	SessionManager.house_rule_setting = ""
	InputRouter.rumble_enabled = true
