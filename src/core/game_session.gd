extends Node
## Holds the current play session and moves between menu, city, heroes, troops and world map.

const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const CITY_SCENE := "res://scenes/city.tscn"
const HEROES_SCENE := "res://scenes/heroes.tscn"
const TROOPS_SCENE := "res://scenes/troops.tscn"
const WORLD_SCENE := "res://scenes/world_map.tscn"
const RESEARCH_SCENE := "res://scenes/research.tscn"
const QUESTS_SCENE := "res://scenes/quests.tscn"

var active: bool = false
var sim: CitySim = null
var heroes: HeroRoster = null
var troops: TroopForce = null
var world: MarchSystem = null
var research: ResearchLab = null
var quests: QuestBoard = null
var beacon: BeaconBoard = null
var attendance: AttendanceBoard = null
var quest_tab: String = "chapter"
var hero_tab: String = "heroes"
var loaded_from_save: bool = false
var last_save_ok: bool = true
## Beginner guidance progress: {"done": bool, "step": int}. Older saves count as done.
var tutorial: Dictionary = {"done": false, "step": 0}
## Set when F1 is pressed outside the city, so the city opens the guide.
var guide_pending: bool = false
## Chinese notice shown once in the city, e.g. when a backup save was used.
var pending_notice: String = ""

signal guide_requested

var resources: Dictionary:
	get:
		return sim.resources if sim != null else {}
var buildings: Array:
	get:
		return sim.buildings if sim != null else []


const OFFLINE_CATCHUP_CAP_SECONDS := 28800.0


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
	research = ResearchLab.new()
	research.setup_new_game()
	quests = QuestBoard.new()
	quests.setup_new_game()
	beacon = BeaconBoard.new()
	beacon.setup_new_game()
	attendance = AttendanceBoard.new()
	attendance.setup_new_game()
	_connect_phase4_logs()
	_connect_phase5()
	_connect_beacon()
	_connect_attendance()
	tutorial = {"done": false, "step": 0}
	loaded_from_save = false
	active = true
	SaveManager.quarantine_broken_save()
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
	if research != null:
		data["research"] = research.to_dict()
	if quests != null:
		data["quests"] = quests.to_dict()
	if beacon != null:
		data["beacon"] = beacon.to_dict()
	if attendance != null:
		data["attendance"] = attendance.to_dict()
	data["tutorial"] = tutorial.duplicate(true)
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
	research = ResearchLab.new()
	var research_data: Variant = data.get("research", {})
	research.from_dict(research_data if typeof(research_data) == TYPE_DICTIONARY else {})
	quests = QuestBoard.new()
	var quest_data: Variant = data.get("quests", {})
	quests.from_dict(quest_data if typeof(quest_data) == TYPE_DICTIONARY else {})
	beacon = BeaconBoard.new()
	var beacon_data: Variant = data.get("beacon", {})
	beacon.from_dict(beacon_data if typeof(beacon_data) == TYPE_DICTIONARY else {})
	attendance = AttendanceBoard.new()
	var attendance_data: Variant = data.get("attendance", {})
	attendance.from_dict(attendance_data if typeof(attendance_data) == TYPE_DICTIONARY else {})
	_connect_phase4_logs()
	_connect_phase5()
	_connect_beacon()
	_connect_attendance()
	var tutorial_data: Variant = data.get("tutorial", null)
	if typeof(tutorial_data) == TYPE_DICTIONARY:
		tutorial = {"done": bool(tutorial_data.get("done", false)), "step": int(tutorial_data.get("step", 0))}
	else:
		tutorial = {"done": true, "step": 0}
	if SaveManager.loaded_from_backup:
		pending_notice = SaveManager.last_load_error
	var saved_at := int(data.get("saved_at_unix", 0))
	if saved_at > 0:
		var offline := float(maxi(0, int(Time.get_unix_time_from_system()) - saved_at))
		_apply_offline_catchup(offline)
	loaded_from_save = true
	return true


func _on_time_advanced(_sim_seconds: float, delta_sim: float, delta_real: float = 0.0) -> void:
	if not active or sim == null:
		return
	sim.tick(delta_sim)
	if heroes != null:
		# Idle uses real elapsed time, not the game-speed multiplier.
		var real_dt := delta_real if delta_real > 0.0 else delta_sim
		heroes.add_offline_seconds(real_dt)
	var rest_level := 0
	var b := sim.get_building("rest_ward")
	if not b.is_empty() and bool(b.get("built", false)):
		rest_level = int(b.get("level", 1))
	if troops != null:
		troops.tick(delta_sim, rest_level)
	if world != null:
		world.tick(delta_sim, troops, heroes, sim)
	if research != null:
		research.tick(delta_sim)
	if quests != null:
		quests.tick()
	if beacon != null:
		beacon.tick(delta_sim)


## Advances city systems and idle rewards for time spent with the game closed.
## Capped so a very long absence cannot wipe a save without warning.
func _apply_offline_catchup(offline_seconds: float) -> void:
	# Ignore sub-second / 1s gaps from immediate save-load so tests and quick relaunch stay stable.
	if offline_seconds < 2.0:
		return
	var capped := minf(offline_seconds, OFFLINE_CATCHUP_CAP_SECONDS)
	if heroes != null:
		heroes.add_offline_seconds(capped)
	var left := capped
	var step := 2.0
	while left > 0.0:
		var dt := minf(step, left)
		GameClock.sim_seconds += dt
		if sim != null:
			sim.tick(dt)
		var rest_level := 0
		if sim != null:
			var ward := sim.get_building("rest_ward")
			if not ward.is_empty() and bool(ward.get("built", false)):
				rest_level = int(ward.get("level", 1))
		if troops != null:
			troops.tick(dt, rest_level)
		if world != null:
			world.tick(dt, troops, heroes, sim)
		if research != null:
			research.tick(dt)
		if quests != null:
			quests.tick()
		left -= dt
	var day := GameClock.get_day()
	GameClock._last_day = day
	if offline_seconds > OFFLINE_CATCHUP_CAP_SECONDS:
		var notice := "离线超过 8 小时，营地与挂机只结算了最近 8 小时。"
		if pending_notice.is_empty():
			pending_notice = notice
		else:
			pending_notice = pending_notice + "
" + notice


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


func open_research() -> void:
	if not active or research == null:
		return
	save_game()
	_go_to(RESEARCH_SCENE)


func open_quests(tab: String = "chapter") -> void:
	if not active or quests == null:
		return
	quest_tab = tab
	save_game()
	_go_to(QUESTS_SCENE)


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



func claim_sweep_rewards() -> Dictionary:
	if heroes == null or sim == null:
		return {}
	var reward := heroes.sweep()
	if reward.is_empty():
		return {}
	grant_city_reward(reward)
	if beacon != null:
		beacon.record("sweep_done")
		beacon.record("explore_clear")
	save_game()
	return reward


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


func _connect_phase5() -> void:
	if research != null and not research.log_message.is_connected(_forward_log):
		research.log_message.connect(_forward_log)
	if quests != null and not quests.log_message.is_connected(_forward_log):
		quests.log_message.connect(_forward_log)
	if quests == null:
		return
	if sim != null:
		if not sim.building_finished.is_connected(_on_building_finished):
			sim.building_finished.connect(_on_building_finished)
		if not sim.survivor_recruited.is_connected(_on_survivor_recruited):
			sim.survivor_recruited.connect(_on_survivor_recruited)
	if troops != null and not troops.troops_trained.is_connected(_on_troops_trained):
		troops.troops_trained.connect(_on_troops_trained)
	if world != null and not world.march_finished.is_connected(_on_march_finished):
		world.march_finished.connect(_on_march_finished)
	if heroes != null:
		if not heroes.hero_recruited.is_connected(_on_hero_recruited):
			heroes.hero_recruited.connect(_on_hero_recruited)
		if not heroes.idle_claimed.is_connected(_on_idle_claimed):
			heroes.idle_claimed.connect(_on_idle_claimed)
		if not heroes.stage_cleared.is_connected(_on_stage_cleared):
			heroes.stage_cleared.connect(_on_stage_cleared)
	if research != null and not research.research_completed.is_connected(_on_research_completed):
		research.research_completed.connect(_on_research_completed)




func _connect_attendance() -> void:
	if attendance == null:
		return
	if not attendance.log_message.is_connected(_forward_log):
		attendance.log_message.connect(_forward_log)
	if not attendance.reward_granted.is_connected(_on_attendance_reward):
		attendance.reward_granted.connect(_on_attendance_reward)


func _on_attendance_reward(reward: Dictionary) -> void:
	grant_city_reward(reward)
	if heroes == null:
		return
	var xp := float(reward.get("hero_xp", 0))
	if xp > 0.0:
		heroes.hero_xp += xp
	var tickets := int(reward.get("tickets", 0))
	if tickets > 0:
		heroes.tickets += tickets
	if xp > 0.0 or tickets > 0:
		heroes.changed.emit()


func claim_attendance() -> Dictionary:
	if attendance == null:
		return {}
	var reward := attendance.claim()
	if not reward.is_empty():
		save_game()
	return reward


func _connect_beacon() -> void:
	if beacon == null:
		return
	if not beacon.log_message.is_connected(_forward_log):
		beacon.log_message.connect(_forward_log)
	if not beacon.reward_granted.is_connected(_on_beacon_reward):
		beacon.reward_granted.connect(_on_beacon_reward)


func _on_beacon_reward(reward: Dictionary) -> void:
	grant_city_reward(reward)
	if heroes == null:
		return
	var xp := float(reward.get("hero_xp", 0))
	if xp > 0.0:
		heroes.hero_xp += xp
	var tickets := int(reward.get("tickets", 0))
	if tickets > 0:
		heroes.tickets += tickets
	if xp > 0.0 or tickets > 0:
		heroes.changed.emit()


func _on_building_finished(_building_id: String, _level: int, _was_built: bool) -> void:
	if quests != null:
		quests.add_counter("upgrades")
	if beacon != null:
		beacon.record("building_done")


func _on_survivor_recruited() -> void:
	if quests != null:
		quests.add_counter("survivors_recruited")


func _on_troops_trained(count: int) -> void:
	if quests != null:
		quests.add_counter("troops_trained", count)
	if beacon != null:
		beacon.record("troops_trained", count)


func _on_march_finished(kind: String, victory: bool) -> void:
	if kind == "beast":
		if victory:
			if quests != null:
				quests.add_counter("beast_wins")
			if beacon != null:
				beacon.record("beast_win")
	elif victory:
		if quests != null:
			quests.add_counter("gathers")
		if beacon != null:
			beacon.record("gather_done")


func _on_hero_recruited() -> void:
	if quests != null:
		quests.add_counter("hero_recruits")
	if beacon != null:
		beacon.record("hero_recruit")


func _on_idle_claimed() -> void:
	if quests != null:
		quests.add_counter("idle_claims")


func _on_stage_cleared(_stage: int) -> void:
	if quests != null:
		quests.add_counter("stages_cleared")
	if beacon != null:
		beacon.record("explore_clear")


func _on_research_completed(_tech_id: String, _level: int) -> void:
	if quests != null:
		quests.add_counter("research_levels")
	if beacon != null:
		beacon.record("research_done")


func _forward_log(text: String) -> void:
	if sim != null:
		sim.log_message.emit(text)


func _go_to(scene_path: String) -> void:
	get_tree().change_scene_to_file(scene_path)
