extends Node
## Headless all-bot round of every built game at min and max headcount, then one where two players leave partway.
## Team games also play a few short-handed rounds, to check that the team ahead on screen gets the points.
## godot --headless --path . res://tools/smoke/smoke.tscn

const DT: float = 1.0 / 60.0
const SEED: int = 20261230
const LEAVE_AFTER: float = 4.0
const SHORT_HANDED_ROUNDS: int = 16

var _shown_winner: int = -1 # team the last game's screen had ahead; -1 for none


func _ready() -> void:
	var failures: int = 0
	for meta in MinigameRegistry.get_all():
		if meta.status == "planned":
			continue
		for count: int in [meta.player_counts.min(), meta.player_counts.max()]:
			var a := _play(meta, count)
			var b := _play(meta, count)
			var why: String = ""
			if a.is_empty():
				why = "did not load or never finished"
			elif a.size() != count:
				why = "%d of %d seats ranked" % [a.size(), count]
			elif a != b:
				why = "same seed gave %s then %s" % [a, b]
			failures += int(why != "")
			print("%s #%d %s %dp %s" % ["FAIL" if why else "ok  ", meta.catalog_idx, meta.title, count, why if why else str(a)])
		var most: int = meta.player_counts.max()
		if most >= 3:
			var leavers: Array = [0, most - 1] if most >= 4 else [0]
			var ranked := _play(meta, most, leavers)
			var left_ok: bool = ranked.size() == most - leavers.size() and leavers.all(func(s: int) -> bool: return not ranked.has(s))
			failures += int(not left_ok)
			print("%s #%d %s %dp, %s leave: %s" % ["ok  " if left_ok else "FAIL", meta.catalog_idx, meta.title, most, leavers, ranked])
		var team_count: int = 6 if meta.supports_player_count(6) else (8 if meta.supports_player_count(8) else 4)
		if meta.supports_player_count(team_count) and meta.scoring_for(team_count) == "Fixed Teams":
			var wrong: int = 0
			for i in SHORT_HANDED_ROUNDS:
				var points := _play(meta, team_count, [0], LEAVE_AFTER if i % 2 else meta.duration_sec * 0.5, SEED + i)
				if _shown_winner != -1:
					wrong += int(points.keys().any(func(s: int) -> bool: return (points[s] == 3) != (s % 2 == _shown_winner)))
			failures += int(wrong > 0)
			print("%s #%d %s %dp, P1 leaves: wrong team won %d of %d" % ["FAIL" if wrong else "ok  ", meta.catalog_idx, meta.title, team_count, wrong, SHORT_HANDED_ROUNDS])
	get_tree().quit(1 if failures else 0)


## leavers go after leave_after seconds. That round also has slow bots and a house rule, to cover both.
func _play(meta: MinigameMeta, count: int, leavers: Array = [], leave_after: float = LEAVE_AFTER, round_seed: int = SEED) -> Dictionary:
	var packed := load(meta.scene_path) as PackedScene
	var game: MinigameBase = (packed.instantiate() if packed else null) as MinigameBase
	if game == null:
		return {}
	add_child(game)
	game.set_physics_process(false)
	var seats: Array[Dictionary] = []
	for i in count:
		seats.append({"seat_index": i, "character_id": Palette.get_all_characters()[i].id, "is_bot": true})
	var out: Dictionary = {}
	game.round_finished.connect(func(r: RoundResult) -> void: out.merge(r.match_points))
	if not leavers.is_empty():
		game.bot_level = "easy"
		game.house_rule = HouseRules.for_round("double_speed", meta)
	game.setup_round(meta, seats, round_seed)
	game.start_round()
	for i in int((meta.duration_sec + 15) / DT):
		if not game.is_running:
			break
		game._physics_process(DT)
		if not leavers.is_empty() and game.time_remaining < meta.duration_sec - leave_after:
			for seat_index: int in leavers:
				game.remove_seat(seat_index)
			leavers = []
	_shown_winner = _team_ahead_on_screen(game)
	game.free()
	return out


func _team_ahead_on_screen(game: MinigameBase) -> int:
	var totals: Variant = game.get(&"_team_scores")
	if totals is Dictionary:
		return -1 if totals[0] == totals[1] else int(totals[1] > totals[0])
	var winner: Variant = game.get(&"_winner_team")
	return winner if winner is int else -1
