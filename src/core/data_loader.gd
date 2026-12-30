extends Node
## Loads game definitions from JSON files in res://data.

const RESOURCES_PATH := "res://data/resources.json"
const BUILDINGS_PATH := "res://data/buildings.json"

## Resource definitions in display order.
var resources: Array[Dictionary] = []
## Building definitions in display order.
var buildings: Array[Dictionary] = []

var _resources_by_id: Dictionary = {}
var _buildings_by_id: Dictionary = {}
var load_errors: PackedStringArray = []


func _ready() -> void:
	load_all()


func load_all() -> bool:
	load_errors.clear()
	resources.clear()
	buildings.clear()
	_resources_by_id.clear()
	_buildings_by_id.clear()

	for entry in _read_list(RESOURCES_PATH, "resources"):
		var id := str(entry.get("id", ""))
		if id.is_empty() or _resources_by_id.has(id):
			load_errors.append("Invalid or duplicate resource id in %s" % RESOURCES_PATH)
			continue
		resources.append(entry)
		_resources_by_id[id] = entry

	for entry in _read_list(BUILDINGS_PATH, "buildings"):
		var id := str(entry.get("id", ""))
		if id.is_empty() or _buildings_by_id.has(id):
			load_errors.append("Invalid or duplicate building id in %s" % BUILDINGS_PATH)
			continue
		buildings.append(entry)
		_buildings_by_id[id] = entry

	for message in load_errors:
		push_error(message)
	return load_errors.is_empty()


func _read_list(path: String, key: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		load_errors.append("Missing data file: %s" % path)
		return result
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY or not (parsed as Dictionary).has(key):
		load_errors.append("Data file %s must be an object with a \"%s\" list" % [path, key])
		return result
	var list: Variant = parsed[key]
	if typeof(list) != TYPE_ARRAY:
		load_errors.append("\"%s\" in %s must be a list" % [key, path])
		return result
	for item in list:
		if typeof(item) == TYPE_DICTIONARY:
			result.append(item)
		else:
			load_errors.append("Non-object entry in %s" % path)
	return result


func has_resource(id: String) -> bool:
	return _resources_by_id.has(id)


func get_resource(id: String) -> Dictionary:
	return _resources_by_id.get(id, {})


func has_building(id: String) -> bool:
	return _buildings_by_id.has(id)


func get_building(id: String) -> Dictionary:
	return _buildings_by_id.get(id, {})


## Starting stock for every resource, keyed by resource id.
func get_starting_resources() -> Dictionary:
	var stock := {}
	for entry in resources:
		stock[str(entry["id"])] = float(entry.get("starting_amount", 0))
	return stock
