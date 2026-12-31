extends Node
## Captures polished 3D town screenshots and short animation frame strips.

const OUT_DIR := "user://phase9_shots"
const DESKTOP_DIR := "/Users/chai-peng/Desktop/project/frosthold-screenshots/phase9"
const POLISH_DIR := "/Users/chai-peng/Desktop/project/frosthold-screenshots/phase9/polish"
const QUALITY_DIR := "/Users/chai-peng/Desktop/project/frosthold-screenshots/phase9/quality"


func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(DESKTOP_DIR)
	DirAccess.make_dir_recursive_absolute(POLISH_DIR)
	DirAccess.make_dir_recursive_absolute(QUALITY_DIR)
	SaveManager.delete_save()
	GameSession.start_new_game()
	await get_tree().process_frame
	await get_tree().process_frame
	await _settle(28)

	var city := get_tree().current_scene
	if city and city.has_method("_hide_detail"):
		city._hide_detail()
	_hide_tutorial(city)
	print("VIS_CITY ", city, " scene=", get_tree().current_scene)

	await _settle(12)
	await _shot_full("01_town_ui.png")
	await _shot_map("01_town_day.png")

	var sim: CitySim = GameSession.sim
	for rid in ["food", "wood", "fuel", "metal"]:
		sim.resources[rid] = 5000.0
	var assigned := 0
	for survivor in sim.survivors:
		if assigned >= 2:
			break
		if sim.assign_worker(str(survivor.get("uid", "")), "lumber_camp"):
			assigned += 1
	print("VIS_LUMBER_WORKERS ", sim.count_assigned("lumber_camp"))

	if city and city.get("city_map"):
		city.city_map.focus_building("hearth")
		city.city_map.zoom_center(1.25)
	if city and city.has_method("_on_building_selected"):
		city._on_building_selected("hearth")
	await _settle(16)
	await _shot_map("02_hearth.png")
	await _anim_strip("anim_hearth", 4, 6)

	if city and city.get("city_map"):
		city.city_map.focus_building("kitchen")
		city.city_map.zoom_center(1.15)
	if city and city.has_method("_on_building_selected"):
		city._on_building_selected("kitchen")
	await _settle(16)
	await _shot_map("03_kitchen.png")
	await _anim_strip("anim_kitchen", 4, 6)

	if city and city.get("city_map"):
		city.city_map.focus_building("lumber_camp")
		city.city_map.zoom_center(1.15)
	if city and city.has_method("_on_building_selected"):
		city._on_building_selected("lumber_camp")
	await _settle(16)
	await _shot_map("04_lumber.png")
	await _anim_strip("anim_lumber", 4, 5)

	if city and city.has_method("_hide_detail"):
		city._hide_detail()
	if city and city.get("city_map"):
		city.city_map.reset_view()
	GameClock.sim_seconds = float(GameClock.get_day() - 1) * GameClock.SECONDS_PER_DAY + (21.0 / 24.0) * GameClock.SECONDS_PER_DAY
	if city and city.get("city_map"):
		city.city_map.refresh(sim)
	await _settle(22)
	await _shot_map("05_town_night.png")
	await _shot_full("05_town_night_ui.png")

	sim.blizzard_remaining = 80.0
	sim.weather_id = "blizzard"
	if city and city.get("city_map"):
		city.city_map.refresh(sim)
	await _settle(18)
	await _shot_map("06_blizzard.png")
	await _shot_full("06_blizzard_ui.png")

	sim.blizzard_remaining = 0.0
	sim.weather_id = "clear"
	GameClock.sim_seconds = float(GameClock.get_day() - 1) * GameClock.SECONDS_PER_DAY + (12.0 / 24.0) * GameClock.SECONDS_PER_DAY
	if city and city.has_method("_hide_detail"):
		city._hide_detail()
	if city and city.get("city_map"):
		city.city_map.reset_view()
		city.city_map.refresh(sim)
	_hide_tutorial(city)
	await _settle(16)
	await _shot_full("07_town_no_tutorial.png")

	print("PHASE9_VISUAL: wrote screenshots to %s and %s" % [DESKTOP_DIR, POLISH_DIR])
	get_tree().quit(0)


func _settle(frames: int = 8) -> void:
	for i in frames:
		await get_tree().process_frame


func _map_image() -> Image:
	var city := get_tree().current_scene
	if city and city.get("city_map"):
		var sv: SubViewport = city.city_map.get_node_or_null("TownViewport")
		if sv and sv.get_texture():
			return sv.get_texture().get_image()
	if get_viewport() and get_viewport().get_texture():
		return get_viewport().get_texture().get_image()
	return null


func _debug_view(tag: String) -> void:
	var city := get_tree().current_scene
	var hour := GameClock.get_hour()
	var cam := ""
	if city and city.get("city_map"):
		var world = city.city_map.get("_world")
		if world:
			var camera = world.get("camera")
			if camera:
				cam = str(camera.global_position)
	print("VIS_DEBUG ", tag, " hour=", hour, " night=", GameSession.sim.is_night() if GameSession.sim else false, " blizzard=", GameSession.sim.blizzard_remaining if GameSession.sim else -1, " cam=", cam, " city=", city)


func _hide_tutorial(node: Node) -> void:
	if node == null:
		return
	var path := ""
	if node.get_script():
		path = str(node.get_script().resource_path)
	if str(node.name).to_lower().contains("tutorial") or path.contains("tutorial"):
		if node is CanvasItem:
			(node as CanvasItem).visible = false
	for c in node.get_children():
		_hide_tutorial(c)


func _shot_map(name: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_debug_view(name)
	var img := _map_image()
	if img == null:
		print("SHOT_FAILED_NULL %s" % name)
		return
	img.save_png("%s/%s" % [OUT_DIR, name])
	img.save_png("%s/%s" % [DESKTOP_DIR, name])
	img.save_png("%s/%s" % [POLISH_DIR, name])
	img.save_png("%s/%s" % [QUALITY_DIR, name])
	print("SHOT %s/%s size=%sx%s" % [POLISH_DIR, name, img.get_width(), img.get_height()])


func _shot_full(name: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_debug_view(name)
	var img: Image = get_viewport().get_texture().get_image()
	if img == null:
		print("SHOT_FULL_FAILED %s" % name)
		return
	img.save_png("%s/%s" % [OUT_DIR, name])
	img.save_png("%s/%s" % [DESKTOP_DIR, name])
	img.save_png("%s/%s" % [POLISH_DIR, name])
	img.save_png("%s/%s" % [QUALITY_DIR, name])
	print("SHOT %s/%s size=%sx%s" % [POLISH_DIR, name, img.get_width(), img.get_height()])


func _anim_strip(prefix: String, frames: int, settle_each: int) -> void:
	for i in frames:
		await _settle(settle_each)
		await _shot_map("%s_%d.png" % [prefix, i])
