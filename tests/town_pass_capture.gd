extends Node
const OUT := "/Users/chai-peng/Desktop/project/frosthold-screenshots/town-pass"

func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(OUT)
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	await _frames(16)
	await _shot("01_main_menu")

	GameSession.start_new_game()
	await _frames(40)
	var city := get_tree().current_scene
	if city == null or city.name != "CityView":
		print("NO_CITY"); get_tree().quit(1); return
	if city.has_method("_hide_detail"):
		city._hide_detail()
	_hide_tutorial(city)
	var world = city.city_map.get("_world")
	var sim: CitySim = GameSession.sim
	for rid in ["food", "wood", "fuel", "metal"]:
		sim.resources[rid] = 8000.0
	# Build military wing so entrance plaza is not ghost-white placeholders.
	for uid in ["march_hall", "shield_barracks", "spear_barracks", "bow_barracks", "rest_ward", "storehouse", "study_hall", "hunting_lodge", "ore_pit", "fuel_pit"]:
		var b := sim.get_building(uid)
		if b != null and not bool(b.get("built", false)):
			b["built"] = true
			b["level"] = 1
	sim.emit_signal("changed")
	GameClock.sim_seconds = float(GameClock.get_day() - 1) * GameClock.SECONDS_PER_DAY + (10.0 / 24.0) * GameClock.SECONDS_PER_DAY
	city.city_map.refresh(sim)
	world.reset_view()
	await _shot("02_town_default")

	world._distance = 17.5
	world._pivot = Vector3(-3.5, 0.0, -3.0)
	world._clamp_pivot(); world._apply_camera()
	await _shot("03_pan_upper_left")

	var canyon = world.get_node_or_null("Canyon")
	var entrance = null if canyon == null else canyon.get_node_or_null("CanyonEntrance")
	print("ENTRANCE_NODE ", entrance != null)
	if entrance != null:
		var wall = entrance.get_node_or_null("EntranceWall")
		var focus: Vector3 = wall.global_position if wall else Vector3(1.6, 0, 12.4)
		world._pivot = Vector3(focus.x * 0.35, 0.0, focus.z * 0.55)
		world._distance = 14.5
		world._yaw = 20.0
		world._clamp_pivot(); world._apply_camera()
	await _shot("04_canyon_entrance_wall")

	world._yaw = 38.0
	world._pivot = Vector3.ZERO
	world._distance = 27.0
	world._apply_camera()
	await _shot("05_high_overview_outer_snow")

	world._distance = 21.0
	world._pivot = Vector3(1.0, 0.0, 1.8)
	world._clamp_pivot(); world._apply_camera()
	await _shot("06_rim_and_outer_snow")
	print("TOWN_PASS_CAPTURE_DONE"); get_tree().quit(0)

func _hide_tutorial(city: Node) -> void:
	for n in city.find_children("*", "Control", true, false):
		var txt := ""
		for c in n.find_children("*", "Label", true, false):
			txt += str(c.text)
		if "新手引导" in txt or "欢迎来到霜境" in txt:
			n.visible = false

func _frames(n: int) -> void:
	for _i in n: await get_tree().process_frame

func _shot(name: String) -> void:
	await _frames(22)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
	print("SHOT ", name)
