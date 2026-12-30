extends Node
## Minimal localization backed by localization/strings.csv.
## Default language is Simplified Chinese; English is included as a fallback column.

const CSV_PATH := "res://localization/strings.csv"

var language: String = "zh_CN"
var _strings: Dictionary = {}


func _ready() -> void:
	load_csv()


func load_csv() -> void:
	_strings.clear()
	if not FileAccess.file_exists(CSV_PATH):
		# In exported builds the CSV is compiled into .translation files, so the
		# source file is absent. Nothing reads this table yet; do not report an error.
		return
		return
	var file := FileAccess.open(CSV_PATH, FileAccess.READ)
	var header := file.get_csv_line()
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() < 2 or row[0].is_empty():
			continue
		var entry := {}
		for i in range(1, mini(row.size(), header.size())):
			entry[header[i]] = row[i]
		_strings[row[0]] = entry


func set_language(code: String) -> void:
	language = code


## Returns the localized text for a key, or the key itself if missing.
func text(key: String) -> String:
	if not _strings.has(key):
		return key
	var entry: Dictionary = _strings[key]
	if entry.has(language) and str(entry[language]) != "":
		return str(entry[language])
	return str(entry.get("zh_CN", key))
