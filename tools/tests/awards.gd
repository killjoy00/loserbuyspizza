extends "res://tools/tests/test_case.gd"
## Thousands of matches on made-up results, with ties, tiebreakers and people leaving.
## Every award caption and every line of the bill is checked against this test's own notes.

const MATCHES: int = 3000

var _notes: Array[Dictionary] = [] # per round: points, is_tiebreaker, picked_by, holders (everyone who had the bill after it)


func run(_args: PackedStringArray) -> void:
	rng.seed = 20261230
	seed(rng.seed)
	for i in MATCHES:
		_play_match()
		var ranked := SessionManager.get_ranked_seats()
		var tied := SessionManager.get_tied_last_place_seats()
		var loser_count: int = maxi(1, tied.size())
		_check_awards(ranked.slice(0, ranked.size() - loser_count))
		if loser_count == 1:
			_check_bill(ranked[-1])


func _play_match() -> void:
	SessionManager.reset_seats()
	for i in rng.randi_range(2, 8):
		SessionManager.add_bot_seat()
	SessionManager.rounds_per_match = [1, 3, 5, 7, 10][rng.randi() % 5]
	SessionManager.sudden_death_tiebreaker = rng.randf() < 0.8
	SessionManager.start_new_match()
	_notes.clear()
	for i in 40:
		var is_tiebreaker: bool = SessionManager.tiebreaker_active
		var choices := SessionManager.get_loser_choices()
		var picks: bool = not choices.is_empty() and rng.randf() < 0.7
		var picked_by: int = SessionManager.current_last_place_seat if picks else -1
		SessionManager.prepare_next_match_round(choices[0] if picks else null)
		if not is_tiebreaker:
			_maybe_someone_leaves()
		var raw: Dictionary = {}
		var stats: Dictionary = {}
		for seat in SessionManager.get_active_round_seats():
			var seconds: float = rng.randf_range(0.0, 40.0)
			raw[int(seat.seat_index)] = rng.randi_range(0, 6)
			stats[int(seat.seat_index)] = {"presses": rng.randi_range(0, 60), "moving": seconds * rng.randf(), "time": seconds}
		var result := RoundResult.from_raw_scores(null, raw)
		SessionManager.record_round_result(result, stats)
		_notes.append({"points": result.match_points.duplicate(), "is_tiebreaker": is_tiebreaker, "picked_by": picked_by, "holders": [SessionManager.current_last_place_seat]})
		var is_over: bool = SessionManager.is_match_over()
		_maybe_someone_leaves()
		if is_over or SessionManager.is_match_over():
			return


func _maybe_someone_leaves() -> void:
	var seats := SessionManager.get_claimed_seats()
	if seats.size() < 3 or rng.randf() > 0.08:
		return
	var leaver: int = seats[rng.randi() % seats.size()].seat_index
	var had_the_bill: bool = SessionManager.current_last_place_seat == leaver
	SessionManager.leave_match(leaver)
	if had_the_bill and not _notes.is_empty():
		_notes[-1].holders.append(SessionManager.current_last_place_seat)


func _place(points: Dictionary, seat: int) -> int:
	return 1 + points.values().filter(func(p: int) -> bool: return p > points[seat]).size()


func _rounds_holding(seat: int) -> int:
	return _notes.filter(func(n: Dictionary) -> bool: return n.holders.has(seat)).size()


func _check_awards(winners: Array[Dictionary]) -> void:
	var awards := Awards.give(winners, SessionManager.history, SessionManager.seat_stats)
	var titles: Array = []
	for winner in winners:
		var seat: int = winner.seat_index
		var title: String = awards[seat][0]
		var caption: String = awards[seat][1]
		check(not titles.has(title), "%s given twice" % title)
		titles.append(title)
		var held: int = _rounds_holding(seat)
		var played: Array = _notes.filter(func(n: Dictionary) -> bool: return n.points.has(seat))
		var places: Array = played.filter(func(n: Dictionary) -> bool: return not n.is_tiebreaker).map(func(n: Dictionary) -> int: return _place(n.points, seat))
		match title:
			"CLEAN HANDS":
				check(held == 0, "%s, but held it %d times" % [caption, held])
			"ESCAPE ARTIST":
				check(caption == "HELD THE BILL %s, PAID NOTHING" % ("ONCE" if held == 1 else "%d TIMES" % held), "%s, but held it %d times" % [caption, held])
			"ROUND HOG":
				check(caption == "CAME FIRST IN %d ROUNDS" % places.count(1), "%s, but places were %s" % [caption, places])
			"PEAKED EARLY":
				check(places.slice(1).all(func(p: int) -> bool: return p > places[0]), "%s, but places were %s" % [caption, places])
			"LATE BLOOMER":
				check(places.slice(0, -1).all(func(p: int) -> bool: return p > places[-1]), "%s, but places were %s" % [caption, places])
			"MIDDLE CHILD":
				check(played.all(func(n: Dictionary) -> bool: return _place(n.points, seat) > 1 and n.points[seat] > n.points.values().min()), "%s, but places were %s" % [caption, places])


func _check_bill(loser: Dictionary) -> void:
	var seat: int = loser.seat_index
	var bill := ItemizedBill.new(loser, SessionManager.history, SessionManager.seat_stats)
	var lines: Array = bill._lines.slice(2).filter(func(line: Array) -> bool: return not line.is_empty())
	var played: Array = _notes.filter(func(n: Dictionary) -> bool: return n.points.has(seat))
	for i in played.size():
		check(lines[i][1] == RoundResult.ordinal(_place(played[i].points, seat)), "bill says %s, notes say %s" % [lines[i], played[i]])
		check(lines[i][0].ends_with(" *") == (played[i].picked_by == seat), "bill says %s, but P%d picked it" % [lines[i], played[i].picked_by + 1])
	for line: Array in lines:
		if line[0] == "ROUNDS HOLDING THIS":
			check(int(line[1]) == _rounds_holding(seat), "bill says held %s times, notes say %d" % [line[1], _rounds_holding(seat)])
	bill.free()
