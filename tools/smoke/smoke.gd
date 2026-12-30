extends Node
## Headless all-bot round of every built game at min and max headcount, then one where two players leave partway.
## godot --headless --path . res://tools/smoke/smoke.tscn

const DT: float = 1.0 / 60.0
const SEED: int = 20261230
const LEAVE_AFTER: float = 4.0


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
		var ranked := _play(meta, most, [0, most - 1])
		var left_ok: bool = ranked.size() == most - 2 and not ranked.has(0) and not ranked.has(most - 1)
		failures += int(not left_ok)
		print("%s #%d %s %dp, P1 and P%d leave: %s" % ["ok  " if left_ok else "FAIL", meta.catalog_idx, meta.title, most, most, ranked])
	get_tree().quit(1 if failures else 0)


## leavers go after a few seconds. That round also has slow bots and a house rule, to cover both.
func _play(meta: MinigameMeta, count: int, leavers: Array = []) -> Dictionary:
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
	game.setup_round(meta, seats, SEED)
	game.start_round()
	for i in int((meta.duration_sec + 15) / DT):
		if not game.is_running:
			break
		game._physics_process(DT)
		if not leavers.is_empty() and game.time_remaining < meta.duration_sec - LEAVE_AFTER:
			for seat_index: int in leavers:
				game.remove_seat(seat_index)
			leavers = []
	game.free()
	return out
