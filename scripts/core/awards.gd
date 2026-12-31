class_name Awards
extends RefCounted
## One dry award for everyone who got away without paying. Every caption is a fact from the match.
## They poke at what happened, never at how good somebody is.

## For anyone no other award fits. True of every winner, and one for each of the seven there can be.
const FALLBACKS: Array[Array] = [
	["ALSO HERE", "ATE THE FREE PIZZA"], ["FREE LUNCH", "PAID NOTHING FOR IT"], ["IN THE CLEAR", "SOMEBODY ELSE IS PAYING"],
	["WALLET INTACT", "SPENT ZERO ON PIZZA"], ["DINNER GUEST", "DID NOT CHIP IN"], ["NOT IT", "OWES NOBODY A PIZZA"],
	["KEY WITNESS", "SAW WHO GOT THE BILL"],
]


## seat_index -> [title, caption]. history and stats are SessionManager's.
static func give(winners: Array, history: Array[Dictionary], stats: Dictionary) -> Dictionary:
	var offers: Array[Dictionary] = [] # {title, by_seat: seat -> [strength, caption]}
	for kind: Array in [
		["BUTTON MASHER", _masher], ["LIGHT TOUCH", _light_touch], ["PARKED", _parked], ["RESTLESS", _restless],
		["CLEAN HANDS", _clean_hands], ["ESCAPE ARTIST", _escape_artist], ["ROUND HOG", _round_hog],
		["PEAKED EARLY", _peaked_early], ["LATE BLOOMER", _late_bloomer], ["MIDDLE CHILD", _middle_child],
	]:
		var by_seat: Dictionary = {}
		for w: Dictionary in winners:
			var seat: int = int(w["seat_index"])
			var claim: Array = (kind[1] as Callable).call(seat, history, stats)
			if not claim.is_empty():
				by_seat[seat] = claim
		offers.append({"title": kind[0], "by_seat": by_seat})
	offers.shuffle() # a rematch should not hand out the same ones

	var given: Dictionary = {}
	for must_lead: bool in [true, false]: # first to whoever earned it most, then to anyone it is still true of
		for offer: Dictionary in offers.duplicate():
			var open: Array = offer["by_seat"].keys().filter(func(s: int) -> bool: return not given.has(s))
			if open.is_empty():
				continue
			open.sort_custom(func(a: int, b: int) -> bool: return offer["by_seat"][a][0] > offer["by_seat"][b][0])
			var best: float = offer["by_seat"].values().map(func(c: Array) -> float: return c[0]).max()
			if must_lead and offer["by_seat"][open[0]][0] < best:
				continue
			given[open[0]] = [offer["title"], offer["by_seat"][open[0]][1]]
			offers.erase(offer)
	var spare: Array[Array] = FALLBACKS.duplicate()
	spare.shuffle()
	for w: Dictionary in winners:
		if not given.has(int(w["seat_index"])):
			given[int(w["seat_index"])] = spare.pop_back()
	return given


## 1 for first. Ties share the better place.
static func place(points: Dictionary, seat: int) -> int:
	return 1 + points.values().filter(func(p: int) -> bool: return p > int(points[seat])).size()


# Each returns [strength, caption], or [] if it does not fit this player.

static func _masher(seat: int, _history: Array[Dictionary], stats: Dictionary) -> Array:
	var presses: int = _stat(stats, seat, "presses")
	return [presses, "%d BUTTON PRESSES" % presses] if presses >= 40 else []


static func _light_touch(seat: int, _history: Array[Dictionary], stats: Dictionary) -> Array:
	var presses: int = _stat(stats, seat, "presses")
	var most: int = stats.values().map(func(s: Dictionary) -> int: return s["presses"]).max() if not stats.is_empty() else 0
	return [-presses, "%d BUTTON PRESSES, TOTAL" % presses] if presses * 3 <= most and most >= 40 else []


static func _parked(seat: int, _history: Array[Dictionary], stats: Dictionary) -> Array:
	var still: float = 1.0 - _moving_share(stats, seat)
	return [still, "STOOD STILL %d%% OF THE TIME" % roundi(still * 100.0)] if still >= 0.35 and _stat(stats, seat, "time") > 10.0 else []


static func _restless(seat: int, _history: Array[Dictionary], stats: Dictionary) -> Array:
	var moving: float = _moving_share(stats, seat)
	return [moving, "MOVING %d%% OF THE TIME" % roundi(moving * 100.0)] if moving >= 0.65 and _stat(stats, seat, "time") > 10.0 else []


static func _clean_hands(seat: int, history: Array[Dictionary], _stats: Dictionary) -> Array:
	return [1, "NEVER HELD THE BILL"] if history.size() >= 3 and _bills(history, seat) == 0 else []


static func _escape_artist(seat: int, history: Array[Dictionary], _stats: Dictionary) -> Array:
	var bills: int = _bills(history, seat)
	return [bills, "HELD THE BILL %s, PAID NOTHING" % ("ONCE" if bills == 1 else "%d TIMES" % bills)] if bills >= 1 else []


static func _round_hog(seat: int, history: Array[Dictionary], _stats: Dictionary) -> Array:
	var wins: int = _places(history, seat).count(1)
	return [wins, "CAME FIRST IN %d ROUNDS" % wins] if wins >= 2 else []


static func _peaked_early(seat: int, history: Array[Dictionary], _stats: Dictionary) -> Array:
	var places := _places(history, seat)
	var lead: int = places.slice(1).min() - places[0] if places.size() >= 3 else 0
	return [lead, "THE FIRST ROUND WAS THE BEST ONE"] if lead >= 1 else []


static func _late_bloomer(seat: int, history: Array[Dictionary], _stats: Dictionary) -> Array:
	var places := _places(history, seat)
	var lead: int = places.slice(0, -1).min() - places[-1] if places.size() >= 3 else 0
	return [lead, "SAVED THE BEST ROUND FOR LAST"] if lead >= 1 else []


static func _middle_child(seat: int, history: Array[Dictionary], _stats: Dictionary) -> Array:
	if history.size() < 3:
		return []
	for h: Dictionary in history:
		var points: Dictionary = h["points"]
		if points.has(seat) and int(points[seat]) in [points.values().max(), points.values().min()]:
			return []
	return [1, "NEVER FIRST, NEVER LAST"]


static func _stat(stats: Dictionary, seat: int, key: String) -> float:
	return float(stats.get(seat, {}).get(key, 0))


static func _moving_share(stats: Dictionary, seat: int) -> float:
	return _stat(stats, seat, "moving") / maxf(_stat(stats, seat, "time"), 0.001)


static func _bills(history: Array[Dictionary], seat: int) -> int:
	return history.filter(func(h: Dictionary) -> bool: return int(h["loser"]) == seat).size()


## Where they came in each round. Sudden death does not count: only the players tied for last are in it.
static func _places(history: Array[Dictionary], seat: int) -> Array:
	return history.filter(func(h: Dictionary) -> bool: return not h["tiebreaker"] and h["points"].has(seat)).map(func(h: Dictionary) -> int: return place(h["points"], seat))
