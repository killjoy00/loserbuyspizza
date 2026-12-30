class_name TriviaBank
extends RefCounted
## Seeded category-distinct trivia question drawer backed by data/trivia_questions.json.
## Remembers used question IDs across rounds in a session while resetting cleanly on
## exact same-seed replays so deterministic tests stay reproducible.

const DATA_PATH: String = "res://data/trivia_questions.json"

static var _cache: Array[Dictionary] = []
static var _session_used_ids: Dictionary = {} # qid -> true
static var _last_draw_seed: int = 0


static func _ensure_loaded() -> void:
	if not _cache.is_empty():
		return
	if not FileAccess.file_exists(DATA_PATH):
		push_error("Missing trivia bank at %s" % DATA_PATH)
		return
	var text: String = FileAccess.get_file_as_string(DATA_PATH)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid JSON in %s" % DATA_PATH)
		return
	for entry in parsed.get("questions", []):
		if typeof(entry) == TYPE_DICTIONARY:
			_cache.append(entry)


static func clear_session_history() -> void:
	_session_used_ids.clear()
	_last_draw_seed = 0


static func draw_questions(count: int, rng: RandomNumberGenerator, rng_seed: int, max_prompt_chars: int = 90, max_answer_chars: int = 34) -> Array[Dictionary]:
	_ensure_loaded()
	if _cache.is_empty():
		return []

	# Exact same-seed replay resets session exclusion so two runs with the same seed match 1:1.
	if rng_seed != 0 and rng_seed == _last_draw_seed:
		_session_used_ids.clear()
	_last_draw_seed = rng_seed

	var eligible: Array[Dictionary] = _filter_eligible(max_prompt_chars, max_answer_chars, true)
	if eligible.size() < count:
		_session_used_ids.clear()
		eligible = _filter_eligible(max_prompt_chars, max_answer_chars, false)
	if eligible.is_empty():
		return []

	var target_diffs: Array[Array] = [
		["Easy"],
		["Easy", "Medium"],
		["Medium"],
	]
	var chosen: Array[Dictionary] = []
	var used_cats: Dictionary = {}
	var used_local_ids: Dictionary = {}

	for slot in range(count):
		var allowed_diffs: Array = target_diffs[mini(slot, target_diffs.size() - 1)]
		var pick: Dictionary = _pick_candidate(eligible, used_cats, used_local_ids, allowed_diffs, true, rng)
		if pick.is_empty():
			pick = _pick_candidate(eligible, used_cats, used_local_ids, [], true, rng)
		if pick.is_empty():
			pick = _pick_candidate(eligible, used_cats, used_local_ids, [], false, rng)
		if pick.is_empty():
			break

		var qid: String = str(pick["id"])
		used_local_ids[qid] = true
		used_cats[str(pick["category"])] = true
		_session_used_ids[qid] = true
		chosen.append(_shuffle_answers(pick, rng))

	return chosen


static func _filter_eligible(max_prompt_chars: int, max_answer_chars: int, skip_used: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for q in _cache:
		var qid: String = str(q.get("id", ""))
		if skip_used and _session_used_ids.has(qid):
			continue
		var prompt: String = str(q.get("prompt", ""))
		if prompt.is_empty() or prompt.length() > max_prompt_chars:
			continue
		var answers: Array = q.get("answers", [])
		if answers.size() != 4:
			continue
		var ok: bool = true
		for ans in answers:
			var s: String = str(ans)
			if s.is_empty() or s.length() > max_answer_chars:
				ok = false
				break
		if ok:
			out.append(q)
	return out


static func _pick_candidate(
	eligible: Array[Dictionary],
	used_cats: Dictionary,
	used_local_ids: Dictionary,
	allowed_diffs: Array,
	require_distinct_cat: bool,
	rng: RandomNumberGenerator
) -> Dictionary:
	var pool: Array[Dictionary] = []
	for q in eligible:
		var qid: String = str(q["id"])
		if used_local_ids.has(qid):
			continue
		if require_distinct_cat and used_cats.has(str(q["category"])):
			continue
		if not allowed_diffs.is_empty() and not allowed_diffs.has(str(q.get("difficulty", ""))):
			continue
		pool.append(q)
	if pool.is_empty():
		return {}
	return pool[rng.randi_range(0, pool.size() - 1)]


static func _shuffle_answers(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var src: Array = q["answers"]
	var indices: Array[int] = [0, 1, 2, 3]
	for i in range(indices.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = indices[i]
		indices[i] = indices[j]
		indices[j] = tmp

	var shuffled: Array[String] = []
	var correct_src: int = int(q["correct"])
	var correct_new: int = 0
	for slot in range(4):
		var orig: int = indices[slot]
		shuffled.append(str(src[orig]))
		if orig == correct_src:
			correct_new = slot

	return {
		"id": str(q["id"]),
		"category": str(q["category"]),
		"difficulty": str(q.get("difficulty", "Medium")),
		"prompt": str(q["prompt"]),
		"answers": shuffled,
		"correct": correct_new,
	}
