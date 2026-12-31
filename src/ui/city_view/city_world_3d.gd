extends Node3D
## 3D low-poly snow town. Oblique elevated camera, original buildings + Kenney decor.

signal building_selected(building_uid: String)

const TILE := 2.0
const MIN_DIST := 13.0
const PAN_LIMIT := 0.42
const MAX_DIST := 19.0
const DEFAULT_DIST := 17.5
const PITCH_DEG := -46.0
const YAW_DEG := 38.0

var _buildings: Dictionary = {} # uid -> Node3D
var _selected_uid := ""
var _pivot := Vector3(0, 0, 0)
var _distance := DEFAULT_DIST
var _yaw := YAW_DEG
var _dragging := false
var _drag_from := Vector2.ZERO
var _pivot_from := Vector3.ZERO
var _rotating := false
var _hovered_uid := ""
var _weather_snow: GPUParticles3D
var _weather_night := false
var _weather_blizzard := false

@onready var camera: Camera3D = $Camera3D
@onready var sun: DirectionalLight3D = $Sun
@onready var fill_light: DirectionalLight3D = $FillLight
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var ground: MeshInstance3D = $Ground
@onready var buildings_root: Node3D = $Buildings
@onready var decor_root: Node3D = $Decor
@onready var paths_root: Node3D = $Paths


func _ready() -> void:
	_apply_camera()
	_setup_environment(false, false)


func bind_sim(sim: CitySim) -> void:
	_rebuild()
	refresh(sim)


func _rebuild() -> void:
	for c in buildings_root.get_children():
		c.queue_free()
	_buildings.clear()
	for def in DataLoader.buildings:
		var id := str(def["id"])
		var map_size: Array = def.get("map_size", [2, 2])
		var node := BuildingFactory3D.build(id, str(def.get("name_zh", id)), Vector2(float(map_size[0]), float(map_size[1])))
		var map_pos: Array = def.get("map_pos", [0, 0])
		# Godot XZ plane; map Y -> -Z so +Y on the 2D map goes "up" on screen.
		var world_pos := Vector3(float(map_pos[0]) * TILE, 0.0, float(map_pos[1]) * TILE)
		node.position = world_pos
		node.set_meta("building_uid", id)
		buildings_root.add_child(node)
		_buildings[id] = node
	_rebuild_paths()
	_rebuild_decor()
	_rebuild_canyon()
	_rebuild_fishing()
	_add_contact_shadows()
	_rebuild_drifts()
	_apply_camera()


func _rebuild_paths() -> void:
	for c in paths_root.get_children():
		c.queue_free()
	var mat := BuildingFactory3D.make_mat(Color(0.40, 0.34, 0.27), 0.96)
	var centers: Array[Vector3] = []
	for def in DataLoader.buildings:
		var map_pos: Array = def.get("map_pos", [0, 0])
		centers.append(Vector3(float(map_pos[0]) * TILE, 0.02, float(map_pos[1]) * TILE))
	# Star paths from hearth (origin) to each building, plus a ring road.
	for p in centers:
		if p.length() < 0.1:
			continue
		_add_path_segment(Vector3.ZERO, p, mat)
	# soft ring
	for i in 8:
		var a0 := i * TAU / 8.0
		var a1 := (i + 1) * TAU / 8.0
		var r := 6.5
		_add_path_segment(Vector3(cos(a0) * r, 0.02, sin(a0) * r), Vector3(cos(a1) * r, 0.02, sin(a1) * r), mat)


func _add_path_segment(a: Vector3, b: Vector3, mat: Material) -> void:
	var mid := (a + b) * 0.5
	var dir := b - a
	var len := dir.length()
	if len < 0.2:
		return
	var box := BoxMesh.new()
	box.size = Vector3(0.95, 0.04, len)
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = mat
	mi.position = mid
	mi.look_at_from_position(mid, b, Vector3.UP)
	paths_root.add_child(mi)
	# softer packed-snow shoulders so the path is not a hard orange strip
	var shoulder := BoxMesh.new()
	shoulder.size = Vector3(1.85, 0.025, len + 0.2)
	var sm := MeshInstance3D.new()
	sm.mesh = shoulder
	var shoulder_mat := BuildingFactory3D.make_mat(Color(0.62, 0.58, 0.50), 0.98)
	sm.material_override = shoulder_mat
	sm.position = mid + Vector3(0, -0.012, 0)
	sm.look_at_from_position(sm.position, b + Vector3(0, -0.012, 0), Vector3.UP)
	paths_root.add_child(sm)


func _rebuild_decor() -> void:
	for c in decor_root.get_children():
		c.queue_free()
	var tree_paths := [
		"res://assets/kenney/nature/tree_pineDefaultA.glb",
		"res://assets/kenney/nature/tree_pineDefaultB.glb",
		"res://assets/kenney/nature/tree_pineRoundA.glb",
		"res://assets/kenney/nature/tree_pineRoundB.glb",
		"res://assets/kenney/nature/tree_pineSmallA.glb",
		"res://assets/kenney/nature/tree_pineSmallB.glb",
		"res://assets/kenney/nature/tree_pineTallA.glb",
		"res://assets/kenney/nature/tree_cone.glb",
	]
	var rock_paths := [
		"res://assets/kenney/nature/rock_largeA.glb",
		"res://assets/kenney/nature/rock_largeB.glb",
		"res://assets/kenney/nature/rock_smallA.glb",
		"res://assets/kenney/nature/rock_smallB.glb",
		"res://assets/kenney/nature/rock_tallA.glb",
	]
	var building_pts: Array[Vector3] = []
	for def in DataLoader.buildings:
		var map_pos: Array = def.get("map_pos", [0, 0])
		building_pts.append(Vector3(float(map_pos[0]) * TILE, 0.0, float(map_pos[1]) * TILE))
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261231
	var placed := 0
	var attempts := 0
	while placed < 22 and attempts < 200:
		attempts += 1
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(14.5, 17.6)
		var pos := Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		if _too_close_to_buildings(pos, building_pts, 4.5):
			continue
		_spawn_glb(tree_paths[placed % tree_paths.size()], pos, rng.randf_range(2.2, 3.2), rng.randf() * TAU)
		placed += 1
	for i in 10:
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(14.2, 17.4)
		var pos := Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		if _too_close_to_buildings(pos, building_pts, 3.8):
			continue
		_spawn_glb(rock_paths[i % rock_paths.size()], pos, rng.randf_range(2.4, 3.6), rng.randf() * TAU)

	# perimeter props, kept outside building plots
	var props := [
		["res://assets/kenney/holiday/lantern.glb", Vector3(-12.5, 0, 8.5), 0.9, 20.0, "holiday"],
		["res://assets/kenney/holiday/lantern.glb", Vector3(11.5, 0, 9.0), 0.9, -30.0, "holiday"],
		["res://assets/kenney/holiday/sled.glb", Vector3(-13.0, 0, -6.0), 1.3, 40.0, "holiday"],
		["res://assets/kenney/holiday/snow-pile.glb", Vector3(13.5, 0, -4.0), 1.1, 10.0, "holiday"],
		["res://assets/kenney/holiday/cabin-fence.glb", Vector3(-14.0, 0, 2.0), 1.2, 80.0, "holiday"],
		["res://assets/kenney/holiday/cabin-fence.glb", Vector3(14.0, 0, 1.5), 1.2, -70.0, "holiday"],
		["res://assets/kenney/fantasy-town/cart.glb", Vector3(8.5, 0, -12.5), 0.9, 15.0, "fantasy-town"],
	]
	for prop in props:
		var ppos: Vector3 = prop[1]
		if _too_close_to_buildings(ppos, building_pts, 4.2):
			continue
		_spawn_glb(str(prop[0]), ppos, float(prop[2]), deg_to_rad(float(prop[3])), str(prop[4]))


func _too_close_to_buildings(pos: Vector3, building_pts: Array[Vector3], min_dist: float) -> bool:
	for bp in building_pts:
		if pos.distance_to(bp) < min_dist:
			return true
	return false


func _spawn_glb(path: String, pos: Vector3, scale: float, yaw: float, kit: String = "nature") -> void:
	if not ResourceLoader.exists(path):
		return
	var scene: PackedScene = load(path)
	if scene == null:
		return
	var node: Node3D = scene.instantiate()
	node.position = pos
	node.scale = Vector3.ONE * scale
	node.rotation.y = yaw
	decor_root.add_child(node)
	BuildingFactory3D.paint_kenney(node, kit)


func refresh(sim: CitySim) -> void:
	if sim == null:
		return
	var night := sim.is_night()
	var blizzard := sim.blizzard_remaining > 0.0
	_setup_environment(night, blizzard)
	for uid in _buildings:
		var node: Node3D = _buildings[uid]
		_refresh_building(node, uid, sim)


func _refresh_building(node: Node3D, uid: String, sim: CitySim) -> void:
	var b := sim.get_building(uid)
	var built := bool(b.get("built", false))
	var upgrading := float(b.get("upgrade_remaining", 0.0)) > 0.0
	var level := int(b.get("level", 1))
	var plate: Node3D = node.get_node_or_null("Nameplate")
	var subtitle: Label3D = null
	if plate:
		subtitle = plate.get_node_or_null("Subtitle")
	if not built:
		_set_built_visual(node, false)
		if subtitle:
			subtitle.text = "建造中 %.0fs" % float(b.get("upgrade_remaining", 0.0)) if upgrading else "未建造"
		_set_fx(node, false, false, false)
		_update_nameplate_visibility(node, uid)
		return
	_set_built_visual(node, true)
	if subtitle:
		if upgrading:
			subtitle.text = "升级中 %.0fs" % float(b.get("upgrade_remaining", 0.0))
		elif uid == "hearth":
			var state := "熄灭"
			if sim.hearth_on:
				state = "最大功率" if sim.hearth_max_power else "燃烧中"
			subtitle.text = "Lv%d · %s" % [level, state]
		else:
			var slots := sim.get_worker_slots(b)
			if slots > 0:
				subtitle.text = "Lv%d · 工位 %d/%d" % [level, sim.count_assigned(uid), slots]
			else:
				subtitle.text = "Lv%d" % level
	if uid == "hearth":
		_set_fx(node, sim.hearth_on, sim.hearth_on, false)
		var flames := node.find_child("Flames", true, false) as Node3D
		if flames:
			flames.visible = sim.hearth_on
		var ember := node.find_child("Ember", true, false) as MeshInstance3D
		if ember:
			ember.visible = sim.hearth_on
		var puffs: Node3D = node.get_node_or_null("SmokePuffs")
		if puffs:
			puffs.visible = sim.hearth_on
		var light := node.find_child("FireLight", true, false) as OmniLight3D
		if light:
			light.visible = sim.hearth_on
			light.light_energy = 6.5 if sim.hearth_max_power else 5.0
	elif uid == "kitchen":
		_set_fx(node, false, true, false)
		for n in ["SteamPuffs", "SmokePuffs"]:
			var puff: Node3D = node.get_node_or_null(n)
			if puff:
				puff.visible = false
	elif uid == "lumber_camp":
		var working := sim.count_assigned(uid) > 0
		_set_fx(node, false, false, false)
		var dust: GPUParticles3D = node.get_node_or_null("SawdustFX")
		if dust:
			dust.emitting = working
		var saw: Node3D = node.get_node_or_null("SawPivot")
		if saw:
			saw.set_meta("spinning", working)
	_update_nameplate_visibility(node, uid)


func _set_built_visual(node: Node3D, built: bool) -> void:
	for child in node.get_children():
		if child is MeshInstance3D and child.name != "SelectRing":
			(child as MeshInstance3D).transparency = 0.0 if built else 0.5
		elif child is Node3D and child.name not in ["PickBody", "Label", "Subtitle", "SelectRing", "FireFX", "SmokeFX", "SteamFX", "SawdustFX", "FireLight", "SawPivot", "Ember"]:
			for sub in child.get_children():
				if sub is MeshInstance3D:
					(sub as MeshInstance3D).transparency = 0.0 if built else 0.5


func _set_fx(node: Node3D, fire: bool, smoke: bool, steam: bool) -> void:
	var f := node.find_child("FireFX", true, false) as GPUParticles3D
	var s := node.find_child("SmokeFX", true, false) as GPUParticles3D
	var st := node.find_child("SteamFX", true, false) as GPUParticles3D
	if f:
		f.emitting = fire
	if s:
		s.emitting = smoke
	if st:
		st.emitting = steam




func set_selected(uid: String) -> void:
	_selected_uid = uid
	for id in _buildings:
		var node: Node3D = _buildings[id]
		var ring: MeshInstance3D = node.get_node_or_null("SelectRing")
		if ring:
			ring.visible = id == uid
		_update_nameplate_visibility(node, id)


func _update_nameplate_visibility(node: Node3D, uid: String) -> void:
	var plate: Node3D = node.get_node_or_null("Nameplate")
	if plate == null:
		return
	plate.visible = uid == _selected_uid or uid == _hovered_uid




func focus_building(uid: String) -> void:
	if not _buildings.has(uid):
		return
	var node: Node3D = _buildings[uid]
	_pivot = node.position
	# Lumber sits in front of the storehouse and rest ward. Look from the opposite side
	# so those roofs no longer cover the saw and log stacks.
	if uid == "lumber_camp":
		_yaw = -20.0
		_pivot = node.position + Vector3(0.6, 0.0, 0.4)
	else:
		_yaw = YAW_DEG
	_apply_camera()


func reset_view() -> void:
	_pivot = Vector3.ZERO
	_distance = DEFAULT_DIST
	_yaw = YAW_DEG
	_apply_camera()


func zoom_center(factor: float) -> void:
	_distance = clampf(_distance / factor, MIN_DIST, MAX_DIST)
	_apply_camera()


func get_zoom() -> float:
	return DEFAULT_DIST / _distance


func _apply_camera() -> void:
	if camera == null:
		return
	var pitch := deg_to_rad(PITCH_DEG)
	var yaw := deg_to_rad(_yaw)
	var offset := Vector3(
		_distance * cos(pitch) * sin(yaw),
		-_distance * sin(pitch),
		_distance * cos(pitch) * cos(yaw)
	)
	camera.position = _pivot + offset
	camera.look_at(_pivot + Vector3(0, 0.8, 0), Vector3.UP)



func _ensure_weather_snow() -> void:
	if _weather_snow != null:
		return
	_weather_snow = GPUParticles3D.new()
	_weather_snow.name = "BlizzardSnow"
	_weather_snow.amount = 420
	_weather_snow.lifetime = 2.6
	_weather_snow.preprocess = 1.2
	_weather_snow.visibility_aabb = AABB(Vector3(-40, -4, -40), Vector3(80, 40, 80))
	_weather_snow.position = Vector3(0, 12, 0)
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(28, 1.5, 28)
	mat.direction = Vector3(1.0, -0.35, 0.35)
	mat.spread = 18.0
	mat.initial_velocity_min = 6.0
	mat.initial_velocity_max = 11.0
	mat.gravity = Vector3(2.5, -3.5, 1.0)
	mat.scale_min = 0.05
	mat.scale_max = 0.12
	mat.color = Color(0.95, 0.97, 1.0, 0.9)
	_weather_snow.process_material = mat
	var draw := SphereMesh.new()
	draw.radius = 0.07
	draw.height = 0.14
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.96, 0.98, 1.0, 0.92)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	draw.material = dmat
	_weather_snow.draw_pass_1 = draw
	_weather_snow.emitting = false
	add_child(_weather_snow)


func _setup_environment(night: bool, blizzard: bool) -> void:
	if sun == null:
		return
	_weather_night = night
	_weather_blizzard = blizzard
	if night and not blizzard:
		sun.light_energy = 0.22
		sun.light_color = Color(0.42, 0.52, 0.86)
		fill_light.light_energy = 0.18
		fill_light.light_color = Color(0.35, 0.45, 0.75)
		if world_env and world_env.environment:
			world_env.environment.background_mode = Environment.BG_COLOR
			world_env.environment.background_color = Color(0.04, 0.06, 0.14)
			world_env.environment.ambient_light_color = Color(0.18, 0.24, 0.42)
			world_env.environment.ambient_light_energy = 0.28
			world_env.environment.fog_enabled = false
	elif blizzard:
		sun.light_energy = 0.42 if night else 0.95
		sun.light_color = Color(0.62, 0.72, 0.88)
		fill_light.light_energy = 0.28
		fill_light.light_color = Color(0.55, 0.66, 0.84)
		if world_env and world_env.environment:
			world_env.environment.background_mode = Environment.BG_COLOR
			world_env.environment.background_color = Color(0.28, 0.38, 0.52) if not night else Color(0.10, 0.16, 0.28)
			world_env.environment.ambient_light_color = Color(0.55, 0.64, 0.76)
			world_env.environment.ambient_light_energy = 0.42
			world_env.environment.fog_enabled = true
			world_env.environment.fog_light_color = Color(0.55, 0.64, 0.74) if not night else Color(0.28, 0.36, 0.50)
			world_env.environment.fog_density = 0.012
	else:
		sun.light_energy = 1.25
		sun.light_color = Color(1.0, 0.93, 0.82)
		fill_light.light_energy = 0.32
		fill_light.light_color = Color(0.62, 0.74, 0.92)
		if world_env and world_env.environment:
			world_env.environment.background_mode = Environment.BG_COLOR
			world_env.environment.background_color = Color(0.48, 0.66, 0.82)
			world_env.environment.ambient_light_color = Color(0.7, 0.78, 0.88)
			world_env.environment.ambient_light_energy = 0.38
			world_env.environment.fog_enabled = false
	if ground and ground.material_override is ShaderMaterial:
		var smat := ground.material_override as ShaderMaterial
		if night and not blizzard:
			smat.set_shader_parameter("snow_base", Color(0.18, 0.24, 0.38))
			smat.set_shader_parameter("snow_cool", Color(0.12, 0.17, 0.30))
			smat.set_shader_parameter("snow_warm", Color(0.24, 0.30, 0.44))
		elif blizzard:
			smat.set_shader_parameter("snow_base", Color(0.50, 0.60, 0.72) if not night else Color(0.24, 0.32, 0.46))
			smat.set_shader_parameter("snow_cool", Color(0.38, 0.48, 0.62) if not night else Color(0.16, 0.22, 0.36))
			smat.set_shader_parameter("snow_warm", Color(0.60, 0.68, 0.78) if not night else Color(0.30, 0.38, 0.52))
		else:
			smat.set_shader_parameter("snow_base", Color(0.70, 0.78, 0.87))
			smat.set_shader_parameter("snow_cool", Color(0.55, 0.66, 0.78))
			smat.set_shader_parameter("snow_warm", Color(0.82, 0.86, 0.90))
	_ensure_weather_snow()
	if _weather_snow:
		_weather_snow.emitting = blizzard
		_weather_snow.visible = blizzard


func _process(delta: float) -> void:
	var tsec := Time.get_ticks_msec() * 0.001
	for uid in _buildings:
		var node: Node3D = _buildings[uid]
		var saw: Node3D = node.get_node_or_null("SawPivot")
		if saw and bool(saw.get_meta("spinning", false)):
			saw.rotate_object_local(Vector3(0, 0, 1), delta * 7.5)
		var ember := node.find_child("Ember", true, false) as MeshInstance3D
		if ember and ember.visible:
			var pulse := 0.9 + 0.16 * sin(tsec * 8.0)
			ember.scale = Vector3.ONE * pulse
		var flames := node.find_child("Flames", true, false) as Node3D
		if flames and flames.visible:
			for i in flames.get_child_count():
				var ch := flames.get_child(i)
				if ch is Node3D:
					var flick := 0.88 + 0.18 * sin(tsec * 10.0 + i * 1.3)
					(ch as Node3D).scale = Vector3(flick, 0.82 + 0.32 * sin(tsec * 12.0 + i), flick)
		for puff_name in ["SmokePuffs", "SteamPuffs"]:
			var puffs: Node3D = node.get_node_or_null(puff_name)
			if puffs and puffs.visible:
				for i in puffs.get_child_count():
					var ch := puffs.get_child(i)
					if ch is Node3D:
						var piece := ch as Node3D
						if not piece.has_meta("base_y"):
							piece.set_meta("base_y", piece.position.y)
							piece.set_meta("base_x", piece.position.x)
						var base_y := float(piece.get_meta("base_y"))
						var base_x := float(piece.get_meta("base_x"))
						var phase := fmod(tsec * 0.55 + float(i) * 0.17, 1.0)
						if piece.has_meta("steam_wisp"):
							piece.position.y = base_y + phase * 2.1
							piece.position.x = base_x + sin(tsec * 1.8 + float(i) * 0.9) * 0.16
							var fade := 0.55 + 0.45 * sin(phase * PI)
							piece.scale = Vector3(0.7 + phase * 0.35, 1.1 + phase * 0.8, 0.7 + phase * 0.35) * fade
						else:
							piece.position.y = base_y + phase * 1.35
							piece.position.x = base_x + sin(tsec * 1.4 + i) * 0.06
							var grow := 0.7 + phase * 0.7
							piece.scale = Vector3(grow, 0.8 + phase * 0.5, grow)


func handle_input(event: InputEvent, viewport_size: Vector2) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_try_pick(mb.position, viewport_size)
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				_dragging = true
				_rotating = mb.button_index == MOUSE_BUTTON_MIDDLE
				_drag_from = mb.position
				_pivot_from = _pivot
			else:
				_dragging = false
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_center(1.12)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_center(1.0 / 1.12)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			var delta_px: Vector2 = mm.position - _drag_from
			if _rotating:
				_yaw += delta_px.x * 0.25
				_drag_from = mm.position
				_apply_camera()
			else:
				var right := Vector3(cos(deg_to_rad(_yaw)), 0, -sin(deg_to_rad(_yaw)))
				var forward := Vector3(sin(deg_to_rad(_yaw)), 0, cos(deg_to_rad(_yaw)))
				var sens := _distance * 0.0025
				_pivot = _pivot_from - right * delta_px.x * sens - forward * delta_px.y * sens
				_pivot.x = clampf(_pivot.x, -PAN_LIMIT, PAN_LIMIT)
				_pivot.z = clampf(_pivot.z, -PAN_LIMIT, PAN_LIMIT)
				_apply_camera()
		else:
			_hover_pick(mm.position, viewport_size)


func _try_pick(screen_pos: Vector2, viewport_size: Vector2) -> void:
	if camera == null:
		return
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 200.0)
	query.collision_mask = 1
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return
	var collider: Object = hit.get("collider")
	var node: Node = collider as Node
	while node:
		if node.has_meta("building_uid"):
			var uid := str(node.get_meta("building_uid"))
			set_selected(uid)
			building_selected.emit(uid)
			return
		node = node.get_parent()


func _hover_pick(screen_pos: Vector2, viewport_size: Vector2) -> void:
	if camera == null:
		return
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 200.0)
	query.collision_mask = 1
	var hit := space.intersect_ray(query)
	var uid := ""
	if not hit.is_empty():
		var node: Node = hit.get("collider") as Node
		while node:
			if node.has_meta("building_uid"):
				uid = str(node.get_meta("building_uid"))
				break
			node = node.get_parent()
	if uid == _hovered_uid:
		return
	_hovered_uid = uid
	for id in _buildings:
		_update_nameplate_visibility(_buildings[id], id)


func _rock_material(snow_line: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/ui/city_view/canyon_rock.gdshader")
	mat.set_shader_parameter("snow_line", snow_line)
	return mat


func _ring_point(t: float, radius: float, corner: float) -> Vector3:
	var c := cos(t)
	var s := sin(t)
	var px: float = sign(c) * pow(abs(c), 2.0 / corner) * radius
	var pz: float = sign(s) * pow(abs(s), 2.0 / corner) * radius
	return Vector3(px, 0.0, pz)


func _ang_diff(a: float, b: float) -> float:
	var d := fposmod(a - b + PI, TAU) - PI
	return d


func _bay(t: float, center: float, width: float, depth: float) -> float:
	var d := _ang_diff(t, center) / width
	return depth * exp(-d * d)


func _rim_radius(t: float) -> float:
	# Organic outline with bays and protrusions; stay outside the town and camera.
	var r := 16.4
	r += 1.35 * sin(t * 2.0 + 0.35)
	r += 0.95 * sin(t * 3.0 - 0.9)
	r += 0.62 * sin(t * 5.0 + 1.4)
	r += 0.42 * sin(t * 8.0 - 0.4) + 0.28 * sin(t * 13.0 + 1.1)
	r += 0.22 * sin(t * 19.0 + 0.6)
	# Sharp bays (in) and lobes (out) for an irregular silhouette.
	r -= _bay(t, 0.55, 0.42, 1.85)
	r -= _bay(t, 2.45, 0.38, 1.55)
	r -= _bay(t, 4.15, 0.48, 1.75)
	r += _bay(t, 1.45, 0.32, 1.55)
	r += _bay(t, 3.35, 0.30, 1.35)
	r += _bay(t, 5.45, 0.34, 1.25)
	# Screen-left: keep cliff in frame without burying the camera.
	r -= _bay(t, 2.30, 0.55, 2.15)
	# Screen-right: dark rock at the edge, not a pale ramp — but leave room to pan.
	r -= _bay(t, 0.28, 0.58, 1.85)
	r -= _bay(t, 0.95, 0.36, 1.05)
	# Opposite-pan side (NW / t~3.5-4.5): pull in so a cliff edge stays visible.
	r -= _bay(t, 3.85, 0.55, 1.65)
	return r


func _rim_top(t: float) -> float:
	# Strongly uneven crest: peaks and notches, never so low the camera looks over it.
	var h := 16.6
	h += 2.4 * sin(t * 2.0 + 0.2)
	h += 1.65 * sin(t * 3.0 - 0.7)
	h += 1.25 * sin(t * 5.0 + 1.3)
	h += 0.95 * sin(t * 9.0 + 0.5)
	h += 0.55 * sin(t * 13.0) + 0.40 * sin(t * 17.0 + 0.8)
	h += 0.35 * sin(t * 23.0 - 0.4)
	h -= _bay(t, 1.1, 0.28, 2.2)
	h += _bay(t, 3.8, 0.28, 2.1)
	h -= _bay(t, 5.1, 0.26, 1.8)
	h += _bay(t, 0.30, 0.55, 2.2)
	h += _bay(t, 0.85, 0.32, 1.4)
	# Opposite-pan crest stays tall enough to read as cliff, not open snow.
	h += _bay(t, 3.90, 0.50, 1.8)
	return maxf(h, 14.5)


func _lobe(t: float, center: float, width: float) -> float:
	var d := _ang_diff(t, center) / width
	return exp(-d * d)


func _shelf_push(t: float, level: int) -> float:
	# Broken shelves at staggered angles — not a regular band around the pit.
	var push := 0.35
	if level == 0:
		push += 4.2 * _lobe(t, 0.75, 0.34)
		push += 3.6 * _lobe(t, 2.40, 0.32)
		push += 4.0 * _lobe(t, 4.20, 0.36)
		push += 3.2 * _lobe(t, 5.65, 0.30)
		push += 2.4 * _lobe(t, 1.55, 0.22)
	elif level == 1:
		push += 3.6 * _lobe(t, 1.55, 0.32)
		push += 3.9 * _lobe(t, 3.35, 0.34)
		push += 3.2 * _lobe(t, 5.05, 0.30)
		push += 3.0 * _lobe(t, 0.20, 0.28)
		push += 2.2 * _lobe(t, 4.55, 0.22)
	else:
		push += 2.8 * _lobe(t, 2.05, 0.30)
		push += 3.3 * _lobe(t, 3.85, 0.32)
		push += 2.6 * _lobe(t, 5.45, 0.28)
		push += 2.7 * _lobe(t, 0.65, 0.28)
		push += 2.0 * _lobe(t, 1.95, 0.20)
	return push


func _buttress(t: float, level: int) -> float:
	var a := 0.7 * sin(t * 4.0 + float(level) * 1.4) + 0.4 * sin(t * 7.0 - float(level) * 0.7)
	a += 0.85 * _lobe(t, 1.15 + float(level) * 0.85, 0.28)
	a -= 0.55 * _lobe(t, 3.0 + float(level) * 0.5, 0.26)
	return a


func _rib(t: float, level: int) -> float:
	var seg := floorf(t / TAU * 22.0 + float(level) * 0.37)
	var n := sin(seg * 12.9898 + float(level) * 4.1) * 43758.5453
	n = n - floorf(n)
	return (n - 0.45) * 1.7


func _rim_anchor(t: float) -> Vector3:
	var base_r := _rim_radius(t)
	return Vector3(cos(t) * base_r * 1.02, 0.0, sin(t) * base_r * 0.94)


func _add_canyon_cliff(parent: Node3D, rock: Material, snow: Material) -> void:
	var steps := 128
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Flat facets so ledges and broken shelves stay visible instead of being smoothed into a wall.
	st.set_smooth_group(-1)
	var snow_st := SurfaceTool.new()
	snow_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var outer_top: Array[Vector3] = []
	var lip_drop: Array[Vector3] = []
	var cap_under: Array[Vector3] = []
	for i in steps:
		var t := float(i) / float(steps) * TAU
		var anchor := _rim_anchor(t)
		var radial := Vector3(anchor.x, 0.0, anchor.z).normalized()
		var top := _rim_top(t)
		# Ledges stick into the pit only in a few places. Elsewhere the face stays a steep wall.
		# Broken shelves: deep only where a lobe peaks, tapering out so the face is not a ring of steps.
		var low := maxf(0.0, _shelf_push(t, 0) - 0.40) * 1.45
		var mid := maxf(0.0, _shelf_push(t, 1) - 0.40) * 1.35
		var high := maxf(0.0, _shelf_push(t, 2) - 0.40) * 1.25
		# Extra broken shelves on the screen-right face.
		var right_boost := exp(-pow(_ang_diff(t, 0.35) / 0.85, 2.0))
		low += 1.25 * right_boost
		mid += 1.05 * right_boost
		high += 0.85 * right_boost
		# Mild boost on opposite-pan face too.
		var opp_boost := exp(-pow(_ang_diff(t, 3.90) / 0.90, 2.0))
		low += 0.75 * opp_boost
		mid += 0.60 * opp_boost
		high += 0.45 * opp_boost
		var wall := 0.08 + (_buttress(t, 0) + _rib(t, 0)) * 0.72
		var wall1 := 0.04 + (_buttress(t, 1) + _rib(t, 1)) * 0.62
		var wall2 := 0.10 + (_buttress(t, 2) + _rib(t, 2)) * 0.55
		var jag := 0.72 * sin(t * 6.0 + 0.4) + 0.48 * sin(t * 11.0 - 0.7) + 0.32 * sin(t * 17.0 + 0.3)
		jag += 0.55 * right_boost * sin(t * 9.0 + 1.1)
		jag += 0.40 * exp(-pow(_ang_diff(t, 3.90) / 0.90, 2.0)) * sin(t * 10.0)
		var rib_shift := _rib(t, 0) * 0.62 + _buttress(t, 1) * 0.45
		var pts: Array[Vector3] = []
		# Uneven shelf elevations so the face is broken ledges, not regular bands.
		var y0 := 0.10 + 0.06 * sin(t * 5.0)
		var y1 := 0.18 + 0.08 * sin(t * 3.0 + 0.4)
		var y2 := 0.28 + 0.10 * sin(t * 7.0 - 0.5) + 0.05 * right_boost
		var y3 := 0.36 + 0.09 * sin(t * 4.0 + 1.1)
		var y4 := 0.45 + 0.11 * sin(t * 6.0 - 0.2)
		var y5 := 0.56 + 0.10 * sin(t * 5.0 + 0.7)
		var y6 := 0.65 + 0.09 * sin(t * 8.0)
		var y7 := 0.74 + 0.08 * sin(t * 3.5 + 0.9)
		var y8 := 0.83 + 0.07 * sin(t * 9.0 - 0.3)
		var y9 := 0.91 + 0.05 * sin(t * 4.5)
		# Extra inward shelves break the pale snow apron between town and rim.
		var apron := 0.45 * right_boost + 0.30 * exp(-pow(_ang_diff(t, 2.30) / 0.85, 2.0)) + 0.35 * exp(-pow(_ang_diff(t, 3.90) / 0.90, 2.0))
		# Steep dark face with clear horizontal shelf tops (same Y, big radial jump).
		pts.append(anchor + radial * (wall + 0.35 + rib_shift * 0.25) + Vector3(0, -0.35, 0))
		pts.append(anchor + radial * (wall + rib_shift * 0.2) + Vector3(0, top * y0, 0))
		# low shelf: wall -> deep ledge -> flat top -> back to wall
		pts.append(anchor + radial * (wall - low * 0.15) + Vector3(0, top * y1, 0))
		pts.append(anchor + radial * (wall - low - apron * 0.55) + Vector3(0, top * y1 + 0.05, 0))
		pts.append(anchor + radial * (wall - low - apron * 0.9) + Vector3(0, top * y2, 0))
		pts.append(anchor + radial * (wall1 + 0.2 + jag * 0.08) + Vector3(0, top * y3, 0))
		pts.append(anchor + radial * (wall1 + 0.15 * jag) + Vector3(0, top * y4, 0))
		# mid shelf
		pts.append(anchor + radial * (wall1 - mid * 0.2) + Vector3(0, top * y4 + 0.08, 0))
		pts.append(anchor + radial * (wall1 - mid - apron * 0.85) + Vector3(0, top * y4 + 0.12, 0))
		pts.append(anchor + radial * (wall1 - mid - apron * 1.35) + Vector3(0, top * y5, 0))
		pts.append(anchor + radial * (wall2 + 0.25) + Vector3(0, top * y6, 0))
		pts.append(anchor + radial * (wall2 + 0.18 * jag) + Vector3(0, top * y7, 0))
		# high shelf
		pts.append(anchor + radial * (wall2 - high * 0.2) + Vector3(0, top * y7 + 0.06, 0))
		pts.append(anchor + radial * (wall2 - high - apron * 0.75) + Vector3(0, top * y7 + 0.10, 0))
		pts.append(anchor + radial * (wall2 - high - apron * 1.1) + Vector3(0, top * y8, 0))
		pts.append(anchor + radial * (wall2 + 0.12) + Vector3(0, top * y9, 0))
		pts.append(anchor + radial * (wall2 + 0.04 + jag * 0.55) + Vector3(0, top - 0.55, 0))
		# Jagged crest: rock teeth rise above the snow pockets so the rim silhouette stays dark.
		var tooth := 0.35 + 0.55 * maxf(0.0, sin(t * 11.0 + 0.4)) + 0.30 * maxf(0.0, sin(t * 17.0 - 0.6))
		tooth += 0.40 * right_boost
		pts.append(anchor + radial * (0.15 + jag * 0.5 - 0.35 * right_boost) + Vector3(0, top + tooth * 0.15, 0))
		pts.append(anchor + radial * (0.55 + jag + 0.35 * tooth) + Vector3(0, top + tooth, 0))
		pts.append(anchor + radial * (0.25 + jag * 0.4) + Vector3(0, top + tooth * 0.35, 0))
		rings.append(pts)
		# Snow in crest pockets only; stay thin on the right so the edge reads as rock.
		var thick := 0.32 + 0.12 * sin(t * 3.0 + 0.5) + 0.08 * sin(t * 8.0)
		thick *= 1.0 - 0.75 * exp(-pow(_ang_diff(t, 0.35) / 0.90, 2.0))
		thick *= 1.0 - 0.35 * exp(-pow(_ang_diff(t, 3.90) / 0.95, 2.0))
		var snow_lip: Vector3 = pts[pts.size() - 1] - Vector3(0, tooth * 0.55, 0) + radial * 0.05
		var cap_h := 0.18 + 0.10 * sin(t * 4.0 + 0.3) + 0.06 * sin(t * 9.0)
		outer_top.append(snow_lip + radial * thick + Vector3(0, cap_h, 0))
		var inward := 0.55 + 0.20 * sin(t * 3.0 + 0.8) + 0.12 * sin(t * 7.0 - 0.4)
		lip_drop.append(snow_lip - radial * inward + Vector3(0, 0.10 + 0.08 * sin(t * 5.0), 0))
		cap_under.append(snow_lip + radial * thick + Vector3(0, cap_h - 0.45, 0))
	for i in steps:
		var j := (i + 1) % steps
		var a: Array = rings[i]
		var b: Array = rings[j]
		for k in a.size() - 1:
			var p0: Vector3 = a[k]
			var p1: Vector3 = a[k + 1]
			var p2: Vector3 = b[k + 1]
			var p3: Vector3 = b[k]
			st.add_vertex(p0)
			st.add_vertex(p1)
			st.add_vertex(p2)
			st.add_vertex(p0)
			st.add_vertex(p2)
			st.add_vertex(p3)
		var ti: Vector3 = a[a.size() - 1]
		var tj: Vector3 = b[b.size() - 1]
		var lift := Vector3(0, 0.08, 0)
		snow_st.add_vertex(ti + lift)
		snow_st.add_vertex(outer_top[j] + lift)
		snow_st.add_vertex(outer_top[i] + lift)
		snow_st.add_vertex(ti + lift)
		snow_st.add_vertex(tj + lift)
		snow_st.add_vertex(outer_top[j] + lift)
		snow_st.add_vertex(ti + lift)
		snow_st.add_vertex(lip_drop[j])
		snow_st.add_vertex(lip_drop[i])
		snow_st.add_vertex(ti + lift)
		snow_st.add_vertex(tj + lift)
		snow_st.add_vertex(lip_drop[j])
		snow_st.add_vertex(outer_top[i] + lift)
		snow_st.add_vertex(cap_under[j])
		snow_st.add_vertex(cap_under[i])
		snow_st.add_vertex(outer_top[i] + lift)
		snow_st.add_vertex(outer_top[j] + lift)
		snow_st.add_vertex(cap_under[j])
		var ta := float(i) / float(steps) * TAU
		var tb := float(j) / float(steps) * TAU
		var shelf_pairs := [[3, 5, 0], [8, 10, 1], [13, 15, 2]]
		for pair in shelf_pairs:
			var lip_i: int = pair[0]
			var wall_i: int = pair[1]
			var level: int = pair[2]
			# Only the deepest shelves get a thin snow cap — avoid shard triangles.
			if _shelf_push(ta, level) > 2.8 and _shelf_push(tb, level) > 2.8:
				var s0: Vector3 = a[lip_i] + Vector3(0, 0.08, 0)
				var s1: Vector3 = a[wall_i] + Vector3(0, 0.08, 0)
				var s2: Vector3 = b[wall_i] + Vector3(0, 0.08, 0)
				var s3: Vector3 = b[lip_i] + Vector3(0, 0.08, 0)
				snow_st.add_vertex(s0)
				snow_st.add_vertex(s2)
				snow_st.add_vertex(s1)
				snow_st.add_vertex(s0)
				snow_st.add_vertex(s3)
				snow_st.add_vertex(s2)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = rock
	parent.add_child(mi)
	snow_st.generate_normals()
	var sm := MeshInstance3D.new()
	sm.mesh = snow_st.commit()
	sm.material_override = snow
	parent.add_child(sm)


func _rebuild_canyon() -> void:
	var old := get_node_or_null("Canyon")
	if old:
		old.queue_free()
	var canyon := Node3D.new()
	canyon.name = "Canyon"
	add_child(canyon)

	var rock_mat := _rock_material(20.0)
	var snow_cap := BuildingFactory3D.make_mat(Color(0.64, 0.68, 0.80), 0.90)
	snow_cap.cull_mode = BaseMaterial3D.CULL_DISABLED
	var snow_mat := ShaderMaterial.new()
	snow_mat.shader = load("res://src/ui/city_view/snow_ground.gdshader")
	snow_mat.set_shader_parameter("snow_base", Color(0.62, 0.64, 0.76))
	snow_mat.set_shader_parameter("snow_cool", Color(0.50, 0.54, 0.68))
	snow_mat.set_shader_parameter("snow_warm", Color(0.74, 0.75, 0.84))

	_add_canyon_cliff(canyon, rock_mat, snow_cap)

	# Outer snow is the plateau the canyon is cut into, almost level with the rim.
	var ost := SurfaceTool.new()
	ost.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outer_steps := 112
	# Outer snow hugs the lip but sits below the crest so interior shots hit rock, not a pale ramp.
	var rings := [0.0, 3.5, 9.0, 18.0, 32.0, 48.0]
	var grid: Array = []
	for rr in rings:
		var ring: Array[Vector3] = []
		for i in outer_steps:
			var t := float(i) / float(outer_steps) * TAU
			var anchor := _rim_anchor(t)
			var radial := Vector3(anchor.x, 0.0, anchor.z).normalized()
			var thick := 1.4 + 0.55 * sin(t * 3.0 + 0.5) + 0.28 * sin(t * 7.0)
			thick += 1.2 * exp(-pow(_ang_diff(t, 0.35) / 0.90, 2.0))
			var lip := anchor + radial * (0.25 + 0.15 * sin(t * 11.0))
			var p := lip + radial * (thick + float(rr))
			var h := _rim_top(t) - 3.2 - 0.08 * float(rr) - 1.1 * exp(-pow(_ang_diff(t, 0.35) / 0.90, 2.0))
			h += 0.35 * sin(p.x * 0.16 + 0.4) * cos(p.z * 0.14) * clampf(float(rr) / 8.0, 0.0, 1.0)
			h += 0.18 * sin(p.x * 0.33 - p.z * 0.21) * clampf(float(rr) / 10.0, 0.0, 1.0)
			ring.append(Vector3(p.x, h, p.z))
		grid.append(ring)
	for r_i in rings.size() - 1:
		var a_ring: Array = grid[r_i]
		var b_ring: Array = grid[r_i + 1]
		for i in outer_steps:
			var j := (i + 1) % outer_steps
			ost.add_vertex(a_ring[i])
			ost.add_vertex(b_ring[i])
			ost.add_vertex(b_ring[j])
			ost.add_vertex(a_ring[i])
			ost.add_vertex(b_ring[j])
			ost.add_vertex(a_ring[j])
	ost.generate_normals()
	var outer_mi := MeshInstance3D.new()
	outer_mi.mesh = ost.commit()
	outer_mi.material_override = snow_mat
	canyon.add_child(outer_mi)

	# Dark talus at the cliff foot so the town snow does not read as a pale ramp into the wall.
	var talus := SurfaceTool.new()
	talus.begin(Mesh.PRIMITIVE_TRIANGLES)
	talus.set_smooth_group(-1)
	var talus_steps := 96
	for i in talus_steps:
		var j := (i + 1) % talus_steps
		var ta := float(i) / float(talus_steps) * TAU
		var tb := float(j) / float(talus_steps) * TAU
		var aa := _rim_anchor(ta)
		var ab := _rim_anchor(tb)
		var ra := Vector3(aa.x, 0.0, aa.z).normalized()
		var rb := Vector3(ab.x, 0.0, ab.z).normalized()
		var jag_a := 0.55 + 0.45 * absf(sin(ta * 7.0))
		var jag_b := 0.55 + 0.45 * absf(sin(tb * 7.0 + 0.4))
		var a0 := aa - ra * (1.1 + jag_a) + Vector3(0, 0.02, 0)
		var a1 := aa - ra * (0.15) + Vector3(0, 0.35 + 0.55 * jag_a, 0)
		var a2 := aa - ra * (0.35 + 0.4 * jag_a) + Vector3(0, 1.1 + 0.7 * jag_a, 0)
		var b0 := ab - rb * (1.1 + jag_b) + Vector3(0, 0.02, 0)
		var b1 := ab - rb * (0.15) + Vector3(0, 0.35 + 0.55 * jag_b, 0)
		var b2 := ab - rb * (0.35 + 0.4 * jag_b) + Vector3(0, 1.1 + 0.7 * jag_b, 0)
		for tri in [[a0, a1, b1], [a0, b1, b0], [a1, a2, b2], [a1, b2, b1]]:
			talus.add_vertex(tri[0])
			talus.add_vertex(tri[1])
			talus.add_vertex(tri[2])
	talus.generate_normals()
	var talus_mi := MeshInstance3D.new()
	talus_mi.mesh = talus.commit()
	talus_mi.material_override = rock_mat
	canyon.add_child(talus_mi)

	for i in 12:
		var ang := float(i) * TAU / 12.0 + 0.35
		var anchor := _rim_anchor(ang)
		var radial := Vector3(anchor.x, 0.0, anchor.z).normalized()
		var pos := anchor + radial * (5.0 + float(i % 3) * 0.9)
		pos.y = _rim_top(ang) - 0.1
		_spawn_glb_on(canyon, "res://assets/kenney/nature/tree_pineTallA.glb", pos, 2.2 + float(i % 3) * 0.25, ang)

	# Trees down on the lower snow, close to the cliff foot.
	for i in 8:
		var ang := float(i) * TAU / 8.0 + 0.7
		var anchor := _rim_anchor(ang)
		var radial := Vector3(anchor.x, 0.0, anchor.z).normalized()
		var pos := anchor - radial * (2.4 + float(i % 3) * 0.5)
		pos.y = 0.0
		if Vector2(pos.x, pos.z).length() < 13.2:
			continue
		_spawn_glb_on(canyon, "res://assets/kenney/nature/tree_pineTallA.glb", pos, 1.5 + float(i % 3) * 0.2, ang)


func _spawn_glb_on(parent: Node3D, path: String, pos: Vector3, scale: float, yaw: float) -> void:
	if not ResourceLoader.exists(path):
		return
	var scene: PackedScene = load(path)
	if scene == null:
		return
	var node: Node3D = scene.instantiate()
	node.position = pos
	node.scale = Vector3.ONE * scale
	node.rotation.y = yaw
	parent.add_child(node)
	BuildingFactory3D.paint_kenney(node, "nature")


func _add_contact_shadows() -> void:
	var old := get_node_or_null("ContactShadows")
	if old:
		old.queue_free()
	var root := Node3D.new()
	root.name = "ContactShadows"
	add_child(root)
	var mat := BuildingFactory3D.make_mat(Color(0.28, 0.36, 0.46, 0.38), 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for uid in _buildings:
		var node: Node3D = _buildings[uid]
		var shadow := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 2.3
		cyl.bottom_radius = 2.6
		cyl.height = 0.02
		shadow.mesh = cyl
		shadow.material_override = mat
		shadow.position = node.position + Vector3(0.35, 0.015, 0.25)
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(shadow)


func _rebuild_fishing() -> void:
	var old := get_node_or_null("FishingSpot")
	if old:
		old.queue_free()
	var spot := Node3D.new()
	spot.name = "FishingSpot"
	spot.position = Vector3(1.4, 0.0, -12.8)
	spot.scale = Vector3.ONE * 1.15
	add_child(spot)
	var ice := BuildingFactory3D.make_mat(Color(0.42, 0.70, 0.82), 0.22, 0.02)
	var ice_mid := BuildingFactory3D.make_mat(Color(0.30, 0.58, 0.74), 0.2)
	var ice_deep := BuildingFactory3D.make_mat(Color(0.32, 0.55, 0.70), 0.18)
	var hole := BuildingFactory3D.make_mat(Color(0.04, 0.10, 0.18), 0.1)
	var crack := BuildingFactory3D.make_mat(Color(0.86, 0.93, 0.97), 0.3)
	var wood := BuildingFactory3D.make_mat(Color(0.55, 0.36, 0.18), 0.82)
	var wood_dark := BuildingFactory3D.make_mat(Color(0.32, 0.19, 0.09), 0.8)
	var snow := BuildingFactory3D.make_mat(Color(0.88, 0.92, 0.96), 0.94)
	var stone := BuildingFactory3D.make_mat(Color(0.42, 0.38, 0.34), 0.92)

	# frozen pond: pale ice, not a flat cyan disk, with a snow bank and cracks
	spot.add_child(BuildingFactory3D.cyl(5.3, 0.08, snow, Vector3(1.3, 0.02, 0.2), 18))
	spot.add_child(BuildingFactory3D.cyl(4.6, 0.07, ice, Vector3(1.3, 0.07, 0.2), 18))
	spot.add_child(BuildingFactory3D.cyl(3.1, 0.03, ice_mid, Vector3(1.5, 0.11, 0.0), 16))
	spot.add_child(BuildingFactory3D.cyl(1.7, 0.025, ice_deep, Vector3(2.0, 0.13, -0.2), 14))
	for i in 5:
		var ang := float(i) * 0.9 + 0.3
		var cr := BuildingFactory3D.box(Vector3(1.6 + float(i % 2) * 0.5, 0.02, 0.06), crack, Vector3(1.2 + cos(ang) * 1.4, 0.145, 0.1 + sin(ang) * 1.2))
		cr.rotation.y = ang
		spot.add_child(cr)
	# ice hole with broken rim
	spot.add_child(BuildingFactory3D.cyl(1.05, 0.04, snow, Vector3(2.55, 0.15, -0.55), 12))
	spot.add_child(BuildingFactory3D.cyl(0.78, 0.06, hole, Vector3(2.55, 0.17, -0.55), 12))
	spot.add_child(BuildingFactory3D.cyl(0.42, 0.03, BuildingFactory3D.make_mat(Color(0.08, 0.18, 0.30), 0.08), Vector3(2.55, 0.19, -0.55), 10))

	# plank dock on posts, running from the hut toward the ice hole
	var dock := Node3D.new()
	dock.name = "Dock"
	dock.position = Vector3(-0.4, 0.0, 0.6)
	dock.rotation.y = deg_to_rad(-28.0)
	spot.add_child(dock)
	# solid deck with plank seams on top, so the oblique view reads a platform, not stairs
	dock.add_child(BuildingFactory3D.box(Vector3(1.55, 0.12, 4.2), wood, Vector3(0.0, 0.92, 0.35)))
	for i in 9:
		var seam := BuildingFactory3D.box(Vector3(1.58, 0.025, 0.045), wood_dark, Vector3(0.0, 0.99, 2.2 - float(i) * 0.46))
		dock.add_child(seam)
	dock.add_child(BuildingFactory3D.box(Vector3(1.7, 0.08, 0.16), wood_dark, Vector3(0.0, 0.96, 2.4)))
	dock.add_child(BuildingFactory3D.box(Vector3(1.7, 0.08, 0.16), wood_dark, Vector3(0.0, 0.96, -1.7)))
	for z in [1.9, 0.4, -1.2]:
		for x in [-0.62, 0.62]:
			dock.add_child(BuildingFactory3D.box(Vector3(0.16, 1.15, 0.16), wood_dark, Vector3(x, 0.42, z)))
	# one rail on the outer side
	dock.add_child(BuildingFactory3D.box(Vector3(0.07, 0.07, 3.6), wood_dark, Vector3(-0.7, 1.42, 0.3)))
	for z in [1.8, 0.3, -1.2]:
		dock.add_child(BuildingFactory3D.box(Vector3(0.07, 0.5, 0.07), wood_dark, Vector3(-0.7, 1.18, z)))

	var hut := Node3D.new()
	hut.position = Vector3(-3.3, 0.0, 1.8)
	hut.rotation.y = deg_to_rad(24.0)
	spot.add_child(hut)
	hut.add_child(BuildingFactory3D.box(Vector3(2.5, 1.75, 2.1), wood, Vector3(0, 0.92, 0)))
	for i in 4:
		hut.add_child(BuildingFactory3D.box(Vector3(2.56, 0.07, 2.16), wood_dark, Vector3(0, 0.32 + i * 0.38, 0)))
	BuildingFactory3D.pitched_roof(hut, 3.0, 2.5, 0.9, 1.8, wood_dark, snow)
	hut.add_child(BuildingFactory3D.box(Vector3(0.7, 1.2, 0.08), wood_dark, Vector3(0.1, 0.64, 1.08)))
	hut.add_child(BuildingFactory3D.box(Vector3(0.46, 0.4, 0.06), BuildingFactory3D.make_mat(Color(0.95, 0.78, 0.4), 0.4, 0.0, Color(1.0, 0.72, 0.28), 1.3), Vector3(-0.72, 1.08, 1.08)))
	hut.add_child(BuildingFactory3D.box(Vector3(0.34, 0.85, 0.34), stone, Vector3(0.72, 2.4, -0.3)))
	hut.add_child(BuildingFactory3D.box(Vector3(0.46, 0.1, 0.46), wood_dark, Vector3(0.72, 2.86, -0.3)))

	var rod := BuildingFactory3D.cyl(0.035, 2.2, wood_dark, Vector3(1.5, 1.15, -0.9), 6)
	rod.rotation_degrees = Vector3(22, 20, 62)
	spot.add_child(rod)
	spot.add_child(BuildingFactory3D.cyl(0.18, 0.28, BuildingFactory3D.make_mat(Color(0.55, 0.42, 0.22)), Vector3(0.7, 0.78, -0.2), 8))
	spot.add_child(BuildingFactory3D.box(Vector3(0.5, 0.26, 0.38), wood, Vector3(1.15, 0.76, 0.35)))


func _rebuild_drifts() -> void:
	var old := get_node_or_null("SnowDrifts")
	if old:
		old.queue_free()
	var root := Node3D.new()
	root.name = "SnowDrifts"
	add_child(root)
	var drift := BuildingFactory3D.make_mat(Color(0.78, 0.85, 0.93), 0.96)
	var drift_cool := BuildingFactory3D.make_mat(Color(0.62, 0.72, 0.84), 0.96)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for i in 22:
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(6.5, 16.2)
		var m := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = rng.randf_range(0.35, 0.7)
		sph.height = sph.radius * 2.0
		m.mesh = sph
		m.material_override = drift if i % 2 == 0 else drift_cool
		m.position = Vector3(cos(ang) * rad, 0.02, sin(ang) * rad)
		m.scale = Vector3(rng.randf_range(0.9, 1.4), 0.10, rng.randf_range(0.6, 1.0))
		m.rotation.y = rng.randf() * TAU
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m)
