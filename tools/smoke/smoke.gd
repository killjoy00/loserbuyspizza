extends Node
## Headless all-bot round of every built game at min and max headcount.
## godot --headless --path . res://tools/smoke/smoke.tscn

const DT: float = 1.0 / 60.0
const SEED: int = 20261230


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
	get_tree().quit(1 if failures else 0)


func _play(meta: MinigameMeta, count: int) -> Dictionary:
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
	game.setup_round(meta, seats, SEED)
	game.start_round()
	for i in int((meta.duration_sec + 15) / DT):
		if not game.is_running:
			break
		game._physics_process(DT)
	game.free()
	return out
