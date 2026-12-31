extends Node
## Minimal local save/load. Saves are JSON in the user data directory.
## Writes go to a temporary file first; the previous good save is kept as a backup.

const SAVE_VERSION := 4
const SAVE_DIR := "user://saves"
const SAVE_PATH := "user://saves/slot_1.json"
const TEMP_PATH := "user://saves/slot_1.json.tmp"
const BACKUP_PATH := "user://saves/slot_1.backup.json"
const BROKEN_PATH := "user://saves/slot_1.broken.json"

## Seconds of play between automatic saves while a session is active.
const AUTOSAVE_INTERVAL := 30.0

var _autosave_elapsed: float = 0.0
## Chinese explanation of the last load problem, empty when the last load was fine.
var last_load_error: String = ""
## True when the last successful load came from the backup file.
var loaded_from_backup: bool = false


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
	return FileAccess.file_exists(SAVE_PATH) or FileAccess.file_exists(BACKUP_PATH)


## Returns "" when the file holds a readable save, otherwise a Chinese reason.
func _validate_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "没有找到存档。"
	var text := FileAccess.get_file_as_string(path)
	if text.strip_edges().is_empty():
		return "存档文件是空的。"
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return "存档文件已损坏，无法读取。"
	var data: Dictionary = json.data
	var version := int(data.get("save_version", 0))
	if version > SAVE_VERSION:
		return "这个存档来自更新的游戏版本，当前版本无法读取。"
	if typeof(data.get("city", null)) != TYPE_DICTIONARY:
		return "存档缺少城市数据。"
	return ""


func _read_file(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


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
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		push_error("Could not finish writing save: %s" % error_string(write_error))
		return false
	if _validate_file(TEMP_PATH) != "":
		push_error("Temporary save failed validation")
		return false
	# Keep the previous readable save as a backup before replacing it.
	if _validate_file(SAVE_PATH) == "":
		DirAccess.copy_absolute(SAVE_PATH, BACKUP_PATH)
	var err := DirAccess.rename_absolute(TEMP_PATH, SAVE_PATH)
	if err != OK:
		push_error("Could not replace save file: %s" % error_string(err))
		return false
	_autosave_elapsed = 0.0
	return true


## Returns the save dictionary, or an empty dictionary if missing or invalid.
## Falls back to the backup when the main save is damaged.
func read_save() -> Dictionary:
	last_load_error = ""
	loaded_from_backup = false
	if not has_save():
		return {}
	var problem := _validate_file(SAVE_PATH)
	if problem == "":
		return _read_file(SAVE_PATH)
	push_error("Save unreadable: %s" % problem)
	if _validate_file(BACKUP_PATH) == "":
		loaded_from_backup = true
		last_load_error = "主存档无法读取，已改用上一次的备份存档。"
		return _read_file(BACKUP_PATH)
	last_load_error = problem
	return {}


## Moves an unreadable save aside so a new game does not destroy it.
func quarantine_broken_save() -> void:
	if FileAccess.file_exists(SAVE_PATH) and _validate_file(SAVE_PATH) != "":
		DirAccess.rename_absolute(SAVE_PATH, BROKEN_PATH)


func delete_save() -> void:
	for path in [SAVE_PATH, BACKUP_PATH, TEMP_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func get_save_location() -> String:
	return ProjectSettings.globalize_path(SAVE_PATH)
