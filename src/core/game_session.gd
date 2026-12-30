extends Node
## Holds the current play session and moves between menu, city, heroes, troops and world map.

const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const CITY_SCENE := "res://scenes/city.tscn"
const HEROES_SCENE := "res://scenes/heroes.tscn"
const TROOPS_SCENE := "res://scenes/troops.tscn"
const WORLD_SCENE := "res://scenes/world_map.tscn"

var active: bool = false
var sim: CitySim = null
var heroes: HeroRoster = null
var troops: TroopForce = null
var world: MarchSystem = null
var hero_tab: String = "heroes"
var loaded_from_save: bool = false
var last_save_ok: bool = true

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
	troops = TroopForce.new()
	troops.setup_new_game()
	world = MarchSystem.new()
	world.setup_new_game()
	_connect_phase4_logs()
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
	if troops != null:
		data["troops"] = troops.to_dict()
	if world != null:
		data["world"] = world.to_dict()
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
	sim.from_dict(city)
	heroes = HeroRoster.new()
	var hero_data: Variant = data.get("heroes", {})
	heroes.from_dict(hero_data if typeof(hero_data) == TYPE_DICTIONARY else {})
	troops = TroopForce.new()
	var troop_data: Variant = data.get("troops", {})
	troops.from_dict(troop_data if typeof(troop_data) == TYPE_DICTIONARY else {})
	world = MarchSystem.new()
	var world_data: Variant = data.get("world", {})
	world.from_dict(world_data if typeof(world_data) == TYPE_DICTIONARY else {})
	_connect_phase4_logs()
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
	var rest_level := 0
	var b := sim.get_building("rest_ward")
	if not b.is_empty() and bool(b.get("built", false)):
		rest_level = int(b.get("level", 1))
	if troops != null:
		troops.tick(delta_sim, rest_level)
	if world != null:
		world.tick(delta_sim, troops, heroes, sim)


func open_heroes(tab: String = "heroes") -> void:
	if not active or heroes == null:
		return
	hero_tab = tab
	save_game()
	_go_to(HEROES_SCENE)


func open_troops() -> void:
	if not active or troops == null:
		return
	save_game()
	_go_to(TROOPS_SCENE)


func open_world_map() -> void:
	if not active or world == null:
		return
	save_game()
	_go_to(WORLD_SCENE)


func return_to_city() -> void:
	if active:
		save_game()
	_go_to(CITY_SCENE)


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


func _connect_phase4_logs() -> void:
	if troops != null and not troops.log_message.is_connected(_forward_log):
		troops.log_message.connect(_forward_log)
	if world != null and not world.log_message.is_connected(_forward_log):
		world.log_message.connect(_forward_log)


func _forward_log(text: String) -> void:
	if sim != null:
		sim.log_message.emit(text)


func _go_to(scene_path: String) -> void:
	get_tree().change_scene_to_file(scene_path)
