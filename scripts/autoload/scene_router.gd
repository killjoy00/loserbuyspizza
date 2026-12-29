extends Node
## Manages fast stamp/slide/peel transitions (never fades) between all game screens.

const SCREENS: Dictionary = {
	"title": "res://scenes/screens/title_screen.tscn",
	"join": "res://scenes/screens/join_screen.tscn",
	"player_select": "res://scenes/screens/player_select_screen.tscn",
	"gameplay": "res://scenes/screens/gameplay_host.tscn",
	"standings": "res://scenes/screens/standings_screen.tscn",
	"finale": "res://scenes/screens/finale_screen.tscn",
	"minigame_picker": "res://scenes/screens/minigame_picker_screen.tscn",
	"settings": "res://scenes/screens/settings_screen.tscn",
}

var _main_host: Node
var _current_screen_key: String = ""


func register_host(host: Node) -> void:
	_main_host = host


func go_to(screen_key: String, transition_style: String = "peel") -> void:
	if not SCREENS.has(screen_key):
		push_error("Unknown screen key: %s" % screen_key)
		return
	if _main_host == null:
		push_error("SceneRouter has no registered Main host")
		return
	_current_screen_key = screen_key
	var scene_path: String = str(SCREENS[screen_key])
	_main_host.call("swap_screen", scene_path, transition_style)


func get_current_screen_key() -> String:
	return _current_screen_key
