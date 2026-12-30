extends Node
## Window, audio and display settings, stored separately from the game save.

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
## Linear volumes in 0..1.
var master_volume: float = 0.8
var music_volume: float = 0.6
var sfx_volume: float = 0.8
## Set when the settings file existed but could not be read.
var load_warning: String = ""


func _ready() -> void:
	load_settings()
	apply()


func _clamp_volume(value: Variant, fallback: float) -> float:
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return fallback
	return clampf(float(value), 0.0, 1.0)


func load_settings() -> void:
	load_warning = ""
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		# Keep the unreadable file for inspection and fall back to defaults.
		load_warning = "设置文件无法读取，已恢复默认设置。"
		DirAccess.rename_absolute(SETTINGS_PATH, SETTINGS_PATH + ".broken")
		push_warning(load_warning)
		return
	var data: Dictionary = parsed
	var candidate := Vector2i(int(data.get("width", DEFAULT_RESOLUTION.x)), int(data.get("height", DEFAULT_RESOLUTION.y)))
	if RESOLUTIONS.has(candidate):
		resolution = candidate
	fullscreen = bool(data.get("fullscreen", false))
	master_volume = _clamp_volume(data.get("master_volume", master_volume), 0.8)
	music_volume = _clamp_volume(data.get("music_volume", music_volume), 0.6)
	sfx_volume = _clamp_volume(data.get("sfx_volume", sfx_volume), 0.8)


func save_settings() -> bool:
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not write settings: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify({
		"width": resolution.x,
		"height": resolution.y,
		"fullscreen": fullscreen,
		"master_volume": master_volume,
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
	}, "\t"))
	file.close()
	return true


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


func toggle_fullscreen() -> void:
	set_fullscreen(not fullscreen)


func set_volume(kind: String, value: float) -> void:
	var v := clampf(value, 0.0, 1.0)
	match kind:
		"master":
			master_volume = v
		"music":
			music_volume = v
		"sfx":
			sfx_volume = v
		_:
			return
	apply_audio()
	save_settings()
	settings_changed.emit()


func get_volume(kind: String) -> float:
	match kind:
		"music":
			return music_volume
		"sfx":
			return sfx_volume
		_:
			return master_volume


func apply_audio() -> void:
	_set_bus("Master", master_volume)
	_set_bus("Music", music_volume)
	_set_bus("SFX", sfx_volume)


func _set_bus(bus_name: String, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(index, linear <= 0.001)


func apply() -> void:
	apply_audio()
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
