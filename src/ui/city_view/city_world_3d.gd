extends Node3D
## 3D low-poly snow town. Oblique elevated camera, original buildings + Kenney decor.

signal building_selected(building_uid: String)

const TILE := 2.0
const MIN_DIST := 14.0
const MAX_DIST := 78.0
const DEFAULT_DIST := 36.0
const PITCH_DEG := -40.0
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
		_set_fx(node, false, true, true)
		for n in ["SteamPuffs", "SmokePuffs"]:
			var puff: Node3D = node.get_node_or_null(n)
			if puff:
				puff.visible = true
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
				_pivot.x = clampf(_pivot.x, -30.0, 30.0)
				_pivot.z = clampf(_pivot.z, -30.0, 30.0)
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


func _rebuild_canyon() -> void:
	var old := get_node_or_null("Canyon")
	if old:
		old.queue_free()
	var canyon := Node3D.new()
	canyon.name = "Canyon"
	add_child(canyon)
	var rock := BuildingFactory3D.make_mat(Color(0.46, 0.40, 0.36), 0.94)
	var rock_mid := BuildingFactory3D.make_mat(Color(0.38, 0.34, 0.32), 0.95)
	var rock_dark := BuildingFactory3D.make_mat(Color(0.50, 0.40, 0.32), 0.96)
	var strata := BuildingFactory3D.make_mat(Color(0.55, 0.48, 0.42), 0.93)
	var wall_stone := BuildingFactory3D.make_mat(Color(0.50, 0.48, 0.46), 0.9)
	var wall_dark := BuildingFactory3D.make_mat(Color(0.34, 0.32, 0.31), 0.92)
	var wall_snow := BuildingFactory3D.make_mat(Color(0.86, 0.90, 0.95), 0.94)
	var outer_snow := BuildingFactory3D.make_mat(Color(0.78, 0.84, 0.91), 0.96)
	var rim_snow := BuildingFactory3D.make_mat(Color(0.90, 0.93, 0.97), 0.95)

	# Town floor stays at y=0. A rocky cliff rises around it, and the defensive
	# wall stands on that rim so the settlement reads as sitting down in a pit.
	var cliff_in := 17.4
	var cliff_out := 21.2
	var cliff_h := 10.5
	var wall_r := 23.6
	var wall_h := 5.4
	var wall_t := 2.8

	# one tall cliff face, with a low talus at the foot, so it does not read as bleachers
	var steps := [
		[cliff_in, cliff_out, cliff_h, rock_dark],
	]
	for step in steps:
		var inner: float = step[0]
		var outer: float = step[1]
		var h: float = step[2]
		var mat: Material = step[3]
		var mid := (inner + outer) * 0.5
		var thick := outer - inner
		var span := outer * 2.0
		var boxes := [
			[Vector3(0, h * 0.5, -mid), Vector3(span, h, thick)],
			[Vector3(0, h * 0.5, mid), Vector3(span, h, thick)],
			[Vector3(-mid, h * 0.5, 0), Vector3(thick, h, span)],
			[Vector3(mid, h * 0.5, 0), Vector3(thick, h, span)],
		]
		for b in boxes:
			canyon.add_child(BuildingFactory3D.box(b[1], mat, b[0]))

	# snow ledge along the cliff lip
	var lip := (cliff_in + cliff_out) * 0.5
	var lip_t := cliff_out - cliff_in + 0.4
	canyon.add_child(BuildingFactory3D.box(Vector3(cliff_out * 2.0 + 0.4, 0.32, lip_t), rim_snow, Vector3(0, cliff_h + 0.1, -lip)))
	canyon.add_child(BuildingFactory3D.box(Vector3(cliff_out * 2.0 + 0.4, 0.32, lip_t), rim_snow, Vector3(0, cliff_h + 0.1, lip)))
	canyon.add_child(BuildingFactory3D.box(Vector3(lip_t, 0.32, cliff_out * 2.0 + 0.4), rim_snow, Vector3(-lip, cliff_h + 0.1, 0)))
	canyon.add_child(BuildingFactory3D.box(Vector3(lip_t, 0.32, cliff_out * 2.0 + 0.4), rim_snow, Vector3(lip, cliff_h + 0.1, 0)))

	# thick defensive wall standing on the rim
	var wall_base := cliff_h
	var spans := [
		[Vector3(0, wall_base + wall_h * 0.5, -wall_r), Vector3(wall_r * 2.0 + wall_t, wall_h, wall_t)],
		[Vector3(0, wall_base + wall_h * 0.5, wall_r), Vector3(wall_r * 2.0 + wall_t, wall_h, wall_t)],
		[Vector3(-wall_r, wall_base + wall_h * 0.5, 0), Vector3(wall_t, wall_h, wall_r * 2.0)],
		[Vector3(wall_r, wall_base + wall_h * 0.5, 0), Vector3(wall_t, wall_h, wall_r * 2.0)],
	]
	for span in spans:
		canyon.add_child(BuildingFactory3D.box(span[1], wall_stone, span[0]))
		var cap: Vector3 = span[1]
		canyon.add_child(BuildingFactory3D.box(Vector3(cap.x + 0.35, 0.32, cap.z + 0.35), wall_snow, span[0] + Vector3(0, wall_h * 0.5 + 0.1, 0)))
		# darker course lines
		for course in [0.28, 0.62]:
			var cy: float = wall_base + wall_h * course
			var band := Vector3(cap.x + 0.06, 0.16, cap.z + 0.06)
			canyon.add_child(BuildingFactory3D.box(band, wall_dark, Vector3(span[0].x, cy, span[0].z)))

	# battlements
	var merlon_y := wall_base + wall_h + 0.55
	for i in 11:
		var t := -18.0 + float(i) * 3.6
		for side in [-1.0, 1.0]:
			canyon.add_child(BuildingFactory3D.box(Vector3(1.15, 1.15, wall_t + 0.15), wall_stone, Vector3(t, merlon_y, side * wall_r)))
			canyon.add_child(BuildingFactory3D.box(Vector3(1.25, 0.18, wall_t + 0.25), wall_snow, Vector3(t, merlon_y + 0.62, side * wall_r)))
			canyon.add_child(BuildingFactory3D.box(Vector3(wall_t + 0.15, 1.15, 1.15), wall_stone, Vector3(side * wall_r, merlon_y, t)))
			canyon.add_child(BuildingFactory3D.box(Vector3(wall_t + 0.25, 0.18, 1.25), wall_snow, Vector3(side * wall_r, merlon_y + 0.62, t)))


	# gate towers on the near wall
	for gx in [-3.0, 3.0]:
		canyon.add_child(BuildingFactory3D.box(Vector3(2.2, wall_h + 2.6, 3.2), wall_dark, Vector3(gx, wall_base + (wall_h + 2.6) * 0.5, wall_r)))
		canyon.add_child(BuildingFactory3D.box(Vector3(2.6, 0.28, 3.6), wall_snow, Vector3(gx, wall_base + wall_h + 2.7, wall_r)))
	canyon.add_child(BuildingFactory3D.box(Vector3(3.6, 3.2, 0.4), BuildingFactory3D.make_mat(Color(0.32, 0.20, 0.11)), Vector3(0, wall_base + 1.6, wall_r - 0.2)))

	# raised snowy wilderness outside the wall
	var outer := 48.0
	var rise := cliff_h
	var outers := [
		[Vector3(0, rise * 0.5, -(cliff_out + outer) * 0.5), Vector3(outer * 2.0, rise, outer - cliff_out)],
		[Vector3(0, rise * 0.5, (cliff_out + outer) * 0.5), Vector3(outer * 2.0, rise, outer - cliff_out)],
		[Vector3(-(cliff_out + outer) * 0.5, rise * 0.5, 0), Vector3(outer - cliff_out, rise, cliff_out * 2.0)],
		[Vector3((cliff_out + outer) * 0.5, rise * 0.5, 0), Vector3(outer - cliff_out, rise, cliff_out * 2.0)],
	]
	for span in outers:
		canyon.add_child(BuildingFactory3D.box(span[1], outer_snow, span[0]))

	var far := 64.0
	var high := 12.5
	var fars := [
		[Vector3(0, high * 0.5, -(outer + far) * 0.5), Vector3(far * 2.0, high, far - outer)],
		[Vector3(0, high * 0.5, (outer + far) * 0.5), Vector3(far * 2.0, high, far - outer)],
		[Vector3(-(outer + far) * 0.5, high * 0.5, 0), Vector3(far - outer, high, outer * 2.0)],
		[Vector3((outer + far) * 0.5, high * 0.5, 0), Vector3(far - outer, high, outer * 2.0)],
	]
	for span in fars:
		canyon.add_child(BuildingFactory3D.box(span[1], rock_mid, span[0]))
		var cap2: Vector3 = span[1]
		canyon.add_child(BuildingFactory3D.box(Vector3(cap2.x, 0.4, cap2.z), rim_snow, span[0] + Vector3(0, high * 0.5, 0)))

	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 16:
		var ang := float(i) * TAU / 16.0 + 0.15
		var rad := 28.0 + float(i % 3) * 4.0
		var pos := Vector3(cos(ang) * rad, rise, sin(ang) * rad)
		_spawn_glb_on(canyon, "res://assets/kenney/nature/tree_pineTallA.glb", pos, 3.2 + float(i % 3) * 0.35, ang)
	for i in 8:
		var ang := float(i) * TAU / 8.0 + 0.5
		var pos := Vector3(cos(ang) * 36.0, rise, sin(ang) * 36.0)
		_spawn_glb_on(canyon, "res://assets/kenney/nature/rock_largeA.glb", pos, 4.2, ang)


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
		sph.radius = rng.randf_range(0.7, 1.6)
		sph.height = sph.radius * 2.0
		m.mesh = sph
		m.material_override = drift if i % 2 == 0 else drift_cool
		m.position = Vector3(cos(ang) * rad, 0.02, sin(ang) * rad)
		m.scale = Vector3(rng.randf_range(1.3, 2.2), 0.16, rng.randf_range(0.8, 1.4))
		m.rotation.y = rng.randf() * TAU
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m)
