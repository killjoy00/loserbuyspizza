extends Node
## Owns local match state: seats P1-P8, character picks, cumulative scores,
## last-place bill tracking ("Still you." / "Your turn."), and sudden-death tiebreakers.

signal seats_changed
signal standings_changed
signal seat_left(seat_index: int) # mid-match, already released

const MAX_SEATS: int = 8
const SETTINGS_PATH: String = "user://settings.cfg"
const ROUND_CHOICES: Array[int] = [3, 5, 7, 10]
const PICK_CHOICES: int = 3 # games the bill holder chooses between
enum Wait { NOBODY, ONE_PLAYER, EVERYONE } # who has to confirm the instructions

# Match configuration
var rounds_per_match: int = 5
var include_stubs: bool = false
var sudden_death_tiebreaker: bool = true
var instructions_wait: Wait = Wait.EVERYONE
var loser_picks: bool = true # last place chooses the next game
var house_rule_setting: String = "" # a HouseRules key, HouseRules.SURPRISE, or "" for off
var bot_level: String = "normal" # easy | normal | hard
var excluded_games: Array[int] = [] # switched off in the game selector
var reduced_motion: bool = false # disables screen shake and rapid jitter
var pattern_markers: bool = false # adds shape/symbol markers alongside color cues

var _fullscreen_pref: bool = false

# Seat records indexed 0..7
# {seat_index, claimed, ready, is_bot, device_id, character_id, total_score, last_round_delta}
var seats: Array[Dictionary] = []

# Active match state
var is_single_minigame_mode: bool = false
var is_practice: bool = false # one player and bots, nothing is scored
var practice_seats: Array[Dictionary] = []
var current_round_number: int = 0
var current_minigame: MinigameMeta
var current_rule: String = "" # house rule this round is played under
var picked_by: int = -1 # the bill holder who chose this round, or -1
var pending_loser_choices: Array[MinigameMeta] = []
var history: Array[Dictionary] = [] # one per finished round: {title, points, loser, picked_by, tiebreaker}
var seat_stats: Dictionary = {} # seat_index -> {presses, moving, time} over the match
var played_indices: Array[int] = [] # oldest first, kept across rematches so games do not repeat
var last_genre: String = ""
var current_last_place_seat: int = -1
var previous_last_place_seat: int = -1
var last_place_streak: int = 0
var last_round_result: RoundResult
var tiebreaker_active: bool = false
var tiebreaker_seats: Array[int] = []


func _ready() -> void:
	reset_seats()
	load_settings()
	InputRouter.seat_connection_changed.connect(func(_seat: int, _connected: bool) -> void: seats_changed.emit())


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("match", "rounds", rounds_per_match)
	cfg.set_value("match", "sudden_death", sudden_death_tiebreaker)
	cfg.set_value("match", "include_stubs", include_stubs)
	cfg.set_value("match", "instructions_wait", instructions_wait)
	cfg.set_value("match", "loser_picks", loser_picks)
	cfg.set_value("match", "house_rule", house_rule_setting)
	cfg.set_value("match", "bot_level", bot_level)
	cfg.set_value("match", "excluded_games", excluded_games)
	cfg.set_value("accessibility", "reduced_motion", reduced_motion)
	cfg.set_value("accessibility", "pattern_markers", pattern_markers)
	cfg.set_value("system", "rumble", InputRouter.rumble_enabled)
	cfg.set_value("system", "fullscreen", _fullscreen_pref or is_fullscreen())
	cfg.save(SETTINGS_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return # first launch keeps the defaults
	# A damaged or hand-edited value of the wrong type counts as missing
	var read := func(section: String, key: String, fallback: Variant) -> Variant:
		var value: Variant = cfg.get_value(section, key, fallback)
		return value if typeof(value) == typeof(fallback) else fallback
	var rounds: int = read.call("match", "rounds", rounds_per_match)
	rounds_per_match = rounds if ROUND_CHOICES.has(rounds) else rounds_per_match
	sudden_death_tiebreaker = read.call("match", "sudden_death", sudden_death_tiebreaker)
	include_stubs = read.call("match", "include_stubs", include_stubs)
	instructions_wait = clampi(read.call("match", "instructions_wait", instructions_wait), 0, Wait.size() - 1) as Wait
	loser_picks = read.call("match", "loser_picks", loser_picks)
	var rule: String = read.call("match", "house_rule", "")
	house_rule_setting = rule if HouseRules.NAMES.has(rule) or rule == HouseRules.SURPRISE else ""
	var level: String = read.call("match", "bot_level", bot_level)
	bot_level = level if MinigameBase.BOT_SKILL.has(level) else bot_level
	excluded_games.assign((read.call("match", "excluded_games", []) as Array).filter(func(idx: Variant) -> bool:
		return idx is int and MinigameRegistry.get_by_idx(int(idx)) != null
	))
	reduced_motion = read.call("accessibility", "reduced_motion", reduced_motion)
	pattern_markers = read.call("accessibility", "pattern_markers", pattern_markers)
	InputRouter.rumble_enabled = read.call("system", "rumble", true)
	_fullscreen_pref = read.call("system", "fullscreen", false)
	if _fullscreen_pref and not OS.has_feature("web"): # browsers need a click first
		set_fullscreen(true)


func is_fullscreen() -> bool:
	return DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN


func set_fullscreen(on: bool) -> void:
	_fullscreen_pref = on
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


func reset_seats() -> void:
	seats.clear()
	InputRouter.clear_all_assignments()
	for i in range(MAX_SEATS):
		seats.append({
			"seat_index": i,
			"claimed": false,
			"ready": false,
			"is_bot": false,
			"device_id": -999,
			"character_id": "",
			"total_score": 0,
			"last_round_delta": 0,
		})
	seats_changed.emit()


func claim_seat_for_device(device_id: int) -> int:
	var existing: int = InputRouter.get_seat_for_device(device_id)
	if existing != -1:
		return existing
	for i in range(MAX_SEATS):
		if not bool(seats[i]["claimed"]):
			if InputRouter.assign_device_to_seat(device_id, i):
				seats[i]["claimed"] = true
				seats[i]["ready"] = false
				seats[i]["is_bot"] = false
				seats[i]["device_id"] = device_id
				seats[i]["character_id"] = get_first_unused_character_id()
				seats_changed.emit()
				return i
	return -1


func add_bot_seat() -> int:
	for i in range(MAX_SEATS):
		if not bool(seats[i]["claimed"]):
			seats[i]["claimed"] = true
			seats[i]["ready"] = true
			seats[i]["is_bot"] = true
			seats[i]["device_id"] = -1
			seats[i]["character_id"] = get_first_unused_character_id()
			seats_changed.emit()
			return i
	return -1


func remove_last_bot() -> void:
	for i in range(MAX_SEATS - 1, -1, -1):
		if bool(seats[i]["claimed"]) and bool(seats[i]["is_bot"]):
			release_seat(i)
			return


## Frees the seat whose pad has gone missing. False if every joined pad is still here.
func release_lost_seat() -> bool:
	var waiting: Array = InputRouter.get_waiting_seats()
	if waiting.is_empty():
		return false
	release_seat(int(waiting.min()))
	return true


func release_seat(seat_index: int) -> void:
	if seat_index < 0 or seat_index >= MAX_SEATS:
		return
	InputRouter.unassign_seat(seat_index)
	seats[seat_index]["claimed"] = false
	seats[seat_index]["ready"] = false
	seats[seat_index]["is_bot"] = false
	seats[seat_index]["device_id"] = -999
	seats[seat_index]["character_id"] = ""
	seats[seat_index]["total_score"] = 0
	seats[seat_index]["last_round_delta"] = 0
	seats_changed.emit()


## A player leaves mid-match: their seat empties and everyone else plays on.
func leave_match(seat_index: int) -> void:
	release_seat(seat_index)
	tiebreaker_seats.erase(seat_index)
	seat_stats.erase(seat_index)
	pending_loser_choices.clear()
	if current_last_place_seat == seat_index: # the bill moves up to whoever is lowest now
		previous_last_place_seat = seat_index
		current_last_place_seat = -1
		var ranked := get_ranked_seats()
		if not ranked.is_empty():
			current_last_place_seat = int(ranked[-1]["seat_index"])
		if not history.is_empty():
			history[-1]["loser"] = current_last_place_seat
		last_place_streak = 1
	seat_left.emit(seat_index)


## A match needs two players, and somebody in the room.
func can_match_continue() -> bool:
	var claimed := get_claimed_seats()
	return claimed.size() >= 2 and claimed.any(func(s: Dictionary) -> bool: return not bool(s["is_bot"]))


func set_seat_character(seat_index: int, character_id: String) -> bool:
	if seat_index < 0 or seat_index >= MAX_SEATS:
		return false
	if is_character_locked_by_other(character_id, seat_index):
		return false
	seats[seat_index]["character_id"] = character_id
	seats_changed.emit()
	return true


func set_seat_ready(seat_index: int, ready_state: bool) -> void:
	if seat_index < 0 or seat_index >= MAX_SEATS:
		return
	if ready_state and is_character_locked_by_other(str(seats[seat_index]["character_id"]), seat_index):
		return
	seats[seat_index]["ready"] = ready_state
	seats_changed.emit()


func is_character_locked_by_other(character_id: String, ignore_seat: int = -1) -> bool:
	for s in seats:
		var idx: int = int(s["seat_index"])
		if idx == ignore_seat:
			continue
		if bool(s["claimed"]) and bool(s["ready"]) and str(s["character_id"]) == character_id:
			return true
	return false


func get_first_unused_character_id() -> String:
	var taken: Dictionary = {}
	for s in seats:
		if bool(s["claimed"]) and not str(s["character_id"]).is_empty():
			taken[str(s["character_id"])] = true
	for c in Palette.get_all_characters():
		if not taken.has(c.id):
			return c.id
	return "bolt"


func get_claimed_seats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in seats:
		if bool(s["claimed"]):
			out.append(s)
	return out


func get_active_round_seats() -> Array[Dictionary]:
	if is_practice:
		return practice_seats
	if tiebreaker_active and not tiebreaker_seats.is_empty():
		var out: Array[Dictionary] = []
		for idx in tiebreaker_seats:
			out.append(seats[idx])
		return out
	return get_claimed_seats()


func are_all_claimed_ready() -> bool:
	var claimed := get_claimed_seats()
	if claimed.size() < 2 or not InputRouter.get_waiting_seats().is_empty():
		return false
	var has_human: bool = false
	for s in claimed:
		if not bool(s["ready"]):
			return false
		if not bool(s["is_bot"]):
			has_human = true
	return has_human


func ensure_minimum_demo_players(target_count: int = 4) -> void:
	if get_claimed_seats().size() >= 2:
		return
	set_seat_ready(claim_seat_for_device(InputRouter.last_confirm_device), true)
	while get_claimed_seats().size() < clampi(target_count, 2, MAX_SEATS):
		add_bot_seat()


func start_new_match() -> void:
	is_single_minigame_mode = false
	is_practice = false
	current_round_number = 0
	current_minigame = null
	picked_by = -1
	pending_loser_choices.clear()
	last_round_result = null
	history.clear()
	seat_stats.clear()
	last_genre = ""
	current_last_place_seat = -1
	previous_last_place_seat = -1
	last_place_streak = 0
	tiebreaker_active = false
	tiebreaker_seats.clear()
	for s in seats:
		s["total_score"] = 0
		s["last_round_delta"] = 0
		s["ready"] = bool(s["is_bot"]) # otherwise PLAY after a match auto-starts in 3 seconds
	standings_changed.emit()


func start_single_minigame(meta: MinigameMeta) -> bool:
	if meta == null:
		return false
	var current_count: int = get_claimed_seats().size()
	var need_demo: bool = current_count < 2
	var start_count: int = maxi(current_count, 4) if need_demo else current_count
	var target_count: int = -1
	for c: int in meta.player_counts:
		if c >= start_count and c <= MAX_SEATS:
			if target_count == -1 or c < target_count:
				target_count = c
	if target_count == -1 and need_demo:
		for c: int in meta.player_counts:
			if c >= 2 and c <= MAX_SEATS:
				if target_count == -1 or c < target_count:
					target_count = c
	if target_count == -1:
		return false
	if need_demo:
		ensure_minimum_demo_players(target_count)
	while get_claimed_seats().size() < target_count: # top up with bots to a legal headcount
		if add_bot_seat() == -1:
			return false
	start_new_match()
	is_single_minigame_mode = true
	current_round_number = 1
	current_minigame = meta
	picked_by = -1
	current_rule = HouseRules.for_round(house_rule_setting, meta, current_rule)
	return true


## One player and bots. Everyone else keeps their seat and character for the next match.
func start_practice(meta: MinigameMeta) -> void:
	var seat_index: int = InputRouter.get_seat_for_device(InputRouter.last_confirm_device)
	if seat_index == -1:
		seat_index = claim_seat_for_device(InputRouter.last_confirm_device)
	if seat_index == -1:
		# All 8 seats are already taken: keep every lobby seat untouched and run on seat 0.
		seat_index = 0
	is_single_minigame_mode = false
	is_practice = true
	current_round_number = 0
	current_minigame = meta
	current_rule = "" # practise the game itself
	picked_by = -1
	pending_loser_choices.clear()
	tiebreaker_active = false
	tiebreaker_seats.clear()
	history.clear()
	seat_stats.clear()
	var human_seat: Dictionary = seats[seat_index].duplicate()
	human_seat["is_bot"] = false
	if str(human_seat.get("character_id", "")).is_empty():
		human_seat["character_id"] = get_first_unused_character_id()
	practice_seats.assign([human_seat])
	var count: int = 4 if meta.supports_player_count(4) else int(meta.player_counts.min())
	var cast: Array = Palette.get_all_characters().map(func(c: CharacterData) -> String: return c.id)
	cast.erase(str(human_seat["character_id"]))
	for i in range(MAX_SEATS):
		if i != seat_index and practice_seats.size() < count:
			practice_seats.append({"seat_index": i, "is_bot": true, "character_id": cast.pop_front()})
	practice_seats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["seat_index"]) < int(b["seat_index"]))


## The games the bill holder may choose from. Empty when this round is not theirs to pick.
func get_loser_choices() -> Array[MinigameMeta]:
	if not loser_picks or tiebreaker_active or current_last_place_seat == -1:
		return []
	var choices := _draw_games(PICK_CHOICES)
	return choices if choices.size() > 1 else []


func prepare_next_match_round(loser_choice: MinigameMeta = null) -> MinigameMeta:
	current_round_number += 1
	pending_loser_choices.clear()
	picked_by = current_last_place_seat if loser_choice else -1
	current_minigame = loser_choice if loser_choice else _draw_games(1)[0]
	current_rule = HouseRules.for_round(house_rule_setting, current_minigame, current_rule)
	played_indices.erase(current_minigame.catalog_idx)
	played_indices.append(current_minigame.catalog_idx)
	last_genre = current_minigame.genre
	return current_minigame


func _draw_games(how_many: int) -> Array[MinigameMeta]:
	return MinigameRegistry.draw_games(how_many, get_active_round_seats().size(), played_indices, excluded_games, last_genre, include_stubs, tiebreaker_active)


func record_round_result(result: RoundResult, round_stats: Dictionary = {}) -> void:
	last_round_result = result
	pending_loser_choices.clear()
	var was_tiebreaker: bool = tiebreaker_active
	for s in seats:
		s["last_round_delta"] = 0

	if tiebreaker_active:
		# Tiebreaker resolves strictly who stays lowest; give non-losers +1 bonus point to break tie cleanly.
		var min_pts: int = 999999
		for seat_idx in result.match_points.keys():
			min_pts = mini(min_pts, int(result.match_points[seat_idx]))
		for seat_idx in result.match_points.keys():
			var pts: int = int(result.match_points[seat_idx])
			if pts > min_pts:
				seats[int(seat_idx)]["total_score"] = int(seats[int(seat_idx)]["total_score"]) + 1
				seats[int(seat_idx)]["last_round_delta"] = 1
		tiebreaker_active = false
		tiebreaker_seats.clear()
	else:
		for seat_idx in result.match_points.keys():
			var idx: int = int(seat_idx)
			var pts: int = int(result.match_points[seat_idx])
			seats[idx]["total_score"] = int(seats[idx]["total_score"]) + pts
			seats[idx]["last_round_delta"] = pts

	previous_last_place_seat = current_last_place_seat
	var ranked := get_ranked_seats()
	if not ranked.is_empty():
		current_last_place_seat = int(ranked[ranked.size() - 1]["seat_index"])
		if current_last_place_seat == previous_last_place_seat:
			last_place_streak += 1
		else:
			last_place_streak = 1

	history.append({
		"title": current_minigame.title if current_minigame else "",
		"points": result.match_points.duplicate(),
		"loser": current_last_place_seat,
		"picked_by": picked_by,
		"tiebreaker": was_tiebreaker,
	})
	for seat_idx: int in round_stats:
		var total: Dictionary = seat_stats.get_or_add(seat_idx, {"presses": 0, "moving": 0.0, "time": 0.0})
		for key: String in total:
			total[key] += round_stats[seat_idx][key]
	standings_changed.emit()


func get_ranked_seats() -> Array[Dictionary]:
	var claimed := get_claimed_seats()
	claimed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a["total_score"])
		var sb: int = int(b["total_score"])
		if sa != sb:
			return sa > sb
		var da: int = int(a["last_round_delta"])
		var db: int = int(b["last_round_delta"])
		if da != db:
			return da > db
		var a_idx: int = int(a["seat_index"])
		var b_idx: int = int(b["seat_index"])
		if a_idx == b_idx:
			return false
		# MATCH_RULES tiebreak 1: whoever already holds the bill keeps it.
		if a_idx == current_last_place_seat or b_idx == current_last_place_seat:
			return b_idx == current_last_place_seat
		return a_idx < b_idx
	)
	return claimed


func get_last_place_stamp_text() -> String:
	if previous_last_place_seat == -1:
		return "FIRST BILL."
	if current_last_place_seat == previous_last_place_seat:
		return "STILL YOU."
	return "YOUR TURN."


func get_tied_last_place_seats() -> Array[int]:
	var ranked := get_ranked_seats()
	if ranked.size() < 2:
		return []
	var lowest: int = int(ranked[ranked.size() - 1]["total_score"])
	var tied: Array[int] = []
	for s in ranked:
		if int(s["total_score"]) == lowest:
			tied.append(int(s["seat_index"]))
	if tied.size() < 2:
		tied.clear()
	return tied


func is_match_over() -> bool:
	tiebreaker_active = false
	tiebreaker_seats.clear()
	if is_single_minigame_mode:
		return true
	if current_round_number < rounds_per_match:
		return false
	if sudden_death_tiebreaker:
		var tied := get_tied_last_place_seats()
		if tied.size() > 1:
			tiebreaker_active = true
			tiebreaker_seats = tied
			return false
	return true


func rematch_keeping_seats() -> void:
	if is_single_minigame_mode and current_minigame:
		var picked := current_minigame
		start_single_minigame(picked)
	else:
		start_new_match()
