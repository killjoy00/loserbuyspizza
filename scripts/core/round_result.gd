class_name RoundResult
extends RefCounted
## Standardized output returned by every minigame when a round finishes.
## Uses explicit `scoring_mode` (never inferred from gameplay `format`) to convert
## raw round scores / team outcomes into normalized match points.

var minigame_idx: int = 0
var scoring_mode: String = "Individual"
var raw_scores: Dictionary = {} # seat_index (int) -> float
var match_points: Dictionary = {} # seat_index (int) -> int
var seat_teams: Dictionary = {} # optional: seat_index (int) -> team_id (int)
var coop_succeeded: bool = true


static func ordinal(place: int) -> String:
	var p: int = maxi(1, place)
	return ["1ST", "2ND", "3RD"][p - 1] if p <= 3 else "%dTH" % p


static func from_raw_scores(
	meta: MinigameMeta,
	scores: Dictionary,
	teams: Dictionary = {},
	coop_ok: bool = true,
	explicit_scoring_mode: String = ""
) -> RoundResult:
	var res := RoundResult.new()
	res.minigame_idx = meta.catalog_idx if meta else 0
	if not explicit_scoring_mode.is_empty():
		res.scoring_mode = explicit_scoring_mode
	elif meta and not meta.scoring_mode.is_empty():
		res.scoring_mode = meta.scoring_mode
	else:
		res.scoring_mode = "Individual"
	res.raw_scores = scores.duplicate(true)
	res.seat_teams = teams.duplicate(true)
	res.coop_succeeded = coop_ok
	res.match_points = _compute_match_points(res.scoring_mode, res.raw_scores, res.seat_teams, res.coop_succeeded)
	return res


static func _has_all_teams(seats: Array, teams: Dictionary) -> bool:
	if teams.size() < seats.size():
		return false
	for s in seats:
		if not teams.has(s):
			return false
	return true


static func _compute_match_points(
	mode: String,
	scores: Dictionary,
	teams: Dictionary,
	coop_ok: bool
) -> Dictionary:
	var seats: Array = scores.keys()
	seats.sort()
	var n: int = seats.size()
	var out: Dictionary = {}
	if n == 0:
		return out

	match mode:
		"Duel":
			if n == 1:
				out[int(seats[0])] = 3
				return out
			if n == 2:
				var a: int = int(seats[0])
				var b: int = int(seats[1])
				var sa: float = float(scores[a])
				var sb: float = float(scores[b])
				if is_equal_approx(sa, sb):
					out[a] = 2
					out[b] = 2
				elif sa > sb:
					out[a] = 3
					out[b] = 1
				else:
					out[a] = 1
					out[b] = 3
				return out
			return _rank_individual(seats, scores)

		"Fixed Teams":
			if _has_all_teams(seats, teams):
				var team_totals: Dictionary = {}
				for s in seats:
					var tid: int = int(teams[s])
					team_totals[tid] = float(team_totals.get(tid, 0.0)) + float(scores[s])
				var best_total: float = -INF
				for tid in team_totals.keys():
					best_total = maxf(best_total, float(team_totals[tid]))
				var winners: Array = []
				for tid in team_totals.keys():
					if is_equal_approx(float(team_totals[tid]), best_total):
						winners.append(tid)
				var is_tie: bool = team_totals.size() > 1 and winners.size() == team_totals.size()
				for s in seats:
					var tid: int = int(teams[s])
					if is_tie:
						out[s] = 2
					elif winners.has(tid):
						out[s] = 3
					else:
						out[s] = 1
				return out
			return _rank_individual(seats, scores)

		"Pairs":
			if _has_all_teams(seats, teams):
				var pair_totals: Dictionary = {}
				for s in seats:
					var pid: int = int(teams[s])
					pair_totals[pid] = float(pair_totals.get(pid, 0.0)) + float(scores[s])
				var pair_ids: Array = pair_totals.keys()
				var pair_points: Dictionary = _rank_individual(pair_ids, pair_totals)
				for s in seats:
					var pid: int = int(teams[s])
					out[s] = int(pair_points.get(pid, 1)) * 2
				return out
			return _rank_individual(seats, scores)

		"Fixed 1vRest":
			if _has_all_teams(seats, teams):
				var solo_seats: Array = []
				var hunter_seats: Array = []
				for s in seats:
					if int(teams[s]) == 0:
						solo_seats.append(int(s))
					else:
						hunter_seats.append(int(s))
				if not solo_seats.is_empty() and hunter_seats.is_empty():
					for ss in solo_seats:
						out[ss] = 4
					return out
				if solo_seats.is_empty() and not hunter_seats.is_empty():
					var hunter_best_forfeit: float = -INF
					for h in hunter_seats:
						hunter_best_forfeit = maxf(hunter_best_forfeit, float(scores[h]))
					for h in hunter_seats:
						out[h] = 4 if is_equal_approx(float(scores[h]), hunter_best_forfeit) else 3
					return out
				if not solo_seats.is_empty() and not hunter_seats.is_empty():
					var hunter_best: float = -INF
					for h in hunter_seats:
						hunter_best = maxf(hunter_best, float(scores[h]))
					var solo_best: float = -INF
					for ss in solo_seats:
						solo_best = maxf(solo_best, float(scores[ss]))
					if is_equal_approx(solo_best, hunter_best):
						for ss in solo_seats:
							out[ss] = 2
						for h in hunter_seats:
							out[h] = 2
					elif solo_best > hunter_best:
						for ss in solo_seats:
							out[ss] = 4
						for h in hunter_seats:
							out[h] = 1
					else:
						for ss in solo_seats:
							out[ss] = 1
						for h in hunter_seats:
							out[h] = 4 if is_equal_approx(float(scores[h]), hunter_best) else 3
					return out
			return _rank_individual(seats, scores)

		"Co-op":
			var base: Dictionary = _rank_individual(seats, scores)
			if not coop_ok:
				for s in base.keys():
					base[s] = maxi(0, int(base[s]) - 1)
			return base

		_:
			# "Individual"
			return _rank_individual(seats, scores)


static func _rank_individual(keys: Array, scores: Dictionary) -> Dictionary:
	var sorted_keys: Array = keys.duplicate()
	sorted_keys.sort_custom(func(a, b) -> bool:
		var sa: float = float(scores[a])
		var sb: float = float(scores[b])
		if is_equal_approx(sa, sb):
			return int(a) < int(b)
		return sa > sb
	)
	var n: int = sorted_keys.size()
	var out: Dictionary = {}
	var current_rank: int = 1
	for i in range(n):
		var key = sorted_keys[i]
		if i > 0 and not is_equal_approx(float(scores[key]), float(scores[sorted_keys[i - 1]])):
			current_rank = i + 1
		out[key] = maxi(1, n - current_rank + 1)
	return out
