extends Node
## Headless full-flow smoke: menu, city UI layout, systems, screens, save/load.

var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	await get_tree().process_frame
	await _run()
	if failures.is_empty():
		print("FLOW_REVIEW: PASS (%d checks)" % checks)
		get_tree().quit(0)
	else:
		for f in failures:
			print("FLOW_REVIEW FAIL: %s" % f)
		print("FLOW_REVIEW: FAIL (%d of %d checks failed)" % [failures.size(), checks])
		get_tree().quit(1)


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _run() -> void:
	SaveManager.delete_save()
	expect(DataLoader.load_errors.is_empty(), "data load: %s" % str(DataLoader.load_errors))

	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	await _frames(4)
	var menu := get_tree().current_scene
	expect(menu != null and menu.name == "MainMenu", "main menu scene")
	expect(menu.get_node("%ContinueButton").disabled, "continue disabled with no save")
	expect(menu.get_node("%NewGameButton") != null, "new game button")
	expect(menu.get_node("%SettingsButton") != null, "settings button")
	expect(menu.get_node("%QuitButton") != null, "quit button")

	GameSession.start_new_game()
	await _frames(8)
	var city := get_tree().current_scene
	expect(city != null and city.name == "CityView", "city after new game, got %s" % (city.name if city else "null"))
	expect(GameSession.active, "session active")
	expect(GameSession.sim != null, "sim exists")

	var resource_bar := city.get_node_or_null("%ResourceBar")
	expect(resource_bar != null, "resource bar")
	if resource_bar != null:
		expect(resource_bar.get_child_count() == DataLoader.resources.size(), "resource-only child count %d" % resource_bar.get_child_count())
	var action := city.get_node_or_null("TopBar/TopMargin/TopColumn/ActionRow")
	expect(action != null, "ActionRow exists")
	for button_name in ["Open_research", "Open_quests", "AttendanceButton", "AutoAssignButton", "GuideButton", "SettingsButton"]:
		expect(action != null and action.get_node_or_null(button_name) != null, "ActionRow has %s" % button_name)
	var day := city.get_node_or_null("%DayLabel") as Label
	expect(day != null and day.text.contains("第") and day.text.contains("天"), "day label text '%s'" % (day.text if day else ""))
	var top_bar := city.get_node_or_null("TopBar") as Control
	expect(top_bar != null and top_bar.offset_bottom >= 149.0, "taller top bar")

	var cmap = city.get("city_map")
	expect(cmap != null, "city map")
	if cmap != null and cmap.has_method("zoom_center"):
		cmap.reset_view()
		cmap.zoom_center(10.0)
		var world = cmap.get("_world")
		if world != null:
			expect(float(world.get("_distance")) >= 15.9 and float(world.get("_distance")) <= 16.1, "zoom near clamp %s" % str(world.get("_distance")))
			cmap.zoom_center(0.01)
			expect(float(world.get("_distance")) >= 31.9 and float(world.get("_distance")) <= 32.1, "zoom far clamp %s" % str(world.get("_distance")))
			if world.has_method("_clamp_pivot"):
				world.set("_pivot", Vector3(100, 0, 100))
				world.call("_clamp_pivot")
				var p: Vector3 = world.get("_pivot")
				expect(absf(p.x) <= 18.01 and absf(p.z) <= 18.01, "pan clamp %s" % str(p))
			cmap.reset_view()

	if city.has_method("_on_building_selected"):
		city.call("_on_building_selected", "hearth")
		await get_tree().create_timer(0.35).timeout
		var panel: Control = city.get("detail_panel")
		expect(panel != null and panel.visible, "hearth detail visible")
		expect(bool(city.get("_detail_open")), "detail open flag")
		if city.has_method("_hide_detail"):
			city.call("_hide_detail")
			await get_tree().create_timer(0.5).timeout
			expect(not bool(city.get("_detail_open")), "detail closed flag")
			expect(panel != null and not panel.visible, "detail hidden after animation")

	var sim: CitySim = GameSession.sim
	sim.set_hearth_on(true)
	sim.set_hearth_max_power(true)
	expect(sim.hearth_max_power, "max power on")
	sim.set_hearth_on(false)
	expect(not sim.hearth_max_power, "max power clears when hearth off")
	var assigned := sim.auto_assign_workers()
	expect(assigned >= 0, "auto assign returns count")
	GameClock.toggle_pause()
	expect(GameClock.paused, "paused")
	GameClock.cycle_speed()
	GameClock.toggle_pause()

	GameSession.open_heroes("heroes")
	await _frames(4)
	expect(get_tree().current_scene != null and get_tree().current_scene.name == "HeroesView", "heroes screen")
	GameSession.open_heroes("recruit")
	await _frames(3)
	GameSession.open_heroes("exploration")
	await _frames(3)
	GameSession.open_troops()
	await _frames(4)
	expect(get_tree().current_scene != null and get_tree().current_scene.name == "TroopsView", "troops screen")
	GameSession.open_world_map()
	await _frames(4)
	expect(get_tree().current_scene != null and get_tree().current_scene.name == "WorldMapView", "world map")
	GameSession.open_research()
	await _frames(4)
	expect(get_tree().current_scene != null and get_tree().current_scene.name == "ResearchView", "research")
	GameSession.open_quests("chapter")
	await _frames(4)
	expect(get_tree().current_scene != null and get_tree().current_scene.name == "QuestsView", "quests")
	GameSession.open_quests("attendance")
	await _frames(3)
	GameSession.return_to_city()
	await _frames(6)
	city = get_tree().current_scene
	expect(city != null and city.name == "CityView", "back to city")

	expect(GameSession.attendance != null, "attendance board")
	expect(GameSession.beacon != null, "beacon board")
	expect(GameSession.research != null, "research lab")
	expect(GameSession.quests != null, "quest board")
	expect(GameSession.troops != null, "troops")
	expect(GameSession.heroes != null, "heroes")
	expect(GameSession.world != null, "world march system")
	var saved_probe := GameSession.save_game()
	expect(saved_probe, "manual save")
	expect(SaveManager.has_save(), "save exists")

	GameSession.return_to_menu()
	await _frames(4)
	menu = get_tree().current_scene
	expect(menu != null and menu.name == "MainMenu", "return menu")
	expect(not menu.get_node("%ContinueButton").disabled, "continue enabled")
	expect(GameSession.continue_game(), "continue")
	await _frames(6)
	expect(GameSession.loaded_from_save, "loaded from save")
	expect(get_tree().current_scene != null and get_tree().current_scene.name == "CityView", "continue to city")

	DesktopShell.open_settings()
	await _frames(3)
	expect(DesktopShell.is_settings_open(), "settings open")
	DesktopShell.close_settings()
	await _frames(2)
	expect(not DesktopShell.is_settings_open(), "settings closed")

	print("FLOW_REVIEW notices ok")
