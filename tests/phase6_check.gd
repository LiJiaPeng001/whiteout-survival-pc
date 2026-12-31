extends Node
## Phase 6 checks: settings, shortcuts, beginner guide, save compatibility,
## error handling and a frame-time sample.

var failures: PackedStringArray = []
var checks := 0
const SETTINGS_PATH := "user://settings.json"


func _ready() -> void:
	await get_tree().process_frame
	await _run()
	if failures.is_empty():
		print("PHASE6_CHECK: PASS (%d checks)" % checks)
		get_tree().quit(0)
	else:
		for f in failures:
			print("PHASE6_CHECK FAIL: %s" % f)
		print("PHASE6_CHECK: FAIL (%d of %d checks failed)" % [failures.size(), checks])
		get_tree().quit(1)


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _is_city(scene: Node) -> bool:
	return scene != null and (scene.name == "CityView" or scene.name == "City")


func _key(code: Key, meta: bool = false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	e.meta_pressed = meta
	return e


func _press(code: Key, meta: bool = false) -> void:
	Input.parse_input_event(_key(code, meta))
	await _frames(3)


func _run() -> void:
	var settings_backup := ""
	var had_settings := FileAccess.file_exists(SETTINGS_PATH)
	if had_settings:
		settings_backup = FileAccess.get_file_as_string(SETTINGS_PATH)
	SaveManager.delete_save()

	# --- Settings: volume ---
	SettingsManager.set_volume("master", 0.5)
	SettingsManager.set_volume("music", 0.25)
	SettingsManager.set_volume("sfx", 0.0)
	expect(AudioServer.get_bus_index("Music") >= 0, "music bus exists")
	expect(AudioServer.get_bus_index("SFX") >= 0, "sfx bus exists")
	var master := AudioServer.get_bus_index("Master")
	expect(absf(AudioServer.get_bus_volume_db(master) - linear_to_db(0.5)) < 0.01, "master volume applied to audio bus")
	expect(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "zero sfx volume mutes the sfx bus")
	var stored: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	expect(typeof(stored) == TYPE_DICTIONARY and is_equal_approx(float(stored.get("music_volume", -1)), 0.25), "volume saved to settings file")
	SettingsManager.music_volume = 1.0
	SettingsManager.load_settings()
	expect(is_equal_approx(SettingsManager.music_volume, 0.25), "volume reloads from settings file")
	SettingsManager.set_volume("master", 0.8)
	SettingsManager.set_volume("music", 0.6)
	SettingsManager.set_volume("sfx", 0.8)

	# --- Audio is generated in code ---
	expect(AudioManager._sfx.size() == 4, "four synthesized sound effects")
	var click: AudioStreamWAV = AudioManager._sfx.get("click")
	expect(click != null and click.data.size() > 100, "click sound has samples")
	var amb: AudioStreamWAV = AudioManager._music.stream
	expect(amb != null and amb.loop_mode == AudioStreamWAV.LOOP_FORWARD and amb.data.size() > 1000, "ambience loop generated")

	# --- Settings panel ---
	DesktopShell.open_settings()
	await _frames(2)
	expect(DesktopShell.is_settings_open(), "settings overlay opens")
	var panel: Node = DesktopShell._panel
	expect(panel.find_child("Volume_master", true, false) != null, "settings panel has master volume slider")
	expect(panel.find_child("ResolutionOption", true, false) != null, "settings panel has resolution option")
	expect(panel.find_child("FullscreenCheck", true, false) != null, "settings panel has fullscreen toggle")
	var labels := _collect_text(panel)
	expect(labels.contains("快捷键") and labels.contains("F11"), "settings panel lists shortcuts")
	await _press(KEY_ESCAPE)
	expect(not DesktopShell.is_settings_open(), "Esc closes settings overlay")
	await _press(KEY_F2)
	expect(DesktopShell.is_settings_open(), "F2 opens settings overlay")
	await _press(KEY_F2)
	expect(not DesktopShell.is_settings_open(), "F2 closes settings overlay")

	# --- Beginner guide on a new game ---
	GameSession.start_new_game()
	await _frames(4)
	var city := get_tree().current_scene
	expect(_is_city(city), "new game opens city")
	var guide: Node = city.find_child("TutorialPanel", true, false)
	expect(guide != null and guide.visible, "guide shows on a new game")
	expect(not bool(GameSession.tutorial.get("done", true)), "new game starts with guide not done")
	if guide != null:
		var next := guide.find_child("GuideNext", true, false) as Button
		next.pressed.emit()
		await _frames(2)
		expect(guide.step == 1, "guide advances to step 2")
		expect(int(GameSession.tutorial.get("step", -1)) == 1, "guide step recorded")
		GameSession.save_game()
		var raw := SaveManager.read_save()
		expect(typeof(raw.get("tutorial")) == TYPE_DICTIONARY and int(raw["tutorial"].get("step", -1)) == 1, "guide progress saved")
		var skip := guide.find_child("GuideSkip", true, false) as Button
		skip.pressed.emit()
		await _frames(2)
		expect(not guide.visible, "skip hides the guide")
		expect(bool(GameSession.tutorial.get("done", false)), "skip marks guide done")
	await _press(KEY_F1)
	expect(guide != null and guide.visible, "F1 reopens the guide")
	await _press(KEY_ESCAPE)
	expect(guide != null and not guide.visible, "Esc closes the guide")
	expect(_is_city(get_tree().current_scene), "Esc on guide does not leave the city")

	# --- City shortcuts ---
	GameClock.set_paused(false)
	await _press(KEY_SPACE)
	expect(GameClock.paused, "Space pauses")
	await _press(KEY_SPACE)
	expect(not GameClock.paused, "Space resumes")
	GameClock.set_speed(1.0)
	await _press(KEY_TAB)
	expect(is_equal_approx(GameClock.speed, 2.0), "Tab cycles speed")
	GameClock.set_speed(1.0)
	var map: Control = get_tree().current_scene.get_node("%CityMap")
	await _press(KEY_EQUAL)
	expect(map.get_zoom() > 1.0, "+ zooms in, got %f" % map.get_zoom())
	await _press(KEY_MINUS)
	await _press(KEY_MINUS)
	expect(map.get_zoom() < 1.0, "- zooms out, got %f" % map.get_zoom())
	await _press(KEY_HOME)
	expect(is_equal_approx(map.get_zoom(), 1.0), "Home resets zoom")
	GameSession.resources["wood"] = 321.0
	await _press(KEY_F5)
	expect(absf(float(SaveManager.read_save().get("city", {}).get("resources", {}).get("wood", 0.0)) - 321.0) < 1.0, "F5 saves")
	GameSession.resources["wood"] = 322.0
	await _press(KEY_S, true)
	expect(absf(float(SaveManager.read_save().get("city", {}).get("resources", {}).get("wood", 0.0)) - 322.0) < 1.0, "Cmd+S saves")

	await _press(KEY_H)
	expect(get_tree().current_scene.name != "CityView", "H leaves city for heroes")
	await _press(KEY_T)
	expect(str(get_tree().current_scene.name).to_lower().contains("troop"), "T opens troops, got %s" % get_tree().current_scene.name)
	await _press(KEY_R)
	expect(str(get_tree().current_scene.name).to_lower().contains("research"), "R opens research, got %s" % get_tree().current_scene.name)
	await _press(KEY_Q)
	expect(str(get_tree().current_scene.name).to_lower().contains("quest"), "Q opens quests, got %s" % get_tree().current_scene.name)
	await _press(KEY_W)
	expect(str(get_tree().current_scene.name).to_lower().contains("world"), "W opens world map, got %s" % get_tree().current_scene.name)
	await _press(KEY_F1)
	await _frames(3)
	expect(_is_city(get_tree().current_scene), "F1 from another screen returns to city")
	var guide2: Node = get_tree().current_scene.find_child("TutorialPanel", true, false)
	expect(guide2 != null and guide2.visible, "F1 from another screen opens the guide")
	await _press(KEY_ESCAPE)

	# --- Save compatibility: older save without tutorial counts as done ---
	var old := SaveManager.read_save()
	old.erase("tutorial")
	SaveManager.write_save(old)
	GameSession.return_to_menu()
	await _frames(3)
	expect(GameSession.continue_game(), "older save loads")
	await _frames(4)
	expect(bool(GameSession.tutorial.get("done", false)), "older save does not force the guide")
	var guide3: Node = get_tree().current_scene.find_child("TutorialPanel", true, false)
	expect(guide3 != null and not guide3.visible, "guide hidden for older save")
	expect(int(SaveManager.read_save().get("save_version", 0)) == 4, "save version stays 4")

	# --- Error handling: damaged main save falls back to backup ---
	GameSession.save_game()
	GameSession.save_game()
	expect(FileAccess.file_exists(SaveManager.BACKUP_PATH), "backup save kept")
	var f := FileAccess.open(SaveManager.SAVE_PATH, FileAccess.WRITE)
	f.store_string("{ this is not json")
	f.close()
	var recovered := SaveManager.read_save()
	expect(not recovered.is_empty() and SaveManager.loaded_from_backup, "damaged save loads from backup")
	GameSession.return_to_menu()
	await _frames(3)
	expect(GameSession.continue_game(), "continue works from backup")
	await _frames(3)
	expect(_is_city(get_tree().current_scene), "backup leads to city")
	# Damaged save with no backup is reported and kept aside on new game.
	SaveManager.delete_save()
	f = FileAccess.open(SaveManager.SAVE_PATH, FileAccess.WRITE)
	f.store_string("garbage")
	f.close()
	expect(SaveManager.read_save().is_empty() and not SaveManager.last_load_error.is_empty(), "damaged save without backup reports an error")
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	await _frames(2)
	expect(menu.get_node("%ContinueButton").disabled, "continue disabled for unreadable save")
	expect(str(menu.get_node("%StatusLabel").text).contains("损坏"), "menu explains damaged save")
	menu.queue_free()
	await _frames(1)
	GameSession.start_new_game()
	await _frames(3)
	expect(FileAccess.file_exists(SaveManager.BROKEN_PATH), "damaged save kept aside when starting a new game")
	expect(SaveManager.read_save().size() > 0, "new game save is readable")
	DirAccess.remove_absolute(SaveManager.BROKEN_PATH)

	# --- Performance sample on the city ---
	var city2 := get_tree().current_scene
	var detail: Control = city2.get_node("%DetailPanel")
	city2._on_building_selected("lumber_camp")
	await _frames(2)
	var assign: Node = city2.get_node("%AssignBox")
	var first_child := assign.get_child(0) if assign.get_child_count() > 0 else null
	await _frames(20)
	var same := assign.get_child_count() == 0 or assign.get_child(0) == first_child
	expect(detail.visible and same, "detail panel does not rebuild every frame")
	var worst := 0.0
	var total := 0.0
	var samples := 120
	for i in samples:
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		total += ms
		worst = maxf(worst, ms)
	print("PHASE6_PERF city avg frame %.2f ms, worst %.2f ms, nodes %d" % [total / samples, worst, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	expect(total / samples < 33.0, "average city frame under 33 ms, got %.2f" % (total / samples))

	SaveManager.delete_save()
	if had_settings:
		var out := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
		out.store_string(settings_backup)
		out.close()
	elif FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)
	SettingsManager.load_settings()


func _collect_text(node: Node) -> String:
	var text := ""
	if node is Label or node is Button:
		text += str(node.get("text")) + "\n"
	for child in node.get_children():
		text += _collect_text(child)
	return text
