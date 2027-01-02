extends MinigameBase
## Copy-ready starter template for any catalog minigame.
## Prefer running `python3 tools/new_minigame.py <catalog_idx>` to auto-fill metadata.

var _rigs: Dictionary = {} # keep this name: remove_seat() clears it when a player leaves
var _movers: Dictionary = {}


func _on_minigame_setup() -> void:
	z_index = ArenaController.Z_FLOOR
	_rigs.clear()
	_movers.clear()
	var arena := ArenaController.playable_rect(get_viewport_rect().size)
	var spawns := ArenaController.ring_spawns(arena.get_center(), minf(arena.size.x, arena.size.y) * 0.3, active_seats.size())
	for i in range(active_seats.size()):
		var seat: Dictionary = active_seats[i]
		var seat_idx: int = int(seat["seat_index"])
		var rig: CharacterRig = spawn_character_rig(seat, spawns[i])
		rig.z_index = ArenaController.character_z(rig.position.y)
		_rigs[seat_idx] = rig
		_movers[seat_idx] = TopdownMover.new()


func _on_seat_leaving(seat_index: int) -> void:
	_movers.erase(seat_index)


func _on_minigame_start() -> void:
	pass


func _on_minigame_tick(delta: float) -> void:
	var arena := ArenaController.playable_rect(get_viewport_rect().size)
	for seat in active_seats:
		var seat_idx: int = int(seat["seat_index"])
		var rig: CharacterRig = _rigs.get(seat_idx)
		var mover: TopdownMover = _movers.get(seat_idx)
		if rig and mover:
			var move_vec: Vector2
			var pressed: bool
			if bool(seat.get("is_bot", false)):
				var to_center: Vector2 = arena.get_center() - rig.position
				var bot_inp: Dictionary = bot_play(seat_idx, {"move": to_center.normalized() if to_center.length() > 24.0 else Vector2.ZERO, "action": false})
				move_vec = bot_inp["move"]
				pressed = bool(bot_inp["action"])
			else:
				move_vec = get_seat_move_vector(seat_idx)
				pressed = is_seat_action_just_pressed(seat_idx)
			rig.position += mover.step(move_vec, delta)
			rig.position = ArenaController.clamp_to_arena(rig.position, get_viewport_rect().size)
			rig.z_index = ArenaController.character_z(rig.position.y)
			if pressed:
				add_seat_score(seat_idx, 1)
				rig.trigger_squash(Vector2(1.2, 0.82))


func _on_minigame_time_up() -> void:
	finish_with_current_scores()
