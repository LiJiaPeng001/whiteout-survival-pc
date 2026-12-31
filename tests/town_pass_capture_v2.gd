extends Node
## Town-pass v2 captures + menu background bake.

const OUT := "/Users/chai-peng/Desktop/project/frosthold-screenshots/town-pass"
const MENU_BG := "/Users/chai-peng/Desktop/project/whiteout-survival-pc/assets/ui/menu_bg.png"
const PROGRESS := "/Users/chai-peng/Desktop/project/frosthold-screenshots/town-pass/_v2_progress.txt"


func _prog(msg: String) -> void:
	var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
	if f:
		f.store_string(msg)
		f.close()
	print("PROG ", msg)


func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(OUT)
	_prog("start")

	GameSession.start_new_game()
	await _frames(40)
	var city := get_tree().current_scene
	if city == null or city.name != "CityView":
		_prog("no_city")
		print("NO_CITY"); get_tree().quit(1); return
	if city.has_method("_hide_detail"):
		city._hide_detail()
	_hide_tutorial(city)
	var world = city.city_map.get("_world")
	var sim: CitySim = GameSession.sim
	for rid in ["food", "wood", "fuel", "metal"]:
		sim.resources[rid] = 8000.0
	for uid in ["march_hall", "shield_barracks", "spear_barracks", "bow_barracks", "rest_ward", "storehouse", "study_hall", "hunting_lodge", "ore_pit", "fuel_pit", "lumber_camp"]:
		var b := sim.get_building(uid)
		if b != null:
			b["built"] = true
			b["level"] = 1
	GameClock.sim_seconds = float(GameClock.get_day() - 1) * GameClock.SECONDS_PER_DAY + (10.0 / 24.0) * GameClock.SECONDS_PER_DAY
	sim.emit_signal("changed")
	city.city_map.refresh(sim)
	world.reset_view()
	_prog("shot_02")
	await _shot("02_town_default_v2")

	world._distance = 18.0
	world._pivot = Vector3(-4.5, 0.0, -4.0)
	world._clamp_pivot(); world._apply_camera()
	_prog("shot_03")
	await _shot("03_pan_upper_left_v2")

	# Frame the southern canyon gate above the bottom HUD
	world._yaw = 16.0
	world._pivot = Vector3(2.5, 0.0, 11.0)
	world._distance = 22.0
	world._clamp_pivot(); world._apply_camera()
	print("ENTRANCE_PIVOT ", world._pivot, " dist ", world._distance)
	_prog("shot_04")
	await _shot("04_canyon_entrance_wall_v2")

	world._yaw = 38.0
	world._pivot = Vector3.ZERO
	world._distance = 31.0
	world._apply_camera()
	_prog("shot_05")
	await _shot("05_high_overview_outer_snow_v2")

	world._distance = 25.0
	world._pivot = Vector3(1.5, 0.0, 3.0)
	world._clamp_pivot(); world._apply_camera()
	_prog("shot_06")
	await _shot("06_rim_and_outer_snow_v2")

	# Bake scenic dusk menu bg (hide chrome, keep 3D town)
	_prog("bake_menu")
	_hide_city_chrome(city)
	GameClock.sim_seconds = float(GameClock.get_day() - 1) * GameClock.SECONDS_PER_DAY + (17.6 / 24.0) * GameClock.SECONDS_PER_DAY
	sim.emit_signal("changed")
	city.city_map.refresh(sim)
	world._yaw = 42.0
	world._distance = 26.0
	world._pivot = Vector3(0.5, 0.0, 4.0)
	world._clamp_pivot()
	world._apply_camera()
	await _frames(36)
	get_viewport().get_texture().get_image().save_png(MENU_BG)
	print("MENU_BG_BAKED ", MENU_BG)
	_prog("menu_bg_baked")

	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	await _frames(24)
	_prog("shot_01")
	await _shot("01_main_menu_v2")

	_prog("done")
	print("TOWN_PASS_V2_DONE")
	get_tree().quit(0)


func _hide_city_chrome(city: Node) -> void:
	for n in ["TopBar", "BottomBar", "DetailPanel", "QuestPanel", "LeftPanel", "TaskPanel", "Sky"]:
		var c := city.get_node_or_null(n)
		if c:
			c.visible = false
	_hide_tutorial(city)
	# Hide floating quest / chapter cards by label content
	for n in city.find_children("*", "Control", true, false):
		if n is SubViewportContainer:
			continue
		var txt := ""
		for lab in n.find_children("*", "Label", true, false):
			txt += str(lab.text)
		if "第一章" in txt or "立足冰原" in txt or "查看任务" in txt:
			n.visible = false
		if "幸存者" in txt and n.get_parent() != null and String(n.get_parent().name).begins_with("Bottom"):
			n.visible = false


func _hide_tutorial(city: Node) -> void:
	for n in city.find_children("*", "Control", true, false):
		var txt := ""
		for c in n.find_children("*", "Label", true, false):
			txt += str(c.text)
		if "新手引导" in txt or "欢迎来到霜境" in txt:
			n.visible = false


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await _frames(22)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
	print("SHOT ", name)
	_prog("saved_" + name)
