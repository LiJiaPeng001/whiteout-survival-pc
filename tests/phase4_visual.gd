extends Node
## Screenshots for phase 4: training, world map, battle report.

const OUT_DIR := "/Users/chai-peng/Desktop/project/frosthold-screenshots/phase4"


func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	SaveManager.delete_save()
	GameSession.start_new_game()
	await _settle()

	var sim: CitySim = GameSession.sim
	sim.resources["food"] = 8000.0
	sim.resources["wood"] = 8000.0
	sim.resources["metal"] = 8000.0
	GameSession.troops.start_training("infantry", "t1", 10, sim.get_hearth_level(), 1, sim.resources)
	GameSession.troops.start_training("lancer", "t1", 5, sim.get_hearth_level(), 1, sim.resources)
	GameSession.open_troops()
	await _settle()
	await _shot("01_training.png")

	GameSession.world.auto_formation(GameSession.heroes)
	# Ensure troops for marches.
	GameSession.troops._set_count(GameSession.troops.ready, "infantry", "t1", 40)
	GameSession.troops._set_count(GameSession.troops.ready, "lancer", "t1", 30)
	GameSession.troops._set_count(GameSession.troops.ready, "marksman", "t1", 30)
	GameSession.open_world_map()
	await _settle()
	var view := get_tree().current_scene
	view._selected_node = "grove_a"
	view._update_detail()
	await _settle()
	await _shot("02_world_map.png")

	view._selected_node = "beast_wolf"
	view._update_detail()
	# Pre-fill allocation spins.
	for key in view._spin:
		var spin: SpinBox = view._spin[key]
		if str(key).begins_with("infantry"):
			spin.value = 20
		elif str(key).begins_with("lancer"):
			spin.value = 15
		elif str(key).begins_with("marksman"):
			spin.value = 15
	view._on_march()
	# Fast-forward until report exists.
	GameClock.set_paused(false)
	GameClock.set_speed(4.0)
	for i in 100:
		GameClock.advance(1.0)
		await get_tree().process_frame
		if not GameSession.world.last_report.is_empty():
			break
	view._show_report(GameSession.world.last_report)
	await _settle()
	await _shot("03_battle_report.png")

	# Ensure wounded visible on troops screen.
	if GameSession.troops.total_wounded() == 0:
		GameSession.troops.return_troops({}, {"infantry_t1": 6}, 1)
	GameSession.open_troops()
	await _settle()
	await _shot("04_infirmary.png")

	print("PHASE4_VISUAL: wrote screenshots to %s" % OUT_DIR)
	get_tree().quit(0)


func _settle() -> void:
	for i in 10:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	var path := "%s/%s" % [OUT_DIR, name]
	var err := img.save_png(path)
	if err != OK:
		push_error("Failed to save %s: %s" % [path, error_string(err)])
	print("SHOT %s" % path)
