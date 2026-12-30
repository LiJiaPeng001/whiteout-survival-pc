extends Node
## Screenshots for phase 5: city entries, research, quests.

const OUT_DIR := "/Users/chai-peng/Desktop/project/frosthold-screenshots/phase5"


func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	SaveManager.delete_save()
	GameSession.start_new_game()
	await _settle()
	var sim: CitySim = GameSession.sim
	sim.resources["food"] = 3000.0
	sim.resources["wood"] = 3000.0
	sim.resources["fuel"] = 1500.0
	sim.resources["metal"] = 800.0
	for i in 2:
		sim.start_upgrade("hearth")
		_advance(400.0)
	sim.start_upgrade("study_hall")
	_advance(400.0)
	var lab: ResearchLab = GameSession.research
	lab.start_research("build_craft", sim)
	_advance(20.0)
	GameSession.return_to_city()
	await _settle()
	await _shot("01_city_entries.png")

	GameSession.open_research()
	await _settle()
	await _shot("02_research.png")

	GameSession.open_quests("chapter")
	await _settle()
	await _shot("03_quests_chapter.png")
	GameSession.open_quests("daily")
	await _settle()
	await _shot("04_quests_daily.png")
	GameSession.open_quests("growth")
	await _settle()
	await _shot("05_quests_growth.png")
	print("PHASE5_VISUAL done hearth %d study %d" % [sim.get_hearth_level(), lab.hall_level(sim)])
	get_tree().quit(0)


func _advance(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		var step := minf(1.0, left)
		GameClock.advance(step)
		left -= step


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
