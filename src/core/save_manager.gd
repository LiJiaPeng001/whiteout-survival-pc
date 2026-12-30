extends Node
## Minimal local save/load. Saves are JSON in the user data directory.

const SAVE_VERSION := 1
const SAVE_DIR := "user://saves"
const SAVE_PATH := "user://saves/slot_1.json"
const TEMP_PATH := "user://saves/slot_1.json.tmp"

## Seconds of play between automatic saves while a session is active.
const AUTOSAVE_INTERVAL := 30.0

var _autosave_elapsed: float = 0.0


func _ready() -> void:
	# Handle window close ourselves so the game can save before quitting.
	get_tree().auto_accept_quit = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if GameSession.active:
			GameSession.save_game()
		get_tree().quit()


func _process(delta: float) -> void:
	if not GameSession.active:
		return
	_autosave_elapsed += delta
	if _autosave_elapsed >= AUTOSAVE_INTERVAL:
		_autosave_elapsed = 0.0
		GameSession.save_game()


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func write_save(data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var payload := data.duplicate(true)
	payload["save_version"] = SAVE_VERSION
	payload["saved_at_unix"] = int(Time.get_unix_time_from_system())
	var file := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not write save: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	var err := DirAccess.rename_absolute(TEMP_PATH, SAVE_PATH)
	if err != OK:
		push_error("Could not replace save file: %s" % error_string(err))
		return false
	_autosave_elapsed = 0.0
	return true


## Returns the save dictionary, or an empty dictionary if missing or invalid.
func read_save() -> Dictionary:
	if not has_save():
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Save file is not valid JSON: %s" % SAVE_PATH)
		return {}
	var data: Dictionary = parsed
	var version := int(data.get("save_version", 0))
	if version > SAVE_VERSION:
		push_error("Save version %d is newer than supported version %d" % [version, SAVE_VERSION])
		return {}
	return data


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(SAVE_PATH)


func get_save_location() -> String:
	return ProjectSettings.globalize_path(SAVE_PATH)
