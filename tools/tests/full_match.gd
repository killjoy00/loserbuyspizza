extends "res://tools/tests/test_case.gd"
## Whole matches through the real screens: loser picks, surprise rules, standings, tiebreakers, the finale and a rematch.
## Arguments: players, rounds, 1 for tiebreakers on. With no arguments, checks people leaving during a tiebreaker.


func run(args: PackedStringArray) -> void:
	seed(20261230)
	await open_main()
	SessionManager.reset_seats()
	if args.is_empty():
		await _leave_during_tiebreaker()
		return
	SessionManager.house_rule_setting = HouseRules.SURPRISE
	SessionManager.rounds_per_match = int(args[1])
	SessionManager.sudden_death_tiebreaker = args[2] == "1"
	for i in int(args[0]):
		SessionManager.add_bot_seat()
	SessionManager.start_new_match()
	SessionManager.prepare_next_match_round()
	await go_to("gameplay")
	for match_number in 2:
		if not await _play_match():
			return
		check(click_button("REMATCH"), "no REMATCH button")
		await wait_frames(30)
		check(SessionManager.current_round_number == 1 and SessionManager.history.is_empty(), "the rematch did not start over")


func _play_match() -> bool:
	var played: int = 0
	while current_screen() != "finale":
		var meta := SessionManager.current_minigame
		var players: int = SessionManager.get_active_round_seats().size()
		check(meta.supports_player_count(players), "#%d was dealt to %d players" % [meta.catalog_idx, players])
		played += 1
		if not check(await _wait_until_not("gameplay", 60 * 130) and current_screen() == "standings", "#%d never reached the standings" % meta.catalog_idx):
			return false
		await wait_frames(100)
		if not check(click_button("SETTLE") or click_button("NEXT ROUND") or click_button("TIEBREAKER"), "no way on from the standings"):
			return false
		await wait_frames(30)
		if not check(await _wait_until_not("round_pick", 60 * 20), "the pick screen never moved on"):
			return false
		await wait_frames(5)
	check(SessionManager.history.size() == played, "%d rounds played, %d on the bill" % [played, SessionManager.history.size()])
	check(not SessionManager.sudden_death_tiebreaker or SessionManager.get_tied_last_place_seats().is_empty(), "still tied for last at the finale")
	await wait_frames(60)
	return true


func _wait_until_not(screen: String, max_frames: int) -> bool:
	for i in max_frames:
		if current_screen() != screen:
			return true
		await wait_frames(1)
	return false


func _leave_during_tiebreaker() -> void:
	SessionManager.instructions_wait = 0
	SessionManager.rounds_per_match = 3
	InputRouter.set_physics_process(false)
	for i in 4:
		SessionManager.add_bot_seat()
		SessionManager.seats[i].is_bot = false
		InputRouter.assign_device_to_seat(i, i)
	SessionManager.start_new_match()
	SessionManager.current_round_number = 3
	SessionManager.seats[0].total_score = 9
	SessionManager.seats[3].total_score = 9
	SessionManager.current_last_place_seat = 2
	SessionManager.history.append({"title": "X", "points": {0: 4, 1: 1, 2: 1, 3: 3}, "loser": 2, "picked_by": -1, "tiebreaker": false})
	check(not SessionManager.is_match_over() and SessionManager.tiebreaker_seats == [1, 2], "P2 and P3 should be tied for last")
	SessionManager.prepare_next_match_round()
	await go_to("gameplay")
	await wait_frames(60 * 7)
	var game: MinigameBase = find_children("*", "MinigameBase", true, false)[0]
	check(game.is_running and game.scores.size() == 2, "the tiebreaker should be running with two players")
	SessionManager.leave_match(3)
	await wait_frames(3)
	check(is_instance_valid(game) and game.is_running, "a spectator leaving should not end the tiebreaker")
	SessionManager.leave_match(2)
	await wait_frames(90)
	check(current_screen() == "standings" and SessionManager.current_last_place_seat == 1, "one of the two left, so the other should have the bill")
	check(SessionManager.is_match_over(), "the match should be over")
	SessionManager.leave_match(1)
	await wait_frames(40)
	check(current_screen() == "title", "with one player left it should go to the title")
