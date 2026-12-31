extends Node

const OUT := "/Users/chai-peng/Desktop/project/frosthold-screenshots/canyon-final-src"

func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(OUT)
	GameSession.start_new_game()
	for i in 28:
		await get_tree().process_frame
	var city := get_tree().current_scene
	if city.has_method("_hide_detail"):
		city._hide_detail()
	for n in city.find_children("*", "Control", true, false):
		var txt := ""
		for c in n.find_children("*", "Label", true, false):
			txt += str(c.text)
		if "新手引导" in txt or "欢迎来到霜境" in txt:
			n.visible = false
	var world = city.city_map.get("_world")
	var sim: CitySim = GameSession.sim
	for rid in ["food", "wood", "fuel", "metal"]:
		sim.resources[rid] = 5000.0
	var assigned := 0
	for survivor in sim.survivors:
		if assigned >= 2:
			break
		if sim.assign_worker(str(survivor.get("uid", "")), "lumber_camp"):
			assigned += 1
	GameClock.sim_seconds = float(GameClock.get_day() - 1) * GameClock.SECONDS_PER_DAY + (12.0 / 24.0) * GameClock.SECONDS_PER_DAY
	city.city_map.refresh(sim)
	world.reset_view()
	await _shot("10_town_default")
	await _shot("07_town_no_tutorial")
	world._distance = 19.0
	world._pivot = Vector3.ZERO
	world._apply_camera()
	await _shot("08_canyon_wide")
	world._distance = 19.0
	world._pivot = Vector3(0.42, 0.0, 0.42)
	world._apply_camera()
	await _shot("11_farthest_pan")
	world._pivot = Vector3(-0.42, 0.0, -0.42)
	world._apply_camera()
	await _shot("12_farthest_pan_opposite")
	world.reset_view()
	var spot: Node3D = world.get_node_or_null("FishingSpot")
	if spot == null:
		push_error("NO_FISHING_SPOT")
		print("NO_FISHING_SPOT")
	else:
		world._pivot = spot.position + Vector3(0.2, 0.0, 0.1)
		world._distance = 15.0
		world._yaw = -20.0
		world._apply_camera()
		await _shot("09_fishing")
		print("SHOT_09_OK")

	city.city_map.focus_building("hearth")
	city.city_map.zoom_center(1.08)
	await _shot("02_hearth")
	await _anim("anim_hearth", 4)
	city.city_map.focus_building("kitchen")
	city.city_map.zoom_center(1.05)
	await _shot("03_kitchen")
	await _anim("anim_kitchen", 4)
	city.city_map.focus_building("lumber_camp")
	city.city_map.zoom_center(1.08)
	await _shot("04_lumber")
	await _anim("anim_lumber", 4)

	if city.has_method("_hide_detail"):
		city._hide_detail()
	city.city_map.reset_view()
	GameClock.sim_seconds = float(GameClock.get_day() - 1) * GameClock.SECONDS_PER_DAY + (21.0 / 24.0) * GameClock.SECONDS_PER_DAY
	city.city_map.refresh(sim)
	await _shot("05_night")
	sim.blizzard_remaining = 80.0
	sim.weather_id = "blizzard"
	city.city_map.refresh(sim)
	await _shot("06_blizzard")
	print("CANYON_FINAL_DONE")
	get_tree().quit(0)

func _shot(name: String) -> void:
	for i in 18:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, name])

func _anim(prefix: String, frames: int) -> void:
	for f in frames:
		for i in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [OUT, prefix, f])
