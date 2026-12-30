extends Node
## Holds the current play session and moves between the menu and the city.

const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const CITY_SCENE := "res://scenes/city.tscn"

var active: bool = false
## Resource stock keyed by resource id.
var resources: Dictionary = {}
## Buildings that exist in the city. Empty during phase 1.
var buildings: Array = []
## True when the last continue/load restored a save from disk.
var loaded_from_save: bool = false

var last_save_ok: bool = true


func start_new_game() -> void:
	GameClock.reset()
	resources = DataLoader.get_starting_resources()
	buildings = []
	loaded_from_save = false
	active = true
	GameClock.start()
	save_game()
	_go_to(CITY_SCENE)


func continue_game() -> bool:
	if not load_game():
		return false
	active = true
	GameClock.start()
	_go_to(CITY_SCENE)
	return true


func return_to_menu() -> void:
	if active:
		save_game()
	active = false
	GameClock.stop()
	_go_to(MAIN_MENU_SCENE)


func save_game() -> bool:
	var data := {
		"clock": GameClock.to_dict(),
		"city": {
			"resources": resources,
			"buildings": buildings,
		},
	}
	last_save_ok = SaveManager.write_save(data)
	return last_save_ok


func load_game() -> bool:
	var data := SaveManager.read_save()
	if data.is_empty():
		loaded_from_save = false
		return false
	var clock_data: Variant = data.get("clock", {})
	GameClock.from_dict(clock_data if typeof(clock_data) == TYPE_DICTIONARY else {})
	var city: Dictionary = data.get("city", {}) if typeof(data.get("city", {})) == TYPE_DICTIONARY else {}
	resources = DataLoader.get_starting_resources()
	var saved_resources: Variant = city.get("resources", {})
	if typeof(saved_resources) == TYPE_DICTIONARY:
		for id in saved_resources:
			if DataLoader.has_resource(str(id)):
				resources[str(id)] = float(saved_resources[id])
	var saved_buildings: Variant = city.get("buildings", [])
	buildings = saved_buildings if typeof(saved_buildings) == TYPE_ARRAY else []
	loaded_from_save = true
	return true


func _go_to(scene_path: String) -> void:
	get_tree().change_scene_to_file(scene_path)
