class_name GameFx
extends Node2D
## Effects every game uses: screen shake, spreading rings, rising callouts, score cards and the end-of-round banner.
## Call step() once a tick, and add shake_offset to whatever should shake.
## Draws above the characters. To put more up there, connect to its `draw` signal; that goes underneath all of these.

const SHAKE_PX: float = 6.5
const RISE_PX: float = 44.0
const TEXT_SIZE: int = 36
const EDGE: float = 12.0 # callouts stay this far inside the screen

var shake_offset: Vector2 = Vector2.ZERO

var _rng: RandomNumberGenerator
var _shake_px: float = 0.0
var _shake_sec: float = 1.0
var _shake_left: float = 0.0
var _rings: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []
var _cards: Array[Dictionary] = []
var _banner: Dictionary = {}


## Pass the game's fx_rng, so that no effect can change an outcome.
func _init(fx_rng: RandomNumberGenerator) -> void:
	_rng = fx_rng
	z_index = ArenaController.Z_EFFECTS


## Fades out over sec. A weaker shake never cuts a stronger one short.
func shake(sec: float = 0.18, px: float = SHAKE_PX) -> void:
	if sec <= 0.0 or px <= 0.0 or SessionManager.reduced_motion:
		return
	var current_px: float = (_shake_px * _shake_left / _shake_sec) if _shake_sec > 0.0 else 0.0
	if px >= current_px:
		_shake_px = px
		_shake_sec = sec
		_shake_left = sec


func ring(at: Vector2, radius: float, color: Color, sec: float = 0.3) -> void:
	if sec <= 0.0:
		return
	_rings.append({"at": at, "radius": radius, "color": color, "age": 0.0, "sec": sec})
	queue_redraw()


func callout(at: Vector2, text: String, color: Color, sec: float = 0.95, has_shadow: bool = false) -> void:
	if sec <= 0.0:
		return
	_callouts.append({"at": at, "text": text, "color": color, "age": 0.0, "sec": sec, "has_shadow": has_shadow})
	queue_redraw()


## A signed score change on a small card.
func score_card(at: Vector2, points: int, color: Color, sec: float) -> void:
	if sec <= 0.0:
		return
	_cards.append({"at": at, "text": "%+d" % points if points else "0", "color": color, "age": 0.0, "sec": sec})
	queue_redraw()


## Stays until clear().
func banner(text: String, center: Vector2, color: Color = Palette.RED) -> void:
	_banner = {"text": text, "center": center, "color": color}
	queue_redraw()


func clear() -> void:
	_shake_left = 0.0
	_shake_px = 0.0
	_shake_sec = 1.0
	shake_offset = Vector2.ZERO
	_rings.clear()
	_callouts.clear()
	_cards.clear()
	_banner.clear()
	queue_redraw()


func step(delta: float) -> void:
	var had_fx: bool = _shake_left > 0.0 or shake_offset != Vector2.ZERO or not _rings.is_empty() or not _callouts.is_empty() or not _cards.is_empty()
	if _shake_left > 0.0 and not SessionManager.reduced_motion:
		_shake_left = maxf(0.0, _shake_left - delta)
		var px: float = (_shake_px * _shake_left / _shake_sec) if _shake_sec > 0.0 else 0.0
		shake_offset = Vector2(_rng.randf_range(-px, px), _rng.randf_range(-px, px)) if px > 0.0 else Vector2.ZERO
	else:
		_shake_left = 0.0
		shake_offset = Vector2.ZERO
	if not _rings.is_empty():
		_rings = _age(_rings, delta)
	if not _callouts.is_empty():
		_callouts = _age(_callouts, delta)
	if not _cards.is_empty():
		_cards = _age(_cards, delta)
	if had_fx or draw.has_connections():
		queue_redraw()


func _age(effects: Array[Dictionary], delta: float) -> Array[Dictionary]:
	for effect in effects:
		effect.age += delta
	return effects.filter(func(effect: Dictionary) -> bool: return effect.age < effect.sec)


func _draw() -> void:
	for r in _rings:
		var t: float = clampf(r.age / maxf(0.001, float(r.sec)), 0.0, 1.0)
		draw_arc(r.at, lerpf(13.0, r.radius * 1.4, t), 0.0, TAU, 24, Color(r.color, r.color.a * (1.0 - t)), 5.0 * (1.0 - t))

	var font := Palette.get_display_font()
	for c in _callouts:
		var t: float = clampf(c.age / maxf(0.001, float(c.sec)), 0.0, 1.0)
		var alpha: float = 1.0 - smoothstep(0.6, 1.0, t)
		var width: float = font.get_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
		var at := Vector2(clampf(c.at.x - width * 0.5, EDGE, get_viewport_rect().size.x - EDGE - width), c.at.y - RISE_PX * t)
		if c.has_shadow:
			draw_string(font, at + Vector2(2.0, 3.0), c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, Color(Palette.NAVY, alpha))
		draw_string(font, at, c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, Color(c.color, alpha))

	for c in _cards:
		var t: float = clampf(c.age / maxf(0.001, float(c.sec)), 0.0, 1.0)
		var alpha: float = 1.0 - smoothstep(0.65, 1.0, t)
		var card := Rect2(c.at - Vector2(54.0, 36.0 + 32.0 * t), Vector2(108.0, 44.0))
		draw_rect(card, Color(Palette.PAPER, 0.93 * alpha))
		draw_rect(card, Color(Palette.NAVY, alpha), false, 3.0)
		draw_string(font, card.position + Vector2(0.0, 34.0), c.text, HORIZONTAL_ALIGNMENT_CENTER, card.size.x, TEXT_SIZE, Color(c.color, alpha))

	if not _banner.is_empty():
		var width: float = maxf(600.0, font.get_string_size(_banner.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x + 80.0)
		var box := Rect2(_banner.center - Vector2(width * 0.5, 54.0), Vector2(width, 108.0))
		draw_rect(box.grow(6.0), Palette.PAPER)
		draw_rect(box, _banner.color)
		draw_rect(box, Palette.NAVY, false, 5.0)
		draw_string(font, box.position + Vector2(0.0, 71.0), _banner.text, HORIZONTAL_ALIGNMENT_CENTER, width, 48, Palette.PAPER)
