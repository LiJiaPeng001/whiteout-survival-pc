extends Node
## Opens the city and writes 3D town screenshots.

const OUT_DIR := "user://phase9_shots"
const DESKTOP_DIR := "/Users/chai-peng/Desktop/project/frosthold-screenshots/phase9"


func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(DESKTOP_DIR)
	SaveManager.delete_save()
	GameSession.start_new_game()
	await get_tree().process_frame
	await get_tree().process_frame
	await _settle(24)
	await _shot("01_town_day.png")
	await _shot_full("01_town_ui.png")

	var sim: CitySim = GameSession.sim
	for rid in ["food", "wood", "fuel", "metal"]:
		sim.resources[rid] = 5000.0

	var city := get_tree().current_scene
	if city and city.has_method("_on_building_selected"):
		city._on_building_selected("hearth")
	if city and city.get("city_map") and city.city_map.has_method("focus_building"):
		city.city_map.focus_building("hearth")
	await _settle(16)
	await _shot("02_hearth.png")

	if city and city.get("city_map"):
		city.city_map.focus_building("kitchen")
		if city.has_method("_on_building_selected"):
			city._on_building_selected("kitchen")
	await _settle(16)
	await _shot("03_kitchen.png")

	if city and city.get("city_map"):
		city.city_map.focus_building("lumber_camp")
		if city.has_method("_on_building_selected"):
			city._on_building_selected("lumber_camp")
	await _settle(16)
	await _shot("04_lumber.png")

	GameClock.sim_seconds = float(GameClock.get_day() - 1) * GameClock.SECONDS_PER_DAY + (21.0 / 24.0) * GameClock.SECONDS_PER_DAY
	if city and city.get("city_map"):
		city.city_map.reset_view()
		city.city_map.refresh(sim)
	await _settle(20)
	await _shot("05_town_night.png")

	sim.blizzard_remaining = 80.0
	sim.weather_id = "blizzard"
	if city and city.get("city_map"):
		city.city_map.refresh(sim)
	await _settle(20)
	await _shot("06_blizzard.png")

	print("PHASE9_VISUAL: wrote screenshots to %s" % DESKTOP_DIR)
	get_tree().quit(0)


func _settle(frames: int = 8) -> void:
	for i in frames:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = null
	var city := get_tree().current_scene
	if city and city.get("city_map"):
		var map_node: Node = city.city_map
		var sv: SubViewport = map_node.get_node_or_null("TownViewport")
		if sv and sv.get_texture():
			img = sv.get_texture().get_image()
	if img == null and get_viewport() and get_viewport().get_texture():
		img = get_viewport().get_texture().get_image()
	if img == null:
		push_error("SHOT_FAILED_NULL %s" % name)
		print("SHOT_FAILED_NULL %s" % name)
		return
	var user_path := "%s/%s" % [OUT_DIR, name]
	img.save_png(user_path)
	var desktop_path := "%s/%s" % [DESKTOP_DIR, name]
	img.save_png(desktop_path)
	print("SHOT %s size=%sx%s" % [desktop_path, img.get_width(), img.get_height()])

func _shot_full(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	if img == null:
		print("SHOT_FULL_FAILED %s" % name)
		return
	img.save_png("%s/%s" % [OUT_DIR, name])
	img.save_png("%s/%s" % [DESKTOP_DIR, name])
	print("SHOT %s size=%sx%s" % ["%s/%s" % [DESKTOP_DIR, name], img.get_width(), img.get_height()])
