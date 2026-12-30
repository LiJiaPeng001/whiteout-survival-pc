extends Node
## Holds the current play session and moves between the menu and the city.

const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const CITY_SCENE := "res://scenes/city.tscn"
const HEROES_SCENE := "res://scenes/heroes.tscn"

var active: bool = false
## Phase 2 simulation. Empty until a game is started or loaded.
var sim: CitySim = null
## Phase 3 hero roster, recruitment, exploration progress and idle rewards.
var heroes: HeroRoster = null
## Tab to show when the hero screen opens: heroes, recruit, exploration.
var hero_tab: String = "heroes"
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
	heroes = HeroRoster.new()
	heroes.setup_new_game()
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
	if heroes != null:
		data["heroes"] = heroes.to_dict()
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
	heroes = HeroRoster.new()
	var hero_data: Variant = data.get("heroes", {})
	heroes.from_dict(hero_data if typeof(hero_data) == TYPE_DICTIONARY else {})
	# Idle rewards also accumulate while the game is closed, capped by the idle limit.
	var saved_at := int(data.get("saved_at_unix", 0))
	if saved_at > 0:
		heroes.add_offline_seconds(float(int(Time.get_unix_time_from_system()) - saved_at))
	loaded_from_save = true
	return true


func _on_time_advanced(_sim_seconds: float, delta_sim: float) -> void:
	if not active or sim == null:
		return
	sim.tick(delta_sim)
	if heroes != null:
		heroes.tick(delta_sim)


func open_heroes(tab: String = "heroes") -> void:
	if not active or heroes == null:
		return
	hero_tab = tab
	save_game()
	_go_to(HEROES_SCENE)


func return_to_city() -> void:
	if active:
		save_game()
	_go_to(CITY_SCENE)


## Adds exploration or idle rewards that belong to the city economy.
## Rewards may exceed storage caps; production simply stops until stocks fall.
func grant_city_reward(reward: Dictionary) -> void:
	if sim == null:
		return
	for rid in ["food", "wood", "fuel", "metal"]:
		var amount := float(reward.get(rid, 0))
		if amount > 0.0:
			sim.resources[rid] = float(sim.resources.get(rid, 0.0)) + amount
	sim.changed.emit()


func claim_idle_rewards() -> Dictionary:
	if heroes == null:
		return {}
	var reward := heroes.claim_idle()
	if reward.is_empty():
		return {}
	grant_city_reward(reward)
	save_game()
	return reward


func _go_to(scene_path: String) -> void:
	get_tree().change_scene_to_file(scene_path)
