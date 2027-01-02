extends "res://tools/tests/test_case.gd"
## Targeted regression tests for core loop, scoring, session state, trivia, maze, input, and signal hygiene.


func run(_args: PackedStringArray) -> void:
	await open_main()
	_check_round_result_scoring()
	_check_session_invariants()
	_check_trivia_bank()
	_check_grid_maze()
	_check_input_router()
	await _check_standings_signal_hygiene()


func _check_round_result_scoring() -> void:
	check(RoundResult.ordinal(0) == "1ST" and RoundResult.ordinal(-3) == "1ST", "ordinal(<=0) should clamp safely")

	# Fixed Teams forfeit: only team 0 left -> 3 pts, NOT 2-pt tie
	var ft := RoundResult.from_raw_scores(null, {0: 10, 2: 5}, {0: 0, 2: 0}, true, "Fixed Teams")
	check(ft.match_points.get(0, 0) == 3 and ft.match_points.get(2, 0) == 3, "Fixed Teams forfeit should award 3 pts, got %s" % [ft.match_points])

	# Duel forfeit: 1 survivor -> 3 pts
	var duel := RoundResult.from_raw_scores(null, {1: 4}, {}, true, "Duel")
	check(duel.match_points.get(1, 0) == 3, "Duel forfeit should award 3 pts, got %s" % [duel.match_points])

	# Fixed 1vRest: solo forfeit win (4 pts), hunter forfeit win (4 top / 3 rest), and approximate float tie -> 2 pts each
	var solo_only := RoundResult.from_raw_scores(null, {0: 5}, {0: 0}, true, "Fixed 1vRest")
	check(solo_only.match_points.get(0, 0) == 4, "Fixed 1vRest solo forfeit should award 4 pts, got %s" % [solo_only.match_points])
	var rest_only := RoundResult.from_raw_scores(null, {1: 8, 2: 5}, {1: 1, 2: 1}, true, "Fixed 1vRest")
	check(rest_only.match_points.get(1, 0) == 4 and rest_only.match_points.get(2, 0) == 3, "Fixed 1vRest hunter forfeit should award 4/3 pts, got %s" % [rest_only.match_points])
	var approx_tie := RoundResult.from_raw_scores(null, {0: 10.0, 1: 10.0 + 1e-7, 2: 10.0}, {0: 0, 1: 1, 2: 1}, true, "Fixed 1vRest")
	check(approx_tie.match_points.get(0, 0) == 2 and approx_tie.match_points.get(1, 0) == 2, "Fixed 1vRest approx tie should award 2 pts each, got %s" % [approx_tie.match_points])


func _check_session_invariants() -> void:
	# 2 bots & 0 humans must NOT count as ready to start lobby
	SessionManager.reset_seats()
	SessionManager.add_bot_seat()
	SessionManager.add_bot_seat()
	check(not SessionManager.are_all_claimed_ready(), "are_all_claimed_ready() should require at least 1 human")

	# start_practice() must preserve existing lobby seats including bots
	SessionManager.reset_seats()
	SessionManager.claim_seat_for_device(InputRouter.DEVICE_KB_1)
	SessionManager.add_bot_seat()
	var seat_count_before: int = SessionManager.get_claimed_seats().size()
	var meta := MinigameRegistry.get_by_idx(1)
	InputRouter.last_confirm_device = InputRouter.DEVICE_KB_1
	SessionManager.start_practice(meta)
	check(SessionManager.get_claimed_seats().size() == seat_count_before and bool(SessionManager.seats[1]["is_bot"]), "start_practice() mutated lobby seats")
	check(SessionManager.is_practice and SessionManager.get_active_round_seats().size() == 4, "practice round seats mismatch")

	# start_single_minigame() must reset picked_by and not pollute seats when headcount exceeds max
	SessionManager.picked_by = 0
	var ok: bool = SessionManager.start_single_minigame(meta)
	check(ok and SessionManager.picked_by == -1 and not SessionManager.is_practice, "start_single_minigame() did not clear picked_by/is_practice")


func _check_trivia_bank() -> void:
	var r1 := RandomNumberGenerator.new()
	r1.seed = 4242
	var a1: Array[Dictionary] = TriviaBank.draw_questions(3, r1, 4242, 90, 34)
	var r2 := RandomNumberGenerator.new()
	r2.seed = 9999
	var _b: Array[Dictionary] = TriviaBank.draw_questions(3, r2, 9999, 90, 34)
	var r3 := RandomNumberGenerator.new()
	r3.seed = 4242
	var a2: Array[Dictionary] = TriviaBank.draw_questions(3, r3, 4242, 90, 34)
	check(a1.size() == 3 and a1 == a2, "TriviaBank non-consecutive seed replay A->B->A was not deterministic")

	var saw_hard: bool = false
	for s in range(100, 140):
		var rr := RandomNumberGenerator.new()
		rr.seed = s
		var qs: Array[Dictionary] = TriviaBank.draw_questions(3, rr, s, 90, 34)
		if qs.size() == 3 and str(qs[2].get("difficulty", "")) == "Hard":
			saw_hard = true
			break
	check(saw_hard, "TriviaBank never drew a Hard question for Q3")


func _check_grid_maze() -> void:
	var maze := GridMaze.new()
	maze.configure([
		"#####",
		"#..#",
		"#...#",
		"#####",
	], 40.0, Vector2.ZERO)
	check(maze.is_wall(Vector2i(4, 1)), "Ragged short row trailing column should be a wall")
	var snapped: Vector2i = maze.nearest_open_tile(Vector2i(0, 0))
	check(not maze.is_wall(snapped), "nearest_open_tile() returned a wall: %s" % [snapped])
	var step: Vector2i = maze.bfs_next_step(Vector2i(1, 1), Vector2i(0, 0))
	check(not maze.is_wall(step), "bfs_next_step() toward a wall target should stay on open tile")


func _check_input_router() -> void:
	InputRouter.clear_all_assignments()
	check(InputRouter._identity_by_seat.is_empty(), "clear_all_assignments() left _identity_by_seat non-empty")
	InputRouter.assign_device_to_seat(0, 0)
	InputRouter.ignore_held_buttons()
	check(not InputRouter.is_just_pressed(0, "confirm"), "ignore_held_buttons() left confirm just_pressed")
	InputRouter.clear_all_assignments()


func _check_standings_signal_hygiene() -> void:
	# Visiting StandingsScreen after Round 1 must NOT leak seat_left into Round 2.
	SessionManager.reset_seats()
	SessionManager.instructions_wait = SessionManager.Wait.NOBODY
	SessionManager.rounds_per_match = 3
	SessionManager.loser_picks = false
	InputRouter.set_physics_process(false)
	for i in 4:
		SessionManager.add_bot_seat()
		SessionManager.seats[i]["is_bot"] = i >= 2
		if not bool(SessionManager.seats[i]["is_bot"]):
			InputRouter.assign_device_to_seat(i, i)
	SessionManager.start_new_match()
	SessionManager.prepare_next_match_round()
	await go_to("gameplay")
	await wait_frames(5)
	# Record Round 1 finish -> visit StandingsScreen
	var r1 := RoundResult.from_raw_scores(SessionManager.current_minigame, {0: 5, 1: 4, 2: 3, 3: 2}, {}, true, "Individual")
	SessionManager.record_round_result(r1)
	await go_to("standings")
	await wait_frames(15)
	# Advance to Round 2
	SessionManager.prepare_next_match_round()
	await go_to("gameplay")
	await wait_frames(60 * 6)
	# Now seat 0 (human) leaves while 3 seats (including human seat 1) remain -> must stay in gameplay!
	SessionManager.leave_match(0)
	await wait_frames(30)
	check(current_screen() == "gameplay", "StandingsScreen leaked seat_left signal and hijacked Round 2 into %s" % current_screen())
	InputRouter.clear_all_assignments()
