extends Node
## Headless phase 2 checks for the city survival loop.
##
## Run with:
##   Godot --headless --path . res://tests/phase2_check.tscn

var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	await get_tree().process_frame
	await _run()
	if failures.is_empty():
		print("PHASE2_CHECK: PASS (%d checks)" % checks)
		get_tree().quit(0)
	else:
		for f in failures:
			print("PHASE2_CHECK FAIL: %s" % f)
		print("PHASE2_CHECK: FAIL (%d of %d checks failed)" % [failures.size(), checks])
		get_tree().quit(1)


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func _run() -> void:
	SaveManager.delete_save()
	expect(DataLoader.load_errors.is_empty(), "data loaded: %s" % str(DataLoader.load_errors))
	expect(DataLoader.has_building("hearth"), "hearth definition exists")
	expect(FileAccess.file_exists("res://data/survivors.json"), "survivors.json exists")
	expect(FileAccess.file_exists("res://data/weather.json"), "weather.json exists")

	GameSession.start_new_game()
	await get_tree().process_frame
	await get_tree().process_frame

	var sim: CitySim = GameSession.sim
	expect(sim != null, "sim created")
	expect(sim.get_hearth_level() == 1, "hearth starts at 1")
	expect(sim.survivors.size() == 4, "4 starting survivors, got %d" % sim.survivors.size())
	expect(sim.count_survivors("working") >= 4, "starters assigned to work")
	expect(bool(sim.get_building("hearth").get("built", false)), "hearth built")
	expect(bool(sim.get_building("lumber_camp").get("built", false)), "lumber camp built")
	expect(not bool(sim.get_building("fuel_pit").get("built", false)), "fuel pit locked at start")
	expect(sim.hearth_on, "hearth starts on")
	expect(float(sim.resources.get("fuel", 0.0)) > 0.0, "starting fuel > 0")

	# Production and fuel burn over simulated time.
	var wood0 := float(sim.resources.get("wood", 0.0))
	var fuel0 := float(sim.resources.get("fuel", 0.0))
	GameClock.set_speed(4.0)
	GameClock.set_paused(false)
	for i in 120:
		GameClock.advance(0.25)
	var wood1 := float(sim.resources.get("wood", 0.0))
	var fuel1 := float(sim.resources.get("fuel", 0.0))
	expect(wood1 > wood0, "wood produced (%s -> %s)" % [wood0, wood1])
	expect(fuel1 < fuel0, "fuel burned (%s -> %s)" % [fuel0, fuel1])

	# Upgrade hearth with granted resources.
	for rid in ["food", "wood", "fuel", "metal"]:
		sim.resources[rid] = 5000.0
	var gate := sim.can_upgrade("hearth")
	expect(bool(gate.get("ok", false)), "can upgrade hearth: %s" % str(gate.get("reason", "")))
	expect(sim.start_upgrade("hearth"), "start hearth upgrade")
	expect(not sim.build_queue_uid.is_empty(), "build queue occupied")
	var blocked := sim.can_upgrade("lumber_camp")
	expect(not bool(blocked.get("ok", false)), "second upgrade blocked while queue busy")
	var remain0 := float(sim.get_building("hearth").get("upgrade_remaining", 0.0))
	expect(remain0 > 0.0, "upgrade timer running")
	for i in 400:
		GameClock.advance(0.5)
		if sim.build_queue_uid.is_empty():
			break
	expect(sim.build_queue_uid.is_empty(), "hearth upgrade finished")
	expect(sim.get_hearth_level() == 2, "hearth reached level 2, got %d" % sim.get_hearth_level())

	# Building unlocked by hearth level 2 can be constructed.
	expect(sim.start_upgrade("fuel_pit"), "start fuel pit construction")
	for i in 400:
		GameClock.advance(0.5)
		if sim.build_queue_uid.is_empty():
			break
	expect(bool(sim.get_building("fuel_pit").get("built", false)), "fuel pit built")

	# Another hearth upgrade for acceptance "several levels".
	for rid in ["food", "wood", "fuel", "metal"]:
		sim.resources[rid] = 8000.0
	expect(sim.start_upgrade("hearth"), "start hearth level 3")
	for i in 500:
		GameClock.advance(0.5)
		if sim.build_queue_uid.is_empty():
			break
	expect(sim.get_hearth_level() == 3, "hearth reached level 3, got %d" % sim.get_hearth_level())

	# Blizzard pressure: force a blizzard and confirm temperature drops / demand rises.
	sim.blizzard_remaining = 60.0
	sim.weather_id = "blizzard"
	var demand_storm := sim.heat_demand()
	sim.blizzard_remaining = 0.0
	sim.weather_id = "clear"
	var demand_clear := sim.heat_demand()
	expect(demand_storm > demand_clear, "blizzard raises heat demand (%s > %s)" % [demand_storm, demand_clear])

	# Cold sickness: extinguish hearth and chill.
	sim.set_hearth_on(false)
	sim.temperature = -20.0
	var sick0 := sim.count_survivors("sick")
	for i in 80:
		GameClock.advance(0.5)
	var sick1 := sim.count_survivors("sick")
	expect(sick1 > sick0, "cold causes sickness (%d -> %d)" % [sick0, sick1])

	# Clinic helps recovery once built and warm again.
	for rid in ["food", "wood", "fuel", "metal"]:
		sim.resources[rid] = 8000.0
	sim.set_hearth_on(true)
	sim.temperature = 8.0
	if not bool(sim.get_building("infirmary_hut").get("built", false)):
		expect(sim.start_upgrade("infirmary_hut"), "build clinic")
		for i in 400:
			GameClock.advance(0.5)
			if sim.build_queue_uid.is_empty():
				break
	expect(bool(sim.get_building("infirmary_hut").get("built", false)), "clinic built")
	var sick_before_heal := sim.count_survivors("sick")
	for i in 200:
		GameClock.advance(0.5)
	var sick_after := sim.count_survivors("sick")
	expect(sick_after < sick_before_heal or sick_before_heal == 0, "clinic recovers sick (%d -> %d)" % [sick_before_heal, sick_after])


	# Clinic beds are allocated to individual sick survivors.
	var beds_now := sim.get_clinic_beds()
	expect(beds_now >= 1, "clinic has beds")
	var sick_target := beds_now + 2
	for i in sim.survivors.size():
		var s: Dictionary = sim.survivors[i]
		if i < sick_target:
			s["state"] = "sick"
			s["sick_progress"] = 1.0
			s["assigned_building"] = ""
		sim.survivors[i] = s
	var sick_n := sim.count_survivors("sick")
	expect(sick_n > beds_now, "more sick than clinic beds (%d > %d)" % [sick_n, beds_now])
	# Short tick so nobody fully recovers yet.
	for i in 3:
		GameClock.advance(1.0)
	var bed_prog := -1.0
	var overflow_prog := -1.0
	var idx_sick := 0
	for s3 in sim.survivors:
		if str(s3.get("state", "")) != "sick":
			continue
		var prog := float(s3.get("sick_progress", 1.0))
		if idx_sick == 0:
			bed_prog = prog
		if idx_sick == beds_now:
			overflow_prog = prog
		idx_sick += 1
	expect(bed_prog >= 0.0 and overflow_prog >= 0.0, "still have bedded and overflow sick")
	expect(bed_prog < overflow_prog, "bedded sick progress lower (faster heal) than overflow %s vs %s" % [str(bed_prog), str(overflow_prog)])

	var temp_label := sim.get_temperature_label()
	expect(not ("°" in temp_label), "heat surplus label has no degree sign")
	expect(temp_label.length() > 0, "heat surplus label non-empty")

	# Recruit.
	var beds := sim.get_beds()
	while sim.survivors.size() < beds:
		var before := sim.survivors.size()
		if not sim.recruit_survivor():
			break
		expect(sim.survivors.size() == before + 1, "recruit increases count")
	expect(not sim.recruit_survivor(), "recruit blocked when beds full")

	# Save / reload preserves phase 2 state.
	var hearth_level := sim.get_hearth_level()
	var survivor_count := sim.survivors.size()
	var wood_saved := float(sim.resources.get("wood", 0.0))
	expect(GameSession.save_game(), "save ok")
	GameSession.active = false
	GameClock.stop()
	expect(GameSession.load_game(), "reload ok")
	var sim2: CitySim = GameSession.sim
	expect(sim2.get_hearth_level() == hearth_level, "reloaded hearth level")
	expect(sim2.survivors.size() == survivor_count, "reloaded survivors")
	expect(is_equal_approx(float(sim2.resources.get("wood", 0.0)), wood_saved), "reloaded wood")
	expect(bool(sim2.get_building("fuel_pit").get("built", false)), "reloaded fuel pit built")

	# City scene boots with map.
	GameSession.active = true
	GameClock.start()
	get_tree().change_scene_to_file("res://scenes/city.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var city := get_tree().current_scene
	expect(city != null, "city scene loaded")
	expect(city.get_node_or_null("%CityMap") != null, "city map present")
	expect(city.get_node_or_null("%DayLabel") != null, "day label present")
	expect(city.get_node_or_null("%DetailPanel") != null, "detail panel present")
