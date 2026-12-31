extends Node
## Town-pass v3 captures + fullscreen SubViewport menu bake.

const OUT := "/Users/chai-peng/Desktop/project/frosthold-screenshots/town-pass"
const MENU_BG := "/Users/chai-peng/Desktop/project/whiteout-survival-pc/assets/ui/menu_bg.png"
const PROGRESS := "/Users/chai-peng/Desktop/project/frosthold-screenshots/town-pass/_v4_progress.txt"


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
	await _frames(50)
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
	GameClock.sim_seconds = float(GameClock.get_day() - 1) * GameClock.SECONDS_PER_DAY + (10.5 / 24.0) * GameClock.SECONDS_PER_DAY
	sim.emit_signal("changed")
	city.city_map.refresh(sim)
	_kill_plume_blobs(world)
	var pr = world.get_node_or_null("Paths")
	print("PATH_COUNT ", 0 if pr == null else pr.get_child_count())

	world.reset_view()
	_prog("shot_02")
	await _shot("02_town_default_v4")

	# Upper-left at pan limit, normal zoom
	world._yaw = 38.0
	world._distance = world.DEFAULT_DIST
	world._pivot = Vector3(-world.PAN_LIMIT, 0.0, -world.PAN_LIMIT)
	world._clamp_pivot()
	world._apply_camera()
	print("PAN_LIMIT_PIVOT ", world._pivot, " dist ", world._distance)
	_prog("shot_03")
	await _shot("03_pan_upper_left_v4")

	# Entrance wall — aim using actual wall node
	var canyon = world.get_node_or_null("Canyon")
	var entrance = null if canyon == null else canyon.get_node_or_null("CanyonEntrance")
	var wall = null if entrance == null else entrance.get_node_or_null("EntranceWall")
	print("ENTRANCE_NODE ", entrance != null, " wall ", wall != null)
	# Temporarily tuck southern roofs so the gate is not buried under foreground snowcaps.
	var hidden: Array = []
	var broot = world.get_node_or_null("Buildings")
	if broot:
		for ch in broot.get_children():
			if ch is Node3D and (ch as Node3D).position.z > 8.0:
				hidden.append(ch)
				(ch as Node3D).visible = false
	if wall != null:
		var gp: Vector3 = wall.global_position
		world._yaw = 8.0
		world._distance = 15.0
		# North of the wall, nearly facing it; keep towers/gate above the bottom bar.
		world._pivot = Vector3(gp.x * 0.15 + 1.0, 0.0, gp.z - 4.0)
		world._clamp_pivot()
		world._apply_camera()
		print("ENTRANCE_PIVOT ", world._pivot, " wall_at ", gp, " pan_limit ", world.PAN_LIMIT)
	else:
		world._yaw = 30.0
		world._distance = 20.0
		world._pivot = Vector3(10.0, 0.0, 6.0)
		world._clamp_pivot()
		world._apply_camera()
	_prog("shot_04")
	await _shot("04_canyon_entrance_wall_v4")
	for ch in hidden:
		if ch:
			ch.visible = true

	world._yaw = 38.0
	world._pivot = Vector3.ZERO
	world._distance = 31.5
	world._apply_camera()
	_prog("shot_05")
	await _shot("05_high_overview_outer_snow_v4")

	world._distance = 26.0
	world._pivot = Vector3(1.5, 0.0, 2.0)
	world._clamp_pivot()
	world._apply_camera()
	_prog("shot_06")
	await _shot("06_rim_and_outer_snow_v4")

	# Menu bg from SubViewport only (no HUD letterbox)
	_prog("bake_menu")
	_prepare_menu_bake(city, world, sim)
	await _frames(40)
	var baked := false
	var map_n = city.get_node_or_null("CityMap")
	if map_n != null:
		var town_vp: SubViewport = map_n.get_node_or_null("TownViewport")
		if town_vp != null:
			town_vp.get_texture().get_image().save_png(MENU_BG)
			baked = true
	if not baked:
		get_viewport().get_texture().get_image().save_png(MENU_BG)
	print("MENU_BG_BAKED ", MENU_BG, " via_subviewport=", baked)
	_prog("menu_bg_baked")

	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	await _frames(28)
	_prog("shot_01")
	await _shot("01_main_menu_v4")

	_prog("done")
	print("TOWN_PASS_V4_DONE")
	get_tree().quit(0)


func _prepare_menu_bake(city: Node, world: Node, sim: CitySim) -> void:
	var map: Control = city.get_node_or_null("CityMap")
	if map:
		map.anchor_left = 0.0
		map.anchor_top = 0.0
		map.anchor_right = 1.0
		map.anchor_bottom = 1.0
		map.offset_left = 0.0
		map.offset_top = 0.0
		map.offset_right = 0.0
		map.offset_bottom = 0.0
	for n in ["Sky", "Ground", "TopBar", "BottomBar", "DetailPanel", "NightOverlay", "BlizzardOverlay", "Snowfield"]:
		var c := city.get_node_or_null(n)
		if c:
			c.visible = false
	_hide_tutorial(city)
	for n in city.find_children("*", "Control", true, false):
		if n is SubViewportContainer:
			continue
		var txt := ""
		for lab in n.find_children("*", "Label", true, false):
			txt += str(lab.text)
		if "第一章" in txt or "立足冰原" in txt or "查看任务" in txt or "幸存者" in txt:
			n.visible = false
	_kill_plume_blobs(world)
	GameClock.sim_seconds = float(GameClock.get_day() - 1) * GameClock.SECONDS_PER_DAY + (17.4 / 24.0) * GameClock.SECONDS_PER_DAY
	sim.emit_signal("changed")
	city.city_map.refresh(sim)
	_kill_plume_blobs(world)
	world._yaw = 48.0
	world._distance = 27.5
	world._pivot = Vector3(0.8, 0.0, 3.5)
	world._clamp_pivot()
	world._apply_camera()


func _kill_plume_blobs(world: Node) -> void:
	if world == null:
		return
	for n in world.find_children("*", "Node", true, false):
		var nm := String(n.name)
		if nm in ["SmokePuffs", "SteamPuffs", "SmokeFX", "SteamFX"]:
			n.visible = false
			if n is GPUParticles3D:
				(n as GPUParticles3D).emitting = false
		if n is MeshInstance3D and n.get_parent() == world:
			var mi := n as MeshInstance3D
			if mi.mesh is CylinderMesh:
				var cyl := mi.mesh as CylinderMesh
				if cyl.height < 0.4 and cyl.bottom_radius > 1.0:
					mi.visible = false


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
	await _frames(24)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
	print("SHOT ", name)
	_prog("saved_" + name)
