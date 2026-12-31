extends "res://tools/tests/test_case.gd"
## Which game comes next: no repeats until every game that fits has been played, three different cards for the loser,
## nothing the settings switched off, and house rules only where they make sense.

const NEVER_IN_THE_MIX: Array[int] = [1, 3, 4, 5, 6, 7, 8, 9, 12, 58, 59]


func run(_args: PackedStringArray) -> void:
	seed(20261230)
	SessionManager.house_rule_setting = HouseRules.SURPRISE
	for loser_picks: bool in [true, false]:
		SessionManager.loser_picks = loser_picks
		for players in range(2, 9):
			_draw_every_game(players)
	SessionManager.excluded_games.assign(NEVER_IN_THE_MIX)
	for i in 60:
		SessionManager.tiebreaker_active = i % 3 == 0
		SessionManager.tiebreaker_seats.assign([0, 1])
		var meta := SessionManager.prepare_next_match_round()
		check(not NEVER_IN_THE_MIX.has(meta.catalog_idx), "#%d is switched off but was dealt" % meta.catalog_idx)


func _draw_every_game(players: int) -> void:
	SessionManager.reset_seats()
	SessionManager.played_indices.clear()
	for i in players:
		SessionManager.add_bot_seat()
	var pool: int = MinigameRegistry.filter_games(players, "", "", "", "", true).size()
	var loser_picks_from_three: bool = SessionManager.loser_picks and pool > 3 # with under three unplayed games left, a card has to repeat
	var played: Array[int] = []
	var last_rule: String = ""
	for i in pool * 3:
		if i % 5 == 0:
			SessionManager.start_new_match()
		SessionManager.current_last_place_seat = 0 if i % 5 else -1
		var choices := SessionManager.get_loser_choices()
		if loser_picks_from_three and i % 5:
			var different: Dictionary = {}
			for choice in choices:
				different[choice.catalog_idx] = true
			check(different.size() == 3, "%dp: the loser was offered %d different games" % [players, different.size()])
		var meta := SessionManager.prepare_next_match_round(choices.pick_random() if choices.size() else null)
		if i < pool - (2 if loser_picks_from_three else 0):
			check(not played.has(meta.catalog_idx), "%dp: #%d came up again after %d of %d games" % [players, meta.catalog_idx, i, pool])
		played.append(meta.catalog_idx)
		var rule: String = SessionManager.current_rule
		if HouseRules.is_reading_game(meta):
			check(rule == "" or rule == "broken_clock", "%s on a reading game" % rule)
		else:
			check(rule != last_rule, "%s twice in a row" % rule)
		last_rule = rule
