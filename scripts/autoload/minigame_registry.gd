extends Node
## Loads and queries all 93 minigames from data/minigames.json.

const MANIFEST_PATH: String = "res://data/minigames.json"
const STUB_SCENE_PATH: String = "res://minigames/_sandbox/stub_round.tscn"

var _all: Array[MinigameMeta] = []
var _by_idx: Dictionary = {}
var _by_slug: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	reload_catalog()


func reload_catalog() -> void:
	_all.clear()
	_by_idx.clear()
	_by_slug.clear()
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
			_by_slug[meta.slug] = meta


func get_all() -> Array[MinigameMeta]:
	return _all


func get_total_count() -> int:
	return _all.size()


func get_implemented_count() -> int:
	var count: int = 0
	for m in _all:
		if m.status != "planned" and m.has_implemented_scene():
			count += 1
	return count


func get_by_idx(idx: int) -> MinigameMeta:
	return _by_idx.get(idx)


func get_by_slug(slug: String) -> MinigameMeta:
	return _by_slug.get(slug)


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
		if not fmt.is_empty() and m.format != fmt:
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


func pick_next_round(
	player_count: int,
	played_indices: Array[int],
	last_genre: String,
	include_stubs: bool = true,
	fast_tiebreaker_only: bool = false
) -> MinigameMeta:
	var pool: Array[MinigameMeta] = filter_games(player_count, "", "", "", "", not include_stubs)
	if pool.is_empty():
		pool = filter_games(player_count, "", "", "", "", false)
	if pool.is_empty():
		pool.assign(_all)

	if fast_tiebreaker_only:
		var fast_pool: Array[MinigameMeta] = []
		for m in pool:
			if m.duration_sec <= 45 and (m.format == "Free-for-all" or m.format == "Duel"):
				fast_pool.append(m)
		if not fast_pool.is_empty():
			pool = fast_pool

	var fresh: Array[MinigameMeta] = []
	for m in pool:
		if not played_indices.has(m.catalog_idx):
			fresh.append(m)
	if not fresh.is_empty():
		pool = fresh

	var varied: Array[MinigameMeta] = []
	for m in pool:
		if m.genre != last_genre:
			varied.append(m)
	if not varied.is_empty():
		pool = varied

	return pool[_rng.randi_range(0, pool.size() - 1)]


func resolve_scene_path(meta: MinigameMeta) -> String:
	if meta and meta.has_implemented_scene():
		return meta.scene_path
	return STUB_SCENE_PATH
