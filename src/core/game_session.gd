extends Node
## Holds the current play session and moves between the menu and the city.

const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const CITY_SCENE := "res://scenes/city.tscn"

var active: bool = false
## Phase 2 simulation. Empty until a game is started or loaded.
var sim: CitySim = null
## True when the last continue/load restored a save from disk.
var loaded_from_save: bool = false
var last_save_ok: bool = true

## Compatibility mirrors used by older phase 1 UI helpers.
var resources: Dictionary:
	get:
		return sim.resources if sim != null else {}
var buildings: Array:
	get:
		return sim.buildings if sim != null else []


func _ready() -> void:
	GameClock.time_advanced.connect(_on_time_advanced)


func start_new_game() -> void:
	GameClock.reset()
	GameClock.sim_seconds = (8.0 / 24.0) * GameClock.SECONDS_PER_DAY
	sim = CitySim.new()
	sim.setup_new_game()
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
	if sim == null:
		last_save_ok = false
		return false
	var data := {
		"clock": GameClock.to_dict(),
		"city": sim.to_dict(),
	}
	last_save_ok = SaveManager.write_save(data)
	return last_save_ok


func load_game() -> bool:
	var data := SaveManager.read_save()
	if data.is_empty():
		loaded_from_save = false
		sim = null
		return false
	var clock_data: Variant = data.get("clock", {})
	GameClock.from_dict(clock_data if typeof(clock_data) == TYPE_DICTIONARY else {})
	var city: Dictionary = data.get("city", {}) if typeof(data.get("city", {})) == TYPE_DICTIONARY else {}
	sim = CitySim.new()
	# Phase 1 saves only had resources/buildings arrays. CitySim.from_dict fills defaults.
	sim.from_dict(city)
	loaded_from_save = true
	return true


func _on_time_advanced(_sim_seconds: float, delta_sim: float) -> void:
	if not active or sim == null:
		return
	sim.tick(delta_sim)


func _go_to(scene_path: String) -> void:
	get_tree().change_scene_to_file(scene_path)
