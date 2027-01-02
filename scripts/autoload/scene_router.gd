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
	"game_pool": "res://scenes/screens/game_pool_screen.tscn",
	"round_pick": "res://scenes/screens/round_pick_screen.tscn",
}

# Where B / Escape goes. Screens where B belongs to a seat handle it themselves.
var _back: Dictionary = {"settings": "title", "game_pool": "settings", "minigame_picker": "title", "finale": "title"}

var _main_host: Node
var _current_screen_key: String = "title"
var _busy_until_ms: int = 0


func register_host(host: Node) -> void:
	_main_host = host


func go_to(screen_key: String, transition_style: String = "peel") -> void:
	if not SCREENS.has(screen_key):
		push_error("Unknown screen key: %s" % screen_key)
		return
	if _main_host == null:
		push_error("SceneRouter has no registered Main host")
		return
	if is_busy():
		return
	_busy_until_ms = Time.get_ticks_msec() + 400
	if screen_key == "settings" and _current_screen_key != "game_pool" and _current_screen_key != "settings": # opened from the title or the lobby
		_back["settings"] = _current_screen_key
	_current_screen_key = screen_key
	var scene_path: String = str(SCREENS[screen_key])
	_main_host.call("swap_screen", scene_path, transition_style)


func go_back() -> void:
	if _back.has(_current_screen_key):
		go_to(_back[_current_screen_key])


## Check this BEFORE advancing match state: 8 pads can all press A during one peel.
func is_busy() -> bool:
	return Time.get_ticks_msec() < _busy_until_ms


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _back.has(_current_screen_key):
		go_back()
