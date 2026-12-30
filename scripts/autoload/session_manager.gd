extends Node
## Owns local match state: seats P1-P8, character picks, cumulative scores,
## last-place bill tracking ("Still you." / "Your turn."), and sudden-death tiebreakers.

signal seats_changed
signal standings_changed

const MAX_SEATS: int = 8
const SETTINGS_PATH: String = "user://settings.cfg"
const ROUND_CHOICES: Array[int] = [3, 5, 7, 10]

# Match configuration
var rounds_per_match: int = 5
var include_stubs: bool = false
var sudden_death_tiebreaker: bool = true

# Seat records indexed 0..7
# {seat_index, claimed, ready, is_bot, device_id, character_id, total_score, last_round_delta}
var seats: Array[Dictionary] = []

# Active match state
var is_single_minigame_mode: bool = false
var current_round_number: int = 0
var current_minigame: MinigameMeta
var played_indices: Array[int] = []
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
	cfg.set_value("system", "rumble", InputRouter.rumble_enabled)
	cfg.set_value("system", "fullscreen", is_fullscreen())
	cfg.save(SETTINGS_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return # first launch keeps the defaults
	var rounds: int = int(cfg.get_value("match", "rounds", rounds_per_match))
	rounds_per_match = rounds if ROUND_CHOICES.has(rounds) else rounds_per_match
	sudden_death_tiebreaker = bool(cfg.get_value("match", "sudden_death", sudden_death_tiebreaker))
	include_stubs = bool(cfg.get_value("match", "include_stubs", include_stubs))
	InputRouter.rumble_enabled = bool(cfg.get_value("system", "rumble", true))
	if bool(cfg.get_value("system", "fullscreen", false)) and not OS.has_feature("web"): # browsers need a click first
		set_fullscreen(true)


func is_fullscreen() -> bool:
	return DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN


func set_fullscreen(on: bool) -> void:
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
	for s in claimed:
		if not bool(s["ready"]):
			return false
	return true


func ensure_minimum_demo_players(target_count: int = 4) -> void:
	if get_claimed_seats().size() >= 2:
		return
	set_seat_ready(claim_seat_for_device(InputRouter.last_confirm_device), true)
	while get_claimed_seats().size() < clampi(target_count, 2, MAX_SEATS):
		add_bot_seat()


func start_new_match() -> void:
	is_single_minigame_mode = false
	current_round_number = 0
	played_indices.clear()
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
	ensure_minimum_demo_players(4)
	while not meta.supports_player_count(get_claimed_seats().size()): # top up with bots to a legal headcount
		if add_bot_seat() == -1:
			return false
	start_new_match()
	is_single_minigame_mode = true
	current_round_number = 1
	current_minigame = meta
	return true


func prepare_next_match_round() -> MinigameMeta:
	current_round_number += 1
	var count: int = get_active_round_seats().size()
	current_minigame = MinigameRegistry.pick_next_round(
		count,
		played_indices,
		last_genre,
		include_stubs,
		tiebreaker_active
	)
	if current_minigame:
		played_indices.append(current_minigame.catalog_idx)
		last_genre = current_minigame.genre
	return current_minigame


func record_round_result(result: RoundResult) -> void:
	last_round_result = result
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
		# MATCH_RULES tiebreak 1: whoever already holds the bill keeps it.
		if int(a["seat_index"]) == current_last_place_seat or int(b["seat_index"]) == current_last_place_seat:
			return int(b["seat_index"]) == current_last_place_seat
		return int(a["seat_index"]) < int(b["seat_index"])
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
