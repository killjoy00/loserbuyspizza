extends "res://tools/tests/test_case.gd"
## One game where people leave at random moments, and one where they leave while the instructions are up.
## The round must finish with exactly the people who stayed.

const ROUNDS_PER_COUNT: int = 4
const SPECIAL_ROLES: Array[StringName] = [&"_thief_seat", &"_row_holder", &"_hunter_seat", &"_potato_holder"] # leaving is hardest for whoever has one


func run(args: PackedStringArray) -> void:
	var meta := MinigameRegistry.get_by_idx(int(args[0]))
	rng.seed = meta.catalog_idx
	for count: int in meta.player_counts:
		if count > 2:
			for i in ROUNDS_PER_COUNT:
				await _leave_midway(meta, count, i)
	for staying: int in [2, 3]:
		_leave_before_start(meta, meta.player_counts.max(), staying)


func _leave_midway(meta: MinigameMeta, count: int, round_index: int) -> void:
	var what: String = "%dp round %d" % [count, round_index]
	var are_bots: Array = range(count).map(func(i: int) -> bool: return round_index % 2 == 0 or i % 2 == 1)
	var points: Dictionary = {}
	var game := open_round(meta, are_bots, round_index + 1, points, RULES[round_index % 4], BOT_LEVELS[round_index % 3])
	game.start_round()
	var staying: Array = range(count)
	var leave_on: Array = []
	for i in rng.randi_range(1, count - 2):
		leave_on.append(rng.randi_range(5, int(meta.duration_sec * 0.9 / DT)))
	for tick in ticks_in(meta):
		if not game.is_running:
			break
		mash(staying.filter(func(seat: int) -> bool: return not are_bots[seat]))
		if leave_on.has(tick) and staying.size() > 2:
			var leaver: int = _choose_leaver(game, staying)
			staying.erase(leaver)
			InputRouter.unassign_seat(leaver)
			game.remove_seat(leaver)
			await wait_frames(2)
			check(game.find_children("*", "CharacterRig", true, false).all(func(rig: CharacterRig) -> bool: return rig.seat_index != leaver), "%s: P%d left but is still drawn" % [what, leaver + 1])
		game._physics_process(DT)
	check(not game.is_running, "%s: never finished" % what)
	check(seat_list(points) == staying, "%s: %s stayed but %s were ranked" % [what, staying, seat_list(points)])
	game.free()


func _choose_leaver(game: MinigameBase, staying: Array) -> int:
	for role in SPECIAL_ROLES:
		var holder: Variant = game.get(role)
		if holder != null and staying.has(holder) and rng.randf() < 0.6:
			return holder
	return staying[rng.randi() % staying.size()]


func _leave_before_start(meta: MinigameMeta, count: int, stay: int) -> void:
	var points: Dictionary = {}
	var game := open_round(meta, range(count).map(func(_i: int) -> bool: return true), stay, points)
	var staying: Array = range(count)
	while staying.size() > stay:
		var leaver: int = staying.pop_at(rng.randi() % staying.size())
		game.remove_seat(leaver)
	game.start_round()
	for tick in ticks_in(meta):
		if game.is_running:
			game._physics_process(DT)
	check(seat_list(points) == staying, "%d of %d left before the start: %s stayed but %s were ranked" % [count - stay, count, staying, seat_list(points)])
	game.free()
