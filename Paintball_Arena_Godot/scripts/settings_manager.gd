extends Node
## Автозагрузка "Settings": настройки игры, сохранение в user://settings.cfg
## и применение параметров графики/ввода.

signal settings_changed

const CONFIG_PATH := "user://settings.cfg"

const QUALITY_NAMES := ["Низкая", "Средняя", "Высокая"]

var quality_level: int = 1
var fps_cap: int = 144
var vsync: bool = true
var fullscreen: bool = false
var shadows: bool = true
var mouse_sensitivity: float = 1.0
var master_volume: float = 0.9
var sfx_volume: float = 1.0


func _ready() -> void:
	_register_input_actions()
	load_settings()
	apply()


func _register_input_actions() -> void:
	var actions := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
		"sprint": [KEY_SHIFT],
		"reload": [KEY_R],
	}
	for action: String in actions:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key: Key in actions[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
	if not InputMap.has_action("fire"):
		InputMap.add_action("fire")
	var fire_event := InputEventMouseButton.new()
	fire_event.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("fire", fire_event)


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		return
	quality_level = clampi(config.get_value("graphics", "quality", quality_level), 0, 2)
	fps_cap = clampi(config.get_value("graphics", "fps_cap", fps_cap), 30, 360)
	vsync = config.get_value("graphics", "vsync", vsync)
	fullscreen = config.get_value("graphics", "fullscreen", fullscreen)
	shadows = config.get_value("graphics", "shadows", shadows)
	mouse_sensitivity = maxf(0.1, config.get_value("input", "sensitivity", mouse_sensitivity))
	master_volume = clampf(config.get_value("audio", "master", master_volume), 0.0, 1.0)
	sfx_volume = clampf(config.get_value("audio", "sfx", sfx_volume), 0.0, 1.0)


func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("graphics", "quality", quality_level)
	config.set_value("graphics", "fps_cap", fps_cap)
	config.set_value("graphics", "vsync", vsync)
	config.set_value("graphics", "fullscreen", fullscreen)
	config.set_value("graphics", "shadows", shadows)
	config.set_value("input", "sensitivity", mouse_sensitivity)
	config.set_value("audio", "master", master_volume)
	config.set_value("audio", "sfx", sfx_volume)
	config.save(CONFIG_PATH)
	settings_changed.emit()


func apply() -> void:
	Engine.max_fps = fps_cap if fps_cap > 0 else 0
	if vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	else:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)


## Множитель количества частиц в зависимости от качества графики.
func particle_scale() -> float:
	return [0.5, 0.8, 1.0][quality_level]


## Размер карты теней у солнца.
func shadow_blur() -> float:
	return [0.0, 1.0, 2.0][quality_level]


func shadow_max_distance() -> float:
	return [25.0, 45.0, 70.0][quality_level]
