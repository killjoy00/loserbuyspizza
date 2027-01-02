extends Node
## Loads and queries every catalog minigame from data/minigames.json.

const MANIFEST_PATH: String = "res://data/minigames.json"
const TIE_PRONE_GENRES: Array[String] = ["Trivia", "Bluff"] # equal answers would tie the tiebreaker again
const STUB_SCENE_PATH: String = "res://minigames/_sandbox/stub_round.tscn"

var _all: Array[MinigameMeta] = []
var _by_idx: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	reload_catalog()


func reload_catalog() -> void:
	_all.clear()
	_by_idx.clear()
	if not FileAccess.file_exists(MANIFEST_PATH):
		push_error("Missing minigames manifest at %s" % MANIFEST_PATH)
		return
	var raw: String = FileAccess.get_file_as_string(MANIFEST_PATH)
	var parsed = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid JSON in %s" % MANIFEST_PATH)
		return
	for item in parsed.get("minigames", []):
		if typeof(item) == TYPE_DICTIONARY:
			var meta := MinigameMeta.from_dict(item)
			_all.append(meta)
			_by_idx[meta.catalog_idx] = meta
			for alias_idx in meta.aliases:
				_by_idx[alias_idx] = meta


func get_all() -> Array[MinigameMeta]:
	return _all


func get_total_count() -> int:
	return _all.size()


func get_by_idx(idx: int) -> MinigameMeta:
	return _by_idx.get(idx)


func get_genres() -> Array[String]:
	var seen: Dictionary = {}
	for m in _all:
		seen[m.genre] = true
	var out: Array[String] = []
	for k in seen.keys():
		out.append(str(k))
	out.sort()
	return out


func get_formats() -> Array[String]:
	var seen: Dictionary = {}
	for m in _all:
		seen[m.format] = true
	var out: Array[String] = []
	for k in seen.keys():
		out.append(str(k))
	out.sort()
	return out


func filter_games(
	player_count: int = 0,
	genre: String = "",
	fmt: String = "",
	tier: String = "",
	search: String = "",
	only_implemented: bool = false
) -> Array[MinigameMeta]:
	var q: String = search.strip_edges().to_lower()
	var results: Array[MinigameMeta] = []
	for m in _all:
		if player_count > 0 and not m.supports_player_count(player_count):
			continue
		if not genre.is_empty() and m.genre != genre:
			continue
		if not fmt.is_empty() and (m.format_for(player_count) if player_count > 0 else m.format) != fmt:
			continue
		if not tier.is_empty() and m.tier != tier:
			continue
		if only_implemented and (m.status == "planned" or not m.has_implemented_scene()):
			continue
		if not q.is_empty():
			var hay: String = ("%d %s %s %s %s %s" % [m.catalog_idx, m.title, m.rule, m.genre, m.format, m.inspiration]).to_lower()
			if not hay.contains(q):
				continue
		results.append(m)
	return results


## Up to `how_many` different games for a round, favouring ones not played lately and a change of genre.
func draw_games(
	how_many: int,
	player_count: int,
	played_indices: Array[int], # oldest first
	excluded: Array[int],
	last_genre: String,
	include_stubs: bool = true,
	fast_tiebreaker_only: bool = false
) -> Array[MinigameMeta]:
	var pool: Array[MinigameMeta] = filter_games(player_count, "", "", "", "", not include_stubs)
	if pool.is_empty():
		pool = filter_games(player_count, "", "", "", "", false)
	if pool.is_empty():
		pool.assign(_all)
	pool = _narrow(pool, func(m: MinigameMeta) -> bool: return not excluded.has(m.catalog_idx))

	if fast_tiebreaker_only: # most important first, in case the group switched off every game that passes all three
		pool = _narrow(pool, func(m: MinigameMeta) -> bool: return not TIE_PRONE_GENRES.has(m.genre))
		pool = _narrow(pool, func(m: MinigameMeta) -> bool: return m.format_for(player_count) in ["Free-for-all", "Duel"])
		pool = _narrow(pool, func(m: MinigameMeta) -> bool: return m.duration_sec <= 45)

	var drawn: Array[MinigameMeta] = []
	var genres: Array[String] = [last_genre]
	while drawn.size() < how_many and not pool.is_empty():
		var options := _narrow(pool, func(m: MinigameMeta) -> bool: return not played_indices.has(m.catalog_idx))
		if played_indices.has(options[0].catalog_idx): # all played: take one from longest ago
			options.sort_custom(func(a: MinigameMeta, b: MinigameMeta) -> bool:
				return played_indices.find(a.catalog_idx) < played_indices.find(b.catalog_idx))
			options = options.slice(0, ceili(options.size() / 2.0))
		options = _narrow(options, func(m: MinigameMeta) -> bool: return not genres.has(m.genre))
		var game: MinigameMeta = options[_rng.randi_range(0, options.size() - 1)]
		drawn.append(game)
		genres.append(game.genre)
		pool.erase(game)
	return drawn


## The games that pass, or all of them if none do.
func _narrow(games: Array[MinigameMeta], passes: Callable) -> Array[MinigameMeta]:
	var kept: Array[MinigameMeta] = games.filter(passes)
	return games.duplicate() if kept.is_empty() else kept


func resolve_scene_path(meta: MinigameMeta) -> String:
	if meta and meta.has_implemented_scene():
		return meta.scene_path
	return STUB_SCENE_PATH
