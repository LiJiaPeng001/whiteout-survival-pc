extends Node3D
## 3D low-poly snow town. Oblique elevated camera, original buildings + Kenney decor.

signal building_selected(building_uid: String)

const TILE := 2.0
const MIN_DIST := 14.0
const MAX_DIST := 48.0
const DEFAULT_DIST := 26.0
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
	_apply_camera()


func _rebuild_paths() -> void:
	for c in paths_root.get_children():
		c.queue_free()
	var mat := BuildingFactory3D.make_mat(Color(0.48, 0.42, 0.34), 0.95)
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
	box.size = Vector3(1.35, 0.06, len)
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = mat
	mi.position = mid
	mi.look_at_from_position(mid, b, Vector3.UP)
	# look_at points -Z toward target; box length is Z so OK
	paths_root.add_child(mi)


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
		var rad := rng.randf_range(17.0, 24.0)
		var pos := Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		if _too_close_to_buildings(pos, building_pts, 4.5):
			continue
		_spawn_glb(tree_paths[placed % tree_paths.size()], pos, rng.randf_range(2.2, 3.2), rng.randf() * TAU)
		placed += 1
	for i in 10:
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(15.0, 23.0)
		var pos := Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		if _too_close_to_buildings(pos, building_pts, 3.8):
			continue
		_spawn_glb(rock_paths[i % rock_paths.size()], pos, rng.randf_range(2.4, 3.6), rng.randf() * TAU)


func _too_close_to_buildings(pos: Vector3, building_pts: Array[Vector3], min_dist: float) -> bool:
	for bp in building_pts:
		if pos.distance_to(bp) < min_dist:
			return true
	return false


func _spawn_glb(path: String, pos: Vector3, scale: float, yaw: float) -> void:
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
		var flames: Node3D = node.get_node_or_null("Flames")
		if flames:
			flames.visible = sim.hearth_on
		var puffs: Node3D = node.get_node_or_null("SmokePuffs")
		if puffs:
			puffs.visible = sim.hearth_on
		var light: OmniLight3D = node.get_node_or_null("FireLight")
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
	var f: GPUParticles3D = node.get_node_or_null("FireFX")
	var s: GPUParticles3D = node.get_node_or_null("SmokeFX")
	var st: GPUParticles3D = node.get_node_or_null("SteamFX")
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


func _setup_environment(night: bool, blizzard: bool) -> void:
	if sun == null:
		return
	if night:
		sun.light_energy = 0.45
		sun.light_color = Color(0.45, 0.55, 0.85)
		fill_light.light_energy = 0.4
		camera.environment = null
		if world_env and world_env.environment:
			world_env.environment.background_mode = Environment.BG_COLOR
			world_env.environment.background_color = Color(0.08, 0.1, 0.18) if not blizzard else Color(0.12, 0.16, 0.24)
			world_env.environment.ambient_light_color = Color(0.25, 0.3, 0.45)
			world_env.environment.ambient_light_energy = 0.4
	else:
		sun.light_energy = 1.45 if not blizzard else 0.85
		sun.light_color = Color(1.0, 0.96, 0.9) if not blizzard else Color(0.85, 0.9, 0.95)
		fill_light.light_energy = 0.28
		if world_env and world_env.environment:
			world_env.environment.background_mode = Environment.BG_COLOR
			world_env.environment.background_color = Color(0.62, 0.75, 0.88) if not blizzard else Color(0.7, 0.78, 0.86)
			world_env.environment.ambient_light_color = Color(0.75, 0.82, 0.9)
			world_env.environment.ambient_light_energy = 0.45
	if ground:
		var mat := ground.material_override as StandardMaterial3D
		if mat:
			mat.albedo_color = Color(0.68, 0.76, 0.84) if not night else Color(0.28, 0.34, 0.46)


func _process(delta: float) -> void:
	var tsec := Time.get_ticks_msec() * 0.001
	for uid in _buildings:
		var node: Node3D = _buildings[uid]
		var saw: Node3D = node.get_node_or_null("SawPivot")
		if saw and bool(saw.get_meta("spinning", false)):
			saw.rotate_x(delta * 9.0)
		var ember: MeshInstance3D = node.get_node_or_null("Ember")
		if ember and ember.visible:
			var pulse := 0.9 + 0.12 * sin(tsec * 8.0)
			ember.scale = Vector3.ONE * pulse
		var flames: Node3D = node.get_node_or_null("Flames")
		if flames and flames.visible:
			for i in flames.get_child_count():
				var ch := flames.get_child(i)
				if ch is Node3D:
					var s := 0.92 + 0.12 * sin(tsec * 10.0 + i * 1.3)
					(ch as Node3D).scale = Vector3(s, 0.9 + 0.2 * sin(tsec * 12.0 + i), s)
		for puff_name in ["SmokePuffs", "SteamPuffs"]:
			var puffs: Node3D = node.get_node_or_null(puff_name)
			if puffs and puffs.visible:
				for i in puffs.get_child_count():
					var ch := puffs.get_child(i)
					if ch is Node3D:
						var bob := 0.05 * sin(tsec * 2.5 + i)
						(ch as Node3D).position.y = (ch as Node3D).get_meta("base_y", (ch as Node3D).position.y) + bob
						if not ch.has_meta("base_y"):
							ch.set_meta("base_y", (ch as Node3D).position.y - bob)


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
