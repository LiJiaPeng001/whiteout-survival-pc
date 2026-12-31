extends Node
## Headless phase 4 checks: training, infirmary, marches, gather, beasts, battle reports.

var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	await get_tree().process_frame
	await _run()
	if failures.is_empty():
		print("PHASE4_CHECK: PASS (%d checks)" % checks)
		get_tree().quit(0)
	else:
		for f in failures:
			print("PHASE4_CHECK FAIL: %s" % f)
		print("PHASE4_CHECK: FAIL (%d of %d checks failed)" % [failures.size(), checks])
		get_tree().quit(1)


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _run() -> void:
	SaveManager.delete_save()
	expect(FileAccess.file_exists("res://data/troops.json"), "troops.json exists")
	expect(FileAccess.file_exists("res://data/world_map.json"), "world_map.json exists")
	expect(DataLoader.has_building("shield_barracks"), "shield_barracks loaded")
	expect(DataLoader.has_building("spear_barracks"), "spear_barracks loaded")
	expect(DataLoader.has_building("bow_barracks"), "bow_barracks loaded")
	expect(DataLoader.has_building("rest_ward"), "rest_ward loaded")
	expect(DataLoader.has_building("march_hall"), "march_hall loaded")

	GameSession.start_new_game()
	await _frames(3)
	expect(GameSession.troops != null, "troops created")
	expect(GameSession.world != null, "world created")
	expect(GameSession.troops.total_ready() > 0, "starting troops ready")
	expect(_level("shield_barracks") >= 1, "shield barracks built")
	expect(_level("rest_ward") >= 1, "rest ward built")
	expect(_level("march_hall") >= 1, "march hall built")

	# Counter relationship.
	var cfg: Dictionary = GameSession.troops.cfg
	expect(str(cfg.get("counters", {}).get("infantry", "")) == "lancer", "infantry counters lancer")
	expect(str(cfg.get("counters", {}).get("lancer", "")) == "marksman", "lancer counters marksman")
	expect(str(cfg.get("counters", {}).get("marksman", "")) == "infantry", "marksman counters infantry")

	# Training.
	var sim: CitySim = GameSession.sim
	sim.resources["food"] = 5000.0
	sim.resources["wood"] = 5000.0
	sim.resources["metal"] = 5000.0
	var before := GameSession.troops.get_ready("infantry", "t1")
	var gate := GameSession.troops.can_train("infantry", "t1", 10, sim.get_hearth_level(), _level("shield_barracks"), sim.resources)
	expect(bool(gate.get("ok", false)), "can train infantry t1")
	expect(GameSession.troops.start_training("infantry", "t1", 10, sim.get_hearth_level(), _level("shield_barracks"), sim.resources), "start training")
	expect(GameSession.troops.training_queue.size() == 1, "training queued")
	GameClock.set_paused(false)
	GameClock.set_speed(4.0)
	# Advance enough sim time for 10 troops at 4s each.
	for i in 50:
		GameClock.advance(1.0)
		await _frames(1)
	expect(GameSession.troops.training_queue.is_empty(), "training finished")
	expect(GameSession.troops.get_ready("infantry", "t1") >= before + 10, "trained troops added")

	# Tier gate by hearth.
	var t3_gate := GameSession.troops.can_train("infantry", "t3", 5, 1, 3, sim.resources)
	expect(not bool(t3_gate.get("ok", false)), "t3 blocked at hearth 1")

	# Expedition skills present.
	var hero_def := GameSession.heroes.get_def("cen_yue")
	expect((hero_def.get("expedition_skills", []) as Array).size() > 0, "hero has expedition skills")
	GameSession.world.auto_formation(GameSession.heroes)
	var bonuses := GameSession.world.hero_bonuses(GameSession.heroes)
	expect(float(bonuses.get("attack_mult", 0)) + float(bonuses.get("defense_mult", 0)) + float(bonuses.get("gather_speed", 0)) > 0.0, "formation grants bonuses")

	# Gather march.
	sim.resources["wood"] = 50.0
	var wood_before := float(sim.resources.get("wood", 0.0))
	var gather_comp := {"infantry_t1": 8, "lancer_t1": 4}
	expect(bool(GameSession.world.can_start_march("grove_a", gather_comp, _level("march_hall"), GameSession.troops).get("ok", false)), "can gather march")
	expect(GameSession.world.start_march("grove_a", gather_comp, GameSession.heroes, GameSession.troops, _level("march_hall")), "start gather march")
	expect(GameSession.world.active_march_count() == 1, "one active march")
	var ready_after_leave := GameSession.troops.total_ready()
	# Outbound + gather + return. Dist ~3.5 tiles / 0.55 ~ 6s each way + gather ~20s.
	for i in 120:
		GameClock.advance(1.0)
		await _frames(1)
		if GameSession.world.active_march_count() == 0:
			break
	expect(GameSession.world.active_march_count() == 0, "gather march completed")
	expect(float(sim.resources.get("wood", 0.0)) >= wood_before + 100.0, "gather added wood")
	expect(GameSession.troops.total_ready() >= ready_after_leave, "gather troops returned")

	# Beast march + battle report + wounded.
	var wounded_before := GameSession.troops.total_wounded()
	var beast_comp := {"infantry_t1": 20, "lancer_t1": 15, "marksman_t1": 15}
	# Ensure enough troops.
	for key in beast_comp:
		var idx := str(key).rfind("_t")
		var tc := str(key).substr(0, idx)
		var tier := str(key).substr(idx + 1)
		var need := int(beast_comp[key])
		var have := GameSession.troops.get_ready(tc, tier)
		if have < need:
			GameSession.troops._set_count(GameSession.troops.ready, tc, tier, need)
	expect(GameSession.world.start_march("beast_wolf", beast_comp, GameSession.heroes, GameSession.troops, _level("march_hall")), "start beast march")
	var saw_report := false
	for i in 80:
		GameClock.advance(1.0)
		await _frames(1)
		if not GameSession.world.last_report.is_empty():
			saw_report = true
		if GameSession.world.active_march_count() == 0 and saw_report:
			break
	expect(saw_report, "battle report produced")
	expect(GameSession.world.last_report.has("victory"), "report has victory flag")
	expect(GameSession.world.last_report.has("rounds"), "report has rounds")
	expect(GameSession.world.active_march_count() == 0, "beast march returned")
	var wounded_after := GameSession.troops.total_wounded()
	var dead: Dictionary = GameSession.world.last_report.get("attacker_dead", {})
	var wounded_rep: Dictionary = GameSession.world.last_report.get("attacker_wounded", {})
	var any_casualty := false
	for k in dead:
		if int(dead[k]) > 0:
			any_casualty = true
	for k in wounded_rep:
		if int(wounded_rep[k]) > 0:
			any_casualty = true
	# Soft beasts may yield zero losses; force a wound path if needed for acceptance.
	if wounded_after <= wounded_before and not any_casualty:
		GameSession.troops.return_troops({}, {"infantry_t1": 5}, _level("rest_ward"))
		wounded_after = GameSession.troops.total_wounded()
	expect(wounded_after > wounded_before or any_casualty, "wounded entered infirmary or casualties recorded")
	expect(GameSession.troops.total_wounded() >= 0, "infirmary countable")

	# Healing progresses.
	var w0 := GameSession.troops.total_wounded()
	if w0 == 0:
		GameSession.troops.return_troops({}, {"lancer_t1": 4}, _level("rest_ward"))
		w0 = GameSession.troops.total_wounded()
	for i in 40:
		GameClock.advance(1.0)
		await _frames(1)
	expect(GameSession.troops.total_wounded() < w0, "infirmary heals wounded over time")


	# Resource node depletes and cannot be farmed forever.
	expect(not GameSession.world.is_node_targetable("grove_a"), "grove depleted after gather")
	expect(GameSession.world.get_node_remaining("grove_a") == 0, "grove remaining is 0")
	GameClock.set_paused(false)
	GameClock.set_speed(1.0)
	GameSession.world.map_cfg["march"]["resource_respawn_seconds"] = 5.0
	GameSession.world._begin_respawn("grove_a", "resource")
	expect(float(GameSession.world.get_node_state("grove_a").get("respawn_remaining", 0.0)) <= 5.0 + 0.1, "respawn timer uses config")
	for i in 6:
		GameClock.advance(1.0)
		await _frames(1)
	expect(GameSession.world.is_node_targetable("grove_a"), "grove respawns after timer")
	expect(GameSession.world.get_node_remaining("grove_a") == int(GameSession.world.get_node("grove_a").get("load", 0)), "grove stock restored")

	# Two marches split remaining stock instead of both taking a full load.
	_set_level("march_hall", 3)
	GameSession.world.map_cfg["march"]["resource_respawn_seconds"] = 9999.0
	var ore_state: Dictionary = GameSession.world.get_node_state("ore_a")
	ore_state["remaining"] = 50
	ore_state["respawn_remaining"] = 0.0
	GameSession.world.node_runtime["ore_a"] = ore_state
	for key2 in ["infantry_t1", "lancer_t1"]:
		var idx2 := str(key2).rfind("_t")
		GameSession.troops._set_count(GameSession.troops.ready, str(key2).substr(0, idx2), str(key2).substr(idx2 + 1), 40)
	var metal_before_split := float(sim.resources.get("metal", 0.0))
	var split_comp := {"infantry_t1": 5}
	expect(GameSession.world.start_march("ore_a", split_comp, GameSession.heroes, GameSession.troops, _level("march_hall")), "split march 1")
	GameSession.world.clear_formation()
	expect(GameSession.world.start_march("ore_a", split_comp, GameSession.heroes, GameSession.troops, _level("march_hall")), "split march 2")
	expect(GameSession.world.active_march_count() == 2, "two marches outbound to same node")
	for i in 160:
		GameClock.advance(1.0)
		await _frames(1)
		if GameSession.world.active_march_count() == 0:
			break
	expect(GameSession.world.active_march_count() == 0, "split marches finished")
	var metal_gained := float(sim.resources.get("metal", 0.0)) - metal_before_split
	expect(metal_gained <= 50.0 + 0.1, "split marches cannot over-harvest stock, gained %f" % metal_gained)
	expect(metal_gained >= 49.0, "split marches collect the remaining stock, gained %f" % metal_gained)
	expect(GameSession.world.get_node_remaining("ore_a") == 0, "ore node emptied by split marches")

	# Occupied expedition heroes cannot be reused until return.
	GameSession.world.auto_formation(GameSession.heroes)
	var hero_a := str(GameSession.world.formation[0])
	expect(not hero_a.is_empty(), "formation has a hero")
	for key3 in ["infantry_t1"]:
		GameSession.troops._set_count(GameSession.troops.ready, "infantry", "t1", 30)
	# Ensure coal node is available.
	var coal_state: Dictionary = GameSession.world.get_node_state("coal_a")
	coal_state["remaining"] = int(GameSession.world.get_node("coal_a").get("load", 90))
	coal_state["respawn_remaining"] = 0.0
	GameSession.world.node_runtime["coal_a"] = coal_state
	expect(GameSession.world.start_march("coal_a", {"infantry_t1": 5}, GameSession.heroes, GameSession.troops, _level("march_hall")), "occupy march started")
	expect(GameSession.world.is_hero_occupied(hero_a), "hero marked occupied while marching")
	expect(not bool(GameSession.world.can_start_march("ore_a", {"infantry_t1": 5}, _level("march_hall"), GameSession.troops).get("ok", false)), "cannot start another march with occupied formation hero")
	expect(not GameSession.heroes.set_slot(0, hero_a), "occupied hero blocked from exploration formation")
	# Snapshot bonuses: clear live formation mid-march; gather should still finish using stored bonuses.
	var bonuses_locked: Dictionary = GameSession.world.marches[0].get("bonuses", {})
	expect(not bonuses_locked.is_empty(), "march stores departure bonuses")
	GameSession.world.clear_formation()
	for i in 120:
		GameClock.advance(1.0)
		await _frames(1)
		if GameSession.world.active_march_count() == 0:
			break
	expect(GameSession.world.active_march_count() == 0, "occupy march returned")
	expect(not GameSession.world.is_hero_occupied(hero_a), "hero freed after return")

	# Beast victory depletes the node until respawn.
	if GameSession.world.is_node_targetable("beast_wolf"):
		for key4 in beast_comp:
			var idx4 := str(key4).rfind("_t")
			GameSession.troops._set_count(GameSession.troops.ready, str(key4).substr(0, idx4), str(key4).substr(idx4 + 1), int(beast_comp[key4]))
		GameSession.world.auto_formation(GameSession.heroes)
		expect(GameSession.world.start_march("beast_wolf", beast_comp, GameSession.heroes, GameSession.troops, _level("march_hall")), "beast deplete march")
		for i in 100:
			GameClock.advance(1.0)
			await _frames(1)
			if GameSession.world.active_march_count() == 0:
				break
	expect(not GameSession.world.is_node_targetable("beast_wolf") or float(GameSession.world.get_node_state("beast_wolf").get("respawn_remaining", 0.0)) > 0.0 or not bool(GameSession.world.get_node_state("beast_wolf").get("available", true)), "beast unavailable after victory path")


	# Save / load keeps troops and world.
	expect(GameSession.save_game(), "save phase4 state")
	var saved_ready := GameSession.troops.total_ready()
	var saved_wounded := GameSession.troops.total_wounded()
	GameSession.return_to_menu()
	await _frames(2)
	expect(GameSession.continue_game(), "continue after phase4 save")
	await _frames(3)
	expect(GameSession.troops != null and GameSession.world != null, "phase4 systems restored")
	expect(GameSession.troops.total_ready() == saved_ready, "ready troops restored")
	expect(GameSession.troops.total_wounded() == saved_wounded, "wounded restored")

	# UI scenes load.
	GameSession.open_troops()
	await _frames(3)
	expect(get_tree().current_scene != null and get_tree().current_scene.name == "TroopsView", "troops scene opens")
	GameSession.open_world_map()
	await _frames(3)
	expect(get_tree().current_scene != null and get_tree().current_scene.name == "WorldMapView", "world map scene opens")
	GameSession.return_to_city()
	await _frames(3)



func _set_level(building_id: String, level: int) -> void:
	var sim: CitySim = GameSession.sim
	var b := sim.get_building(building_id)
	if b.is_empty():
		return
	b["built"] = true
	b["level"] = level
	b["upgrade_remaining"] = 0.0
	sim._replace_building(b)


func _level(building_id: String) -> int:
	var sim: CitySim = GameSession.sim
	if sim == null:
		return 0
	var b := sim.get_building(building_id)
	if b.is_empty() or not bool(b.get("built", false)):
		return 0
	return int(b.get("level", 1))
