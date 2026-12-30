extends Node
## Headless phase 1 checks.
##
## Run with:
##   Godot --headless --path . res://tests/phase1_check.tscn -- --mode=fresh
##   Godot --headless --path . res://tests/phase1_check.tscn -- --mode=reload
##
## "fresh" deletes any save, starts a new game, advances the clock, checks
## pause and speed, and saves. "reload" starts a new process and checks that
## the save written by "fresh" is restored.

var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	var mode := "fresh"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.trim_prefix("--mode=")
	await get_tree().process_frame
	match mode:
		"fresh":
			await _run_fresh()
		"reload":
			await _run_reload()
		_:
			failures.append("unknown mode %s" % mode)
	if failures.is_empty():
		print("PHASE1_CHECK %s: PASS (%d checks)" % [mode, checks])
		get_tree().quit(0)
	else:
		for f in failures:
			print("PHASE1_CHECK FAIL: %s" % f)
		print("PHASE1_CHECK %s: FAIL (%d of %d checks failed)" % [mode, failures.size(), checks])
		get_tree().quit(1)


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _run_fresh() -> void:
	SaveManager.delete_save()
	expect(DataLoader.load_errors.is_empty(), "data files loaded without errors: %s" % str(DataLoader.load_errors))
	expect(DataLoader.resources.size() == 4, "4 resources loaded, got %d" % DataLoader.resources.size())
	expect(DataLoader.buildings.size() >= 1, "buildings loaded, got %d" % DataLoader.buildings.size())
	expect(DataLoader.has_building("hearth"), "core building definition exists")
	for b in DataLoader.buildings:
		var produced := str(b.get("produces", ""))
		expect(produced.is_empty() or DataLoader.has_resource(produced), "building %s produces known resource" % b.get("id"))

	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	await _frames(2)
	expect(menu.get_node("%ContinueButton").disabled, "continue disabled when there is no save")
	menu.queue_free()
	await _frames(1)

	GameSession.start_new_game()
	await _frames(3)
	var city := get_tree().current_scene
	expect(city != null and city.name == "City", "new game switches to the city scene")
	expect(GameSession.active, "session active in city")
	expect(SaveManager.has_save(), "new game writes a save")
	expect(GameSession.buildings.is_empty(), "city starts with no buildings")
	if city != null and city.name == "City":
		expect(city.get_node("%ResourceBar").get_child_count() == DataLoader.resources.size(), "resource bar shows every resource")
		expect(city.get_node("%BuildingList").get_child_count() == DataLoader.buildings.size(), "building list shows every definition")
		expect(city.get_node("%LoadNotice").text == "新的营地", "new game notice shown")

	# Clock: runs, pauses, speeds up.
	GameClock.set_paused(false)
	GameClock.set_speed(1.0)
	var t0 := GameClock.sim_seconds
	GameClock.advance(2.0)
	expect(is_equal_approx(GameClock.sim_seconds - t0, 2.0), "clock advances at 1x")
	GameClock.set_paused(true)
	t0 = GameClock.sim_seconds
	GameClock.advance(5.0)
	expect(is_equal_approx(GameClock.sim_seconds, t0), "paused clock does not advance")
	GameClock.set_paused(false)
	GameClock.cycle_speed()
	expect(is_equal_approx(GameClock.speed, 2.0), "speed cycles to 2x")
	t0 = GameClock.sim_seconds
	GameClock.advance(2.0)
	expect(is_equal_approx(GameClock.sim_seconds - t0, 4.0), "clock advances twice as fast at 2x")
	GameClock.cycle_speed()
	expect(is_equal_approx(GameClock.speed, 4.0), "speed cycles to 4x")
	GameClock.cycle_speed()
	expect(is_equal_approx(GameClock.speed, 1.0), "speed cycles back to 1x")

	# Let real frames advance the clock too.
	var before := GameClock.sim_seconds
	await get_tree().create_timer(0.5).timeout
	expect(GameClock.sim_seconds > before, "clock advances through _process")

	# Set a recognizable state and save it.
	GameClock.sim_seconds = 1000.0
	GameClock.set_speed(2.0)
	GameClock.set_paused(true)
	GameSession.resources["wood"] = 333.0
	expect(GameSession.save_game(), "manual save succeeds")
	var saved := SaveManager.read_save()
	expect(int(saved.get("save_version", 0)) == 1, "save has version 1")
	print("PHASE1_CHECK save path: %s" % SaveManager.get_save_location())

	# Return to menu, then continue, within the same process.
	GameSession.return_to_menu()
	await _frames(3)
	expect(get_tree().current_scene != null and get_tree().current_scene.name == "MainMenu", "return to menu switches scene")
	expect(not get_tree().current_scene.get_node("%ContinueButton").disabled, "continue enabled after a save exists")
	expect(GameSession.continue_game(), "continue loads the save")
	await _frames(3)
	expect(get_tree().current_scene.name == "City", "continue opens the city")
	expect(is_equal_approx(GameClock.sim_seconds, 1000.0), "clock restored after continue")
	expect(GameClock.paused, "pause state restored after continue")
	expect(is_equal_approx(GameClock.speed, 2.0), "speed restored after continue")
	expect(is_equal_approx(float(GameSession.resources.get("wood", 0.0)), 333.0), "resources restored after continue")


func _run_reload() -> void:
	expect(SaveManager.has_save(), "save from previous run exists")
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	await _frames(2)
	expect(not menu.get_node("%ContinueButton").disabled, "continue enabled on relaunch")
	menu.queue_free()
	await _frames(1)
	expect(GameSession.continue_game(), "continue loads save on relaunch")
	await _frames(3)
	var city := get_tree().current_scene
	expect(city != null and city.name == "City", "relaunch opens the city")
	expect(GameSession.loaded_from_save, "session reports it loaded from save")
	expect(is_equal_approx(GameClock.sim_seconds, 1000.0), "clock restored on relaunch, got %f" % GameClock.sim_seconds)
	expect(GameClock.paused, "pause restored on relaunch")
	expect(is_equal_approx(GameClock.speed, 2.0), "speed restored on relaunch")
	expect(is_equal_approx(float(GameSession.resources.get("wood", 0.0)), 333.0), "wood restored on relaunch")
	if city != null and city.name == "City":
		expect(city.get_node("%LoadNotice").text == "已读取上次存档", "loaded notice shown")
		var wood_label := ""
		for child in city.get_node("%ResourceBar").get_children():
			if (child as Label).text.begins_with("木材"):
				wood_label = (child as Label).text
		expect(wood_label == "木材 333", "resource bar shows restored wood, got '%s'" % wood_label)
