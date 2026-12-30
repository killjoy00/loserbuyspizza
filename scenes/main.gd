extends Control
## Root scene for Loser Buys Pizza.
## Hosts the active screen, the subtle screen-print paper grain overlay, and crisp transitions.

const TRANSITION_SCENE: PackedScene = preload("res://scenes/components/screen_transition.tscn")
const GRAIN_SHADER: Shader = preload("res://assets/shaders/screen_print.gdshader")

var _screen_container: Control
var _transition: ScreenTransition
var _active_screen: Node


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Palette.PAPER
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_screen_container = Control.new()
	_screen_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_screen_container)

	var grain_layer := CanvasLayer.new()
	grain_layer.layer = 40
	add_child(grain_layer)

	var grain := ColorRect.new()
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grain.set_anchors_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = GRAIN_SHADER
	grain.material = mat
	grain_layer.add_child(grain)

	var transition_layer := CanvasLayer.new()
	transition_layer.layer = 50
	add_child(transition_layer)

	_transition = TRANSITION_SCENE.instantiate() as ScreenTransition
	transition_layer.add_child(_transition)

	SceneRouter.register_host(self)
	_load_screen_immediate("res://scenes/screens/title_screen.tscn")


func swap_screen(scene_path: String, transition_style: String = "peel") -> void:
	if _transition == null:
		_load_screen_immediate(scene_path)
		return
	_transition.play_transition(func() -> void:
		_load_screen_immediate(scene_path)
	, transition_style)


func _load_screen_immediate(scene_path: String) -> void:
	if _active_screen:
		_active_screen.queue_free()
		_active_screen = null
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("Failed to load screen scene: %s" % scene_path)
		return
	_active_screen = packed.instantiate()
	_screen_container.add_child(_active_screen)
