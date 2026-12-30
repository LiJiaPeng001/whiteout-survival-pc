extends Node
## Window and display settings, stored separately from the game save.

signal settings_changed

const SETTINGS_PATH := "user://settings.json"
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1440, 810),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
]
const DEFAULT_RESOLUTION := Vector2i(1440, 810)

var resolution: Vector2i = DEFAULT_RESOLUTION
var fullscreen: bool = false


func _ready() -> void:
	load_settings()
	apply()


func load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	var candidate := Vector2i(int(data.get("width", DEFAULT_RESOLUTION.x)), int(data.get("height", DEFAULT_RESOLUTION.y)))
	if RESOLUTIONS.has(candidate):
		resolution = candidate
	fullscreen = bool(data.get("fullscreen", false))


func save_settings() -> void:
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not write settings: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify({
		"width": resolution.x,
		"height": resolution.y,
		"fullscreen": fullscreen,
	}, "\t"))
	file.close()


func set_resolution(value: Vector2i) -> void:
	if not RESOLUTIONS.has(value):
		return
	resolution = value
	apply()
	save_settings()
	settings_changed.emit()


func set_fullscreen(value: bool) -> void:
	fullscreen = value
	apply()
	save_settings()
	settings_changed.emit()


func apply() -> void:
	# DisplayServer window calls do nothing useful in headless mode.
	if DisplayServer.get_name() == "headless":
		return
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(resolution)
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var win_size := DisplayServer.window_get_size()
	DisplayServer.window_set_position(usable.position + (usable.size - win_size) / 2)
