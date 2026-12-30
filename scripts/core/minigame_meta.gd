class_name MinigameMeta
extends RefCounted
## Metadata record for one of the 93 catalog minigames.

var catalog_idx: int = 0
var aliases: Array[int] = []
var catalog_id: String = ""
var slug: String = ""
var folder: String = ""
var title: String = ""
var inspiration: String = ""
var hook: String = ""
var rule: String = ""
var playtest_note: String = ""
var player_counts: Array[int] = []
var duration_sec: int = 60
var format: String = "Free-for-all"
var scoring_mode: String = "Individual" # Individual | Duel | Fixed Teams | Pairs | Fixed 1vRest | Co-op
var genre: String = "Combat"
var tier: String = "Next"
var priority_order: int = 0
var mobile_origin: bool = false
var earlier_shortlist: bool = false
var controls_hint: String = "STICK: Move   A: Action"
var scene_path: String = ""
var status: String = "planned" # planned | prototype | playable
var intro_objective: String = "" # 10 words max, shown on the ribbon
var by_count: Dictionary = {} # "3" -> {"format": ..., "scoring_mode": ...}


static func from_dict(data: Dictionary) -> MinigameMeta:
	var m := MinigameMeta.new()
	m.catalog_idx = int(data.get("catalog_idx", 0))
	for a in data.get("aliases", []):
		m.aliases.append(int(a))
	m.catalog_id = str(data.get("catalog_id", ""))
	m.slug = str(data.get("slug", ""))
	m.folder = str(data.get("folder", ""))
	m.title = str(data.get("title", "Untitled!"))
	m.inspiration = str(data.get("inspiration", ""))
	m.hook = str(data.get("hook", ""))
	m.rule = str(data.get("rule", ""))
	m.playtest_note = str(data.get("playtest_note", ""))
	for count in data.get("player_counts", []):
		m.player_counts.append(int(count))
	m.duration_sec = int(data.get("duration_sec", 60))
	m.format = str(data.get("format", "Free-for-all"))
	m.scoring_mode = str(data.get("scoring_mode", "Individual"))
	m.genre = str(data.get("genre", "Combat"))
	m.tier = str(data.get("tier", "Next"))
	m.priority_order = int(data.get("priority_order", 0))
	m.mobile_origin = bool(data.get("mobile_origin", false))
	m.earlier_shortlist = bool(data.get("earlier_shortlist", false))
	m.controls_hint = str(data.get("controls_hint", "STICK: Move   A: Action"))
	m.scene_path = str(data.get("scene_path", ""))
	m.status = str(data.get("status", "planned"))
	m.intro_objective = str(data.get("intro_objective", ""))
	m.by_count = data.get("by_count", {})
	return m


func format_for(count: int) -> String:
	return str(by_count.get(str(count), {}).get("format", format))


func scoring_for(count: int) -> String:
	return str(by_count.get(str(count), {}).get("scoring_mode", scoring_mode))


func supports_player_count(count: int) -> bool:
	return player_counts.has(count)


func has_implemented_scene() -> bool:
	return not scene_path.is_empty() and ResourceLoader.exists(scene_path)


func get_sizes_label() -> String:
	if player_counts.is_empty():
		return "?"
	if player_counts.max() - player_counts.min() == player_counts.size() - 1 and player_counts.size() > 1:
		return "%d-%dP" % [player_counts.min(), player_counts.max()]
	var parts: PackedStringArray = []
	for c in player_counts:
		parts.append(str(c))
	return ",".join(parts) + "P"
