class_name PhaseTimer
extends RefCounted
## Repeating named-phase clock shared by turn/check/question minigames.
## Advances inside _physics_process(delta) so timing stays deterministic.

var total_cycles: int = 1
var cycle_index: int = 0
var phase_index: int = 0
var phase_name: String = ""
var phase_elapsed: float = 0.0
var phase_duration: float = 0.0
var is_finished: bool = false

var _phases: Array[Dictionary] = []


func configure(phases: Array[Dictionary], repeats: int = 1) -> void:
	_phases.clear()
	for entry in phases:
		_phases.append({
			"name": str(entry.get("name", "")),
			"duration": maxf(0.001, float(entry.get("duration", 1.0))),
		})
	total_cycles = maxi(1, repeats)
	reset()


func reset() -> void:
	cycle_index = 0
	phase_index = 0
	phase_elapsed = 0.0
	is_finished = _phases.is_empty()
	if not is_finished:
		phase_name = str(_phases[0]["name"])
		phase_duration = float(_phases[0]["duration"])
	else:
		phase_name = ""
		phase_duration = 0.0


func phase_remaining() -> float:
	if is_finished:
		return 0.0
	return maxf(0.0, phase_duration - phase_elapsed)


func phase_progress() -> float:
	if is_finished or phase_duration <= 0.0:
		return 1.0
	return clampf(phase_elapsed / phase_duration, 0.0, 1.0)


func step(delta: float) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if is_finished or _phases.is_empty() or delta <= 0.0:
		return events

	phase_elapsed += delta
	while not is_finished and phase_elapsed >= phase_duration:
		phase_elapsed -= phase_duration
		var prev_phase: String = phase_name
		var next_phase_idx: int = phase_index + 1
		if next_phase_idx < _phases.size():
			phase_index = next_phase_idx
			phase_name = str(_phases[phase_index]["name"])
			phase_duration = float(_phases[phase_index]["duration"])
			events.append({
				"type": "phase_changed",
				"prev_phase": prev_phase,
				"phase": phase_name,
				"cycle": cycle_index,
			})
		else:
			var next_cycle: int = cycle_index + 1
			if next_cycle < total_cycles:
				cycle_index = next_cycle
				phase_index = 0
				phase_name = str(_phases[0]["name"])
				phase_duration = float(_phases[0]["duration"])
				events.append({
					"type": "cycle_changed",
					"prev_phase": prev_phase,
					"phase": phase_name,
					"cycle": cycle_index,
				})
			else:
				is_finished = true
				phase_name = ""
				phase_elapsed = phase_duration
				events.append({
					"type": "finished",
					"prev_phase": prev_phase,
					"phase": "",
					"cycle": cycle_index,
				})
	return events
