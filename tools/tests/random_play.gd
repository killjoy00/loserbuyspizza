extends "res://tools/tests/test_case.gd"
## One game at every headcount, with button mashing and with a pad that drops out. Every other headcount also gets
## a round of bots, and the rest a round where nobody touches anything.
## Every round must end on time with everyone ranked, nobody lost off screen, and the score on screen must agree with the result.

const MAX_LATE: float = 14.0 # sudden death and win banners run past the clock
const MAX_OFF_SCREEN: float = 3.0
const SCREEN := Rect2(-20, -20, 1960, 1120)


func run(args: PackedStringArray) -> void:
	var meta := MinigameRegistry.get_by_idx(int(args[0]))
	for i in meta.player_counts.size():
		var count: int = meta.player_counts[i]
		for mode: String in ["mash", "pad drops", "bots" if i % 2 else "idle"]:
			_play(meta, count, mode, i)


func _play(meta: MinigameMeta, count: int, mode: String, idx: int) -> void:
	var what: String = "%dp, %s" % [count, mode]
	rng.seed = hash([meta.catalog_idx, what])
	var humans: Array = range(count).filter(func(i: int) -> bool: return mode in ["mash", "idle"] or (mode == "pad drops" and i % 2 == 0))
	var points: Dictionary = {}
	var shown: Dictionary = {}
	var game := open_round(meta, range(count).map(func(i: int) -> bool: return not humans.has(i)), count, points, RULES[idx % 4], BOT_LEVELS[idx % 3])
	game.score_changed.connect(func(seat: int, score: int) -> void: shown[seat] = score)
	game.start_round()
	var ticks: int = 0
	var off_screen: Dictionary = {} # rig -> seconds
	var bad_position: bool = false
	while game.is_running and ticks < ticks_in(meta):
		if mode != "idle":
			mash(humans)
		if mode == "pad drops" and ticks == 600:
			InputRouter._on_joy_connection_changed(0, false)
		if mode == "pad drops" and ticks == 1200:
			InputRouter._bind(0, 0)
		game._physics_process(DT)
		ticks += 1
		if ticks % 10 == 0:
			for rig: Node2D in game.find_children("*", "CharacterRig", true, false):
				bad_position = bad_position or not rig.global_position.is_finite()
				if rig.is_visible_in_tree() and not SCREEN.has_point(rig.global_position):
					off_screen[rig] = off_screen.get(rig, 0.0) + 10 * DT
	check(not game.is_running and ticks * DT < meta.duration_sec + MAX_LATE, "%s: still running after %.0f s" % [what, ticks * DT])
	check(seat_list(points) == range(count), "%s: ranked %s" % [what, points])
	check(not bad_position, "%s: a character's position is not a number" % what)
	if mode != "idle":
		check(off_screen.values().all(func(sec: float) -> bool: return sec < MAX_OFF_SCREEN), "%s: a character spent %s s off screen" % [what, off_screen.values().max()])
	if mode != "idle" and not meta.scoring_for(count).contains("Team"): # there the team's total decides, see smoke.gd
		for a: int in points:
			for b: int in points:
				check(shown.get(a, 0) <= shown.get(b, 0) or points[a] >= points[b], "%s: P%d shows %s but ranks below P%d with %s" % [what, a + 1, shown.get(a, 0), b + 1, shown.get(b, 0)])
	game.free()
