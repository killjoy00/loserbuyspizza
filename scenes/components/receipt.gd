class_name Receipt
extends Node2D
## A long paper bill along a smooth curve. Later parts cover earlier ones, so it can loop.

var progress: float = 1.0: # 0 = rolled up, 1 = fully unrolled
	set(value):
		progress = value
		queue_redraw()

var _width: float
var _pts: PackedVector2Array


func _init(points: PackedVector2Array, width: float = 100.0) -> void:
	_width = width
	var curve := Curve2D.new()
	curve.bake_interval = 13.0
	for i in points.size():
		var tangent: Vector2 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]) / 6.0
		curve.add_point(points[i], -tangent, tangent)
	_pts = curve.get_baked_points()


func _draw() -> void:
	var count: int = int(float(_pts.size()) * progress)
	if count < 3:
		return
	var left := Vector2.ZERO
	var right := Vector2.ZERO
	var dir := Vector2.ZERO
	for i in count:
		var last_left := left
		var last_right := right
		dir = (_pts[mini(i + 1, _pts.size() - 1)] - _pts[maxi(i - 1, 0)]).normalized()
		var side: Vector2 = dir.orthogonal() * _width * 0.5
		left = _pts[i] + side
		right = _pts[i] - side
		if i == 0:
			draw_line(left, right, Palette.NAVY, 5.0, true)
			continue
		_fill([last_left, left, right, last_right])
		draw_line(last_left, left, Palette.NAVY, 5.0, true)
		draw_line(last_right, right, Palette.NAVY, 5.0, true)
		if i % 3 == 1 and i > 2: # printed one piece late, or the next piece would cover half of it
			var mid: Vector2 = (last_left + last_right) * 0.5
			var half: Vector2 = (last_left - last_right) * 0.3
			draw_line(mid - half, mid + half, Palette.NAVY, 4.0, true)

	# Torn end
	var edge := PackedVector2Array([left])
	for t in 4:
		var a: Vector2 = left.lerp(right, float(t) / 4.0)
		var b: Vector2 = left.lerp(right, float(t + 1) / 4.0)
		var tip: Vector2 = (a + b) * 0.5 + dir * _width * 0.16
		_fill([a, tip, b])
		edge.append_array([tip, b])
	draw_polyline(edge, Palette.NAVY, 5.0, true)


func _fill(corners: Array) -> void:
	draw_primitive(PackedVector2Array(corners), PackedColorArray([Palette.PAPER]), PackedVector2Array())
