class_name TopdownMover
extends RefCounted
## Lightweight physics helper for top-down / isometric movement, dash, and knockback.

var velocity: Vector2 = Vector2.ZERO
var knockback: Vector2 = Vector2.ZERO
var move_speed: float = 380.0
var accel: float = 2400.0
var friction: float = 2000.0
var knockback_decay: float = 9.0


func step(input_vec: Vector2, delta: float) -> Vector2:
	var target: Vector2 = input_vec.limit_length(1.0) * move_speed
	if target.length_squared() > 0.01:
		velocity = velocity.move_toward(target, accel * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
	knockback = knockback.lerp(Vector2.ZERO, clampf(knockback_decay * delta, 0.0, 1.0))
	return (velocity + knockback) * delta


func apply_impulse(impulse: Vector2) -> void:
	knockback += impulse
