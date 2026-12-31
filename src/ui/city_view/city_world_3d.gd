extends Node3D
## 3D low-poly snow town. Oblique elevated camera, original buildings + Kenney decor.

signal building_selected(building_uid: String)

const TILE := 2.7
const MIN_DIST := 16.0
const PAN_LIMIT := 18.0
const MAX_DIST := 42.0
const DEFAULT_DIST := 23.0
const PITCH_DEG := -50.0
const YAW_DEG := 38.0
const ENTRANCE_T := 1.95
const ENTRANCE_HALF := 0.42

var _buildings: Dictionary = {} # uid -> Node3D
var _selected_uid := ""
var _pivot := Vector3(0, 0, 0)
var _distance := DEFAULT_DIST
var _yaw := YAW_DEG
var _dragging := false
var _drag_from := Vector2.ZERO
var _pivot_from := Vector3.ZERO
var _rotating := false
var _left_down := false
var _left_dragged := false
var _press_pos := Vector2.ZERO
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
	_shape_town_ground()
	_add_edge_rock()
	_hide_exterior_scenery()
	_apply_camera()


func _rebuild_paths() -> void:
	for c in paths_root.get_children():
		c.queue_free()
	var dirt := BuildingFactory3D.make_mat(Color(0.40, 0.30, 0.20), 0.96)
	if dirt is StandardMaterial3D:
		(dirt as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	var by_id: Dictionary = {}
	for def in DataLoader.buildings:
		var id := str(def.get("id", ""))
		var map_pos: Array = def.get("map_pos", [0, 0])
		by_id[id] = Vector3(float(map_pos[0]) * TILE, 0.12, float(map_pos[1]) * TILE)
	var hearth: Vector3 = by_id.get("hearth", Vector3.ZERO)
	var gate := anchor_gate_plaza()

	# Main spine: SW gate → hearth → NE hunting/study (elongation axis).
	_add_smooth_trail([
		gate,
		gate + Vector3(2.5, 0.0, -3.0),
		Vector3(-4.0, 0.04, 8.0),
		Vector3(-1.5, 0.04, 4.0),
		Vector3(2.0, 0.04, 1.5),
		hearth + Vector3(0.4, 0.0, 0.6),
		Vector3(4.5, 0.04, -3.5),
		Vector3(8.0, 0.04, -2.0),
		Vector3(10.5, 0.04, -6.5),
		Vector3(14.0, 0.04, -9.5),
	], dirt, 1.35)

	# West living C-curve (bunk / ore / infirmary).
	_add_smooth_trail([
		hearth + Vector3(-0.8, 0.0, 0.3),
		Vector3(-3.5, 0.04, -1.5),
		Vector3(-7.0, 0.04, 0.5),
		Vector3(-9.5, 0.04, -4.0),
		Vector3(-12.0, 0.04, -7.0),
	], dirt, 1.1)

	# East production loop.
	_add_smooth_trail([
		hearth + Vector3(1.0, 0.0, -0.5),
		Vector3(5.0, 0.04, 1.0),
		Vector3(9.0, 0.04, -0.5),
		Vector3(12.5, 0.04, 2.0),
		Vector3(15.0, 0.04, -1.5),
	], dirt, 1.05)

	# Soft curved spurs (3+ anchors).
	var spurs: Array = [
		["bunkhouse", [Vector3(-3.5, 0.04, -1.5), Vector3(-5.0, 0.04, -4.0), Vector3(-6.5, 0.04, -7.0)]],
		["kitchen", [Vector3(4.5, 0.04, -3.5), Vector3(7.0, 0.04, -7.0), Vector3(9.0, 0.04, -10.0)]],
		["infirmary_hut", [Vector3(-7.0, 0.04, 0.5), Vector3(-9.0, 0.04, 2.5), Vector3(-11.0, 0.04, 3.5)]],
		["lumber_camp", [Vector3(9.0, 0.04, -0.5), Vector3(12.0, 0.04, -2.5), Vector3(14.5, 0.04, -3.5)]],
		["hunting_lodge", [Vector3(10.5, 0.04, -6.5), Vector3(14.0, 0.04, -10.0), Vector3(17.0, 0.04, -13.0)]],
		["study_hall", [Vector3(8.0, 0.04, -2.0), Vector3(7.0, 0.04, -8.0), Vector3(8.5, 0.04, -14.0)]],
		["ore_pit", [Vector3(-9.5, 0.04, -4.0), Vector3(-12.0, 0.04, -8.0), Vector3(-15.0, 0.04, -12.0)]],
		["fuel_pit", [Vector3(-1.5, 0.04, 4.0), Vector3(-3.5, 0.04, 5.5), Vector3(-4.0, 0.04, 7.0)]],
		["storehouse", [Vector3(12.5, 0.04, 2.0), Vector3(14.0, 0.04, 4.0), Vector3(15.5, 0.04, 5.5)]],
		["march_hall", [Vector3(-4.0, 0.04, 8.0), Vector3(-2.0, 0.04, 10.0), Vector3(-1.0, 0.04, 11.5)]],
		["shield_barracks", [Vector3(-4.0, 0.04, 8.0), Vector3(-7.5, 0.04, 9.0), Vector3(-10.0, 0.04, 9.5)]],
		["spear_barracks", [Vector3(-1.5, 0.04, 4.0), Vector3(1.5, 0.04, 7.0), Vector3(3.5, 0.04, 9.0)]],
		["bow_barracks", [Vector3(12.5, 0.04, 2.0), Vector3(14.0, 0.04, 5.5), Vector3(15.5, 0.04, 8.0)]],
		["rest_ward", [Vector3(9.0, 0.04, -0.5), Vector3(10.0, 0.04, 1.5), Vector3(11.5, 0.04, 2.5)]],
	]
	for item in spurs:
		var id: String = item[0]
		if not by_id.has(id):
			continue
		var mid: Array = item[1]
		var pts: Array = []
		for p in mid:
			pts.append(p)
		pts.append(by_id[id])
		_add_smooth_trail(pts, dirt, 0.9)


func anchor_gate_plaza() -> Vector3:
	# Plaza just inside the mouth — gate itself sits on the rim gap.
	var anchor := _rim_anchor(ENTRANCE_T)
	var radial := Vector3(anchor.x, 0.0, anchor.z).normalized()
	return Vector3(anchor.x, 0.12, anchor.z) - radial * 2.2


func _add_smooth_trail(anchors: Array, dirt: Material, width: float) -> void:
	if anchors.size() < 2:
		return
	var pts := _catmull_points(anchors, 5)
	if pts.size() < 2:
		return
	_extrude_smooth_ribbon(pts, width, 0.06, dirt, 0.08)


func _catmull_points(anchors: Array, subdiv: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n := anchors.size()
	if n == 2:
		for i in subdiv + 1:
			var u := float(i) / float(subdiv)
			# Force a soft mid bulge even on 2-point segments.
			var mid_push := Vector3(-(anchors[1] as Vector3).z + (anchors[0] as Vector3).z, 0, (anchors[1] as Vector3).x - (anchors[0] as Vector3).x)
			if mid_push.length() > 0.001:
				mid_push = mid_push.normalized() * (anchors[0] as Vector3).distance_to(anchors[1] as Vector3) * 0.18
			var p := (anchors[0] as Vector3).lerp(anchors[1] as Vector3, u)
			p += mid_push * sin(u * PI)
			p.y = 0.12
			out.append(p)
		return out
	for i in n - 1:
		var p0: Vector3 = anchors[maxi(i - 1, 0)]
		var p1: Vector3 = anchors[i]
		var p2: Vector3 = anchors[i + 1]
		var p3: Vector3 = anchors[mini(i + 2, n - 1)]
		for s in subdiv:
			var u := float(s) / float(subdiv)
			var u2 := u * u
			var u3 := u2 * u
			var p := 0.5 * (
				(2.0 * p1) +
				(-p0 + p2) * u +
				(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2 +
				(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3
			)
			p.y = 0.12
			out.append(p)
	out.append(anchors[n - 1])
	return out


func _extrude_smooth_ribbon(pts: Array[Vector3], width: float, height: float, mat: Material, y_bias: float = 0.0) -> void:
	var n := pts.size()
	if n < 2:
		return
	var lefts: Array[Vector3] = []
	var rights: Array[Vector3] = []
	var half := width * 0.5
	for i in n:
		var tan: Vector3
		if i == 0:
			tan = pts[1] - pts[0]
		elif i == n - 1:
			tan = pts[n - 1] - pts[n - 2]
		else:
			tan = pts[i + 1] - pts[i - 1]
		if tan.length() < 0.0001:
			tan = Vector3(1, 0, 0)
		var side := Vector3(-tan.z, 0.0, tan.x).normalized()
		lefts.append(pts[i] - side * half)
		rights.append(pts[i] + side * half)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.UP
	for i in n - 1:
		var y := height * 0.5 + y_bias
		var a := lefts[i] + Vector3(0, y, 0)
		var b := rights[i] + Vector3(0, y, 0)
		var c := rights[i + 1] + Vector3(0, y, 0)
		var d := lefts[i + 1] + Vector3(0, y, 0)
		for v in [a, d, c, a, c, b]:
			st.set_normal(up)
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var sm := StandardMaterial3D.new()
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0.40, 0.30, 0.20)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paths_root.add_child(mi)



func _add_path_segment(a: Vector3, b: Vector3, mat: Material) -> void:
	var mid := (a + b) * 0.5
	var side := Vector3(-(b.z - a.z), 0.0, b.x - a.x)
	if side.length() > 0.001:
		side = side.normalized() * minf(3.5, a.distance_to(b) * 0.35)
	_add_smooth_trail([a, mid + side, b], mat, 1.0)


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
		var rad := rng.randf_range(16.0, 22.0)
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
		elif child is Node3D and child.name not in ["PickBody", "Label", "Subtitle", "SelectRing", "FireFX", "SmokeFX", "SteamFX", "SawdustFX", "FireLight", "SawPivot", "Ember", "SteamPuffs", "SmokePuffs", "Flames"]:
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
		_yaw = -10.0
		# Keep the look target toward town center so the rim does not swallow the saw.
		_pivot = node.position * 0.55 + Vector3(0.2, 0.0, 0.15)
		_distance = clampf(_distance, MIN_DIST, DEFAULT_DIST)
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
							piece.position.y = base_y + phase * 1.05
							piece.position.x = base_x + sin(tsec * 1.7 + float(i) * 0.9) * 0.14
							var fade := 0.70 + 0.30 * sin(phase * PI)
							var s := (0.90 + phase * 0.35) * fade
							piece.scale = Vector3(s, s, s)
						else:
							piece.position.y = base_y + phase * 1.2
							piece.position.x = base_x + sin(tsec * 1.4 + float(i)) * 0.06
							var grow := (0.85 + phase * 0.4) * (0.75 + 0.25 * sin(phase * PI))
							piece.scale = Vector3(grow, grow, grow)


func handle_input(event: InputEvent, viewport_size: Vector2) -> void:
	if event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		if mg.factor > 0.0:
			zoom_center(mg.factor)
		return
	if event is InputEventPanGesture:
		var pg := event as InputEventPanGesture
		_pan_by_pixels(pg.delta * 18.0)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_left_down = true
				_left_dragged = false
				_dragging = false
				_rotating = false
				_press_pos = mb.position
				_drag_from = mb.position
				_pivot_from = _pivot
			else:
				if _left_down and not _left_dragged:
					_try_pick(mb.position, viewport_size)
				_left_down = false
				_dragging = false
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
		if _left_down:
			if mm.position.distance_to(_press_pos) > 6.0:
				_left_dragged = true
				_dragging = true
			if _left_dragged:
				_pan_from_drag(mm.position)
			return
		if _dragging:
			var delta_px: Vector2 = mm.position - _drag_from
			if _rotating:
				_yaw += delta_px.x * 0.25
				_drag_from = mm.position
				_apply_camera()
			else:
				_pan_from_drag(mm.position)
		else:
			_hover_pick(mm.position, viewport_size)


func _pan_from_drag(pos: Vector2) -> void:
	var delta_px: Vector2 = pos - _drag_from
	var right := Vector3(cos(deg_to_rad(_yaw)), 0, -sin(deg_to_rad(_yaw)))
	var forward := Vector3(sin(deg_to_rad(_yaw)), 0, cos(deg_to_rad(_yaw)))
	var sens := _distance * 0.0025
	_pivot = _pivot_from - right * delta_px.x * sens - forward * delta_px.y * sens
	_clamp_pivot()
	_apply_camera()


func _pan_by_pixels(delta_px: Vector2) -> void:
	var right := Vector3(cos(deg_to_rad(_yaw)), 0, -sin(deg_to_rad(_yaw)))
	var forward := Vector3(sin(deg_to_rad(_yaw)), 0, cos(deg_to_rad(_yaw)))
	var sens := _distance * 0.0025
	_pivot -= right * delta_px.x * sens + forward * delta_px.y * sens
	_clamp_pivot()
	_apply_camera()


func _clamp_pivot() -> void:
	# Soft box clamp plus radial keep-away so the camera never sits inside cliff faces.
	_pivot.x = clampf(_pivot.x, -PAN_LIMIT, PAN_LIMIT)
	_pivot.z = clampf(_pivot.z, -PAN_LIMIT, PAN_LIMIT)
	_pivot.y = 0.0
	var radial := Vector2(_pivot.x, _pivot.z).length()
	var max_r := lerpf(PAN_LIMIT, PAN_LIMIT * 0.92, clampf((MAX_DIST - _distance) / maxf(MAX_DIST - MIN_DIST, 0.01), 0.0, 1.0))
	if radial > max_r and radial > 0.001:
		var s := max_r / radial
		_pivot.x *= s
		_pivot.z *= s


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
	# Larger irregular pit so the spread-out town sits inside with breathing room.
	var r := 24.5
	r += 1.55 * sin(t * 2.0 + 0.25)
	r += 1.05 * sin(t * 3.0 - 0.85)
	r += 0.62 * sin(t * 5.0 + 1.5)
	r += 0.36 * sin(t * 8.0 - 0.5) + 0.24 * sin(t * 12.0 + 0.9)
	r -= _bay(t, 0.50, 0.40, 1.65)
	r -= _bay(t, 2.35, 0.36, 1.55)
	r -= _bay(t, 4.05, 0.42, 1.60)
	r -= _bay(t, 5.20, 0.30, 1.15)
	r += _bay(t, 1.35, 0.32, 1.40)
	r += _bay(t, 3.20, 0.30, 1.30)
	r += _bay(t, 5.55, 0.34, 1.20)
	# Soften side pull-ins — facing slabs no longer need to sit on the building ring.
	var left_arc := exp(-pow(_ang_diff(t, 2.48) / 0.90, 2.0))
	var right_arc := exp(-pow(_ang_diff(t, 5.60) / 0.95, 2.0))
	r -= 1.10 * left_arc
	r -= 0.95 * right_arc
	# Lower-left mouth: open a narrow bay, then pinch flanks so walls funnel in.
	var entrance := exp(-pow(_ang_diff(t, ENTRANCE_T) / ENTRANCE_HALF, 2.0))
	r += 1.6 * entrance
	# Flank pinch — walls gradually tuck toward the mouth (严丝合缝 gap).
	var pinch_l := exp(-pow(_ang_diff(t, ENTRANCE_T - ENTRANCE_HALF - 0.35) / 0.55, 2.0))
	var pinch_r := exp(-pow(_ang_diff(t, ENTRANCE_T + ENTRANCE_HALF + 0.35) / 0.55, 2.0))
	r -= 2.8 * pinch_l
	r -= 2.8 * pinch_r
	r += 1.20 * exp(-pow(_ang_diff(t, 0.35) / 0.95, 2.0))
	r += 0.85 * exp(-pow(_ang_diff(t, 3.90) / 1.00, 2.0))
	# Stretch the pit toward upper-right (NE, t~5.5) away from the SW mouth.
	r += 6.5 * exp(-pow(_ang_diff(t, 5.50) / 1.25, 2.0))
	r += 3.5 * exp(-pow(_ang_diff(t, 0.10) / 0.95, 2.0))
	return maxf(r, 19.5)


func _rim_top(t: float) -> float:
	# Lower crest: town sits deeper in the pit; high view still clears the rim.
	var h := 11.0
	h += 1.35 * sin(t * 2.0 + 0.15)
	h += 0.95 * sin(t * 3.0 - 0.65)
	h += 0.65 * sin(t * 4.5 + 1.2)
	h += 0.38 * sin(t * 7.0 + 0.4)
	h += 0.20 * sin(t * 11.0) + 0.12 * sin(t * 15.0 + 0.7)
	h -= _bay(t, 1.05, 0.34, 1.2)
	h += _bay(t, 3.7, 0.32, 1.0)
	h -= _bay(t, 5.0, 0.30, 0.9)
	h += _bay(t, 0.25, 0.50, 0.8)
	h += _bay(t, 3.85, 0.45, 0.7)
	# Entrance mouth is much lower so the gate reads as the blocker, not a cliff slab.
	var entrance := exp(-pow(_ang_diff(t, ENTRANCE_T) / ENTRANCE_HALF, 2.0))
	h = lerpf(h, 2.4, entrance)
	return maxf(h, 3.0)


func _lobe(t: float, center: float, width: float) -> float:
	var d := _ang_diff(t, center) / width
	return exp(-d * d)


func _shelf_push(t: float, level: int) -> float:
	# Sparse broken ledges — only a few lobes, never deep enough to cover buildings.
	var push := 0.04
	if level == 0:
		push += 0.55 * _lobe(t, 1.10, 0.28)
		push += 0.48 * _lobe(t, 2.80, 0.26)
		push += 0.52 * _lobe(t, 4.50, 0.30)
	elif level == 1:
		push += 0.45 * _lobe(t, 0.40, 0.26)
		push += 0.50 * _lobe(t, 3.10, 0.28)
		push += 0.42 * _lobe(t, 5.20, 0.26)
	else:
		push += 0.38 * _lobe(t, 1.90, 0.26)
		push += 0.44 * _lobe(t, 4.00, 0.28)
	return push


func _buttress(t: float, level: int) -> float:
	var a := 0.95 * sin(t * 3.5 + float(level) * 1.3) + 0.55 * sin(t * 6.5 - float(level) * 0.8)
	a += 1.10 * _lobe(t, 1.15 + float(level) * 0.85, 0.30)
	a -= 0.70 * _lobe(t, 3.0 + float(level) * 0.5, 0.28)
	a += 0.65 * _lobe(t, 4.6 + float(level) * 0.4, 0.24)
	return a


func _rib(t: float, level: int) -> float:
	var seg := floorf(t / TAU * 28.0 + float(level) * 0.41)
	var n := sin(seg * 12.9898 + float(level) * 4.1) * 43758.5453
	n = n - floorf(n)
	return (n - 0.42) * 2.1


func _rim_anchor(t: float) -> Vector3:
	var base_r := _rim_radius(t)
	return Vector3(cos(t) * base_r * 1.00, 0.0, sin(t) * base_r * 0.96)



func _add_canyon_cliff(parent: Node3D, rock: Material, snow: Material) -> void:
	var steps := 144
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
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
		var near_cam := exp(-pow(_ang_diff(t, 0.35) / 0.95, 2.0))
		var opp_side := exp(-pow(_ang_diff(t, 3.90) / 1.00, 2.0))
		# Screen-left (~t 2.48) and screen-right (~t 5.60) at yaw 38 — force dark rock faces here.
		var left_arc := exp(-pow(_ang_diff(t, 2.48) / 0.85, 2.0))
		var right_arc := exp(-pow(_ang_diff(t, 5.60) / 0.90, 2.0))
		var fish_arc := exp(-pow(_ang_diff(t, 4.72) / 0.75, 2.0))
		var side_face := maxf(left_arc, maxf(right_arc, fish_arc))
		var foot_out := 2.35 + 0.70 * near_cam + 0.45 * opp_side + 1.10 * side_face
		var protrude := (_buttress(t, 0) * 0.85 + _rib(t, 0) * 1.05 + _buttress(t, 1) * 0.55)
		protrude += 1.25 * side_face * (0.55 + 0.45 * sin(t * 7.0 + 1.1))
		var jag := 0.70 * sin(t * 3.2 + 0.2) + 0.45 * sin(t * 6.8 - 0.5) + 0.28 * sin(t * 11.5 + 0.7)
		jag += 0.55 * side_face * sin(t * 9.5 + 0.4)
		var notch := maxf(0.0, _shelf_push(t, 0) - 0.20) * (0.70 + 0.55 * side_face)
		var notch2 := maxf(0.0, _shelf_push(t, 1) - 0.20) * (0.65 + 0.50 * side_face)
		var pts: Array[Vector3] = []
		# Keep mid-wall radial nearly constant so the inner face reads as a steep cliff, not a pale slope.
		var y0 := 0.05 + 0.03 * sin(t * 5.0)
		var y1 := 0.16 + 0.05 * sin(t * 2.8 + 0.4)
		var y2 := 0.30 + 0.06 * sin(t * 4.6 - 0.3)
		var y3 := 0.46 + 0.06 * sin(t * 3.5 + 0.8)
		var y4 := 0.62 + 0.05 * sin(t * 6.2)
		var y5 := 0.78 + 0.05 * sin(t * 4.0 + 0.5)
		var y6 := 0.90 + 0.03 * sin(t * 7.0)
		var wall0 := 1.35 + protrude * 0.55 + 0.85 * side_face
		# Mild height lift only — tall side slabs were filling the frame on pan.
		top += 0.25 * side_face
		# Cut the lower canyon mouth open for the entrance / city wall.
		var entrance_w := exp(-pow(_ang_diff(t, ENTRANCE_T) / ENTRANCE_HALF, 2.0))
		top = lerpf(top, 2.8, entrance_w)
		pts.append(anchor + radial * (wall0 + foot_out) + Vector3(0, -0.55, 0))
		pts.append(anchor + radial * (wall0 + 0.25 + jag * 0.35) + Vector3(0, top * y0, 0))
		pts.append(anchor + radial * (wall0 + 0.05 + jag * 0.55 + protrude * 0.20) + Vector3(0, top * y1, 0))
		pts.append(anchor + radial * (wall0 - notch * 0.55 + jag * 0.20) + Vector3(0, top * y1 + 0.08, 0))
		pts.append(anchor + radial * (wall0 - notch * 0.85 + jag * 0.10) + Vector3(0, top * y2, 0))
		pts.append(anchor + radial * (wall0 + 0.55 + jag * 0.40 + protrude * 0.30) + Vector3(0, top * y2 + 0.10, 0))
		pts.append(anchor + radial * (wall0 + 0.08 + jag * 0.25) + Vector3(0, top * y3, 0))
		pts.append(anchor + radial * (wall0 - notch2 * 0.55 + jag * 0.15) + Vector3(0, top * y3 + 0.08, 0))
		pts.append(anchor + radial * (wall0 - notch2 * 0.75 + jag * 0.12) + Vector3(0, top * y4, 0))
		pts.append(anchor + radial * (wall0 + 0.50 + protrude * 0.28 + jag * 0.35) + Vector3(0, top * y4 + 0.08, 0))
		pts.append(anchor + radial * (wall0 + 0.12 + jag * 0.22) + Vector3(0, top * y5, 0))
		pts.append(anchor + radial * (wall0 + 0.30 + jag * 0.45) + Vector3(0, top * y6, 0))
		var lip_j := 0.28 + 0.35 * maxf(0.0, sin(t * 4.0 + 0.15)) + 0.22 * maxf(0.0, sin(t * 9.0 - 0.6))
		lip_j += 0.40 * side_face
		# Broken lip: stay near wall0 so snow does not form a long pale slope into the pit.
		pts.append(anchor + radial * (wall0 - 0.55 + jag * 0.30) + Vector3(0, top + lip_j * 0.05, 0))
		pts.append(anchor + radial * (wall0 + 0.15 + jag * 0.55 + lip_j * 0.25) + Vector3(0, top + lip_j * 0.65, 0))
		pts.append(anchor + radial * (wall0 - 0.20 + jag * 0.20) + Vector3(0, top + lip_j * 0.18, 0))
		rings.append(pts)
		var thick := 0.55 + 0.22 * sin(t * 2.4 + 0.3) + 0.12 * sin(t * 5.8)
		# CliffSnowCap was a huge pale shelf. On left/right/fishing keep only a broken lip.
		if side_face > 0.20:
			thick = 0.12 + 0.35 * absf(sin(t * 9.0 + 0.4))
			if absf(sin(t * 6.5)) < 0.15:
				thick = 0.02
		else:
			thick *= 0.85
		var snow_lip: Vector3 = pts[pts.size() - 1] - Vector3(0, lip_j * 0.15, 0) + radial * 0.08
		var cap_h := 0.18 + 0.22 * absf(sin(t * 5.5 + 0.2)) * (0.35 + 0.65 * (1.0 - side_face))
		if side_face > 0.20:
			cap_h = 0.08 + 0.28 * maxf(0.0, sin(t * 7.2 + 1.1))
		outer_top.append(snow_lip + radial * thick + Vector3(0, cap_h, 0))
		var inward := 0.04 + 0.03 * sin(t * 3.2)
		lip_drop.append(snow_lip - radial * inward + Vector3(0, 0.02 + 0.02 * sin(t * 5.0), 0))
		cap_under.append(snow_lip + radial * thick + Vector3(0, cap_h - 0.35, 0))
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
		var lift := Vector3(0, 0.06, 0)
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
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "CliffRock"
	mi.mesh = st.commit()
	mi.material_override = rock
	parent.add_child(mi)
	snow_st.generate_normals()
	var sm := MeshInstance3D.new()
	sm.name = "CliffSnowCap"
	sm.mesh = snow_st.commit()
	sm.material_override = snow
	parent.add_child(sm)
	_add_rim_rock_masses(parent, rock, snow)



func _add_rim_rock_masses(parent: Node3D, rock: Material, snow: Material) -> void:
	# Irregular faceted outcrops on the outer crest — especially left/right screen rims.
	# No BoxMesh crates: each chunk is a jittered polyhedron via SurfaceTool.
	var seeds: Array[float] = []
	for i in 48:
		seeds.append(float(i) / 48.0 * TAU + 0.07)
	for t in seeds:
		var left_arc := exp(-pow(_ang_diff(t, 2.48) / 0.95, 2.0))
		var right_arc := exp(-pow(_ang_diff(t, 5.60) / 1.00, 2.0))
		var side_face := maxf(left_arc, right_arc)
		var near_cam := exp(-pow(_ang_diff(t, 0.35) / 1.05, 2.0))
		var opp_side := exp(-pow(_ang_diff(t, 3.90) / 1.10, 2.0))
		# Prefer left/right; skip bottom camera cone and sparse-fill elsewhere.
		var keep := side_face > 0.18
		if not keep:
			var skip := sin(t * 9.1 + 1.3) * 43758.5453
			skip = skip - floorf(skip)
			if skip < 0.62 or near_cam > 0.20 or opp_side > 0.22:
				continue
		elif near_cam > 0.35:
			continue
		var anchor := _rim_anchor(t)
		var radial := Vector3(anchor.x, 0.0, anchor.z).normalized()
		var tangent := Vector3(-radial.z, 0.0, radial.x)
		var top := _rim_top(t) + 2.0 * side_face
		var out := 1.55 + 1.10 * side_face + 0.55 * sin(t * 5.0)
		var up := top - 1.10 - 1.40 * (1.0 - side_face) * 0.35
		var pos := anchor + radial * out + Vector3(0, up, 0)
		if Vector2(pos.x, pos.z).length() < 15.8:
			pos = anchor + radial * (out + 1.4) + Vector3(0, up, 0)
		var scale := 1.15 + 1.35 * side_face
		_add_irregular_rock(parent, rock, snow, pos, radial, tangent, t, scale, side_face > 0.25)


func _add_irregular_rock(parent: Node3D, rock: Material, snow: Material, pos: Vector3, radial: Vector3, tangent: Vector3, t: float, scale: float, with_snow: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	# Faceted blob: base ring + mid ring + peak, jittered so it never reads as a box.
	var base: Array[Vector3] = []
	var mid: Array[Vector3] = []
	var n := 6
	for i in n:
		var a := float(i) / float(n) * TAU
		var jx := 0.55 + 0.45 * absf(sin(t * 4.3 + a * 2.1 + float(i)))
		var jz := 0.45 + 0.40 * absf(cos(t * 3.7 - a * 1.7 + float(i) * 0.7))
		var jy := 0.15 * sin(t * 6.0 + float(i))
		var offset := (radial * cos(a) * jx + tangent * sin(a) * jz) * scale
		base.append(pos + offset + Vector3(0, -0.35 * scale + jy, 0) - radial * 0.15 * scale)
		var mx := 0.70 + 0.50 * absf(sin(t * 5.1 + a * 3.0))
		var mz := 0.55 + 0.45 * absf(cos(t * 4.4 + a * 2.4))
		var my := (0.85 + 0.75 * absf(sin(t * 2.9 + float(i)))) * scale
		mid.append(pos + (radial * cos(a + 0.2) * mx + tangent * sin(a + 0.2) * mz) * scale * 0.85 + Vector3(0, my, 0) + radial * 0.20 * scale)
	var peak := pos + radial * (0.35 * scale) + Vector3(0, (1.55 + 0.85 * absf(sin(t * 3.3))) * scale, 0) + tangent * (0.15 * sin(t * 8.0) * scale)
	for i in n:
		var j := (i + 1) % n
		# base sides
		st.add_vertex(base[i])
		st.add_vertex(mid[i])
		st.add_vertex(mid[j])
		st.add_vertex(base[i])
		st.add_vertex(mid[j])
		st.add_vertex(base[j])
		# to peak
		st.add_vertex(mid[i])
		st.add_vertex(peak)
		st.add_vertex(mid[j])
	# bottom cap
	var bottom := pos - radial * 0.1 * scale + Vector3(0, -0.55 * scale, 0)
	for i in n:
		var j := (i + 1) % n
		st.add_vertex(bottom)
		st.add_vertex(base[j])
		st.add_vertex(base[i])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = rock
	parent.add_child(mi)
	if with_snow:
		var cap := MeshInstance3D.new()
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		st2.set_smooth_group(-1)
		var snow_peak := peak + Vector3(0, 0.12 * scale, 0)
		for i in n:
			var j := (i + 1) % n
			var a := mid[i] + Vector3(0, 0.08 * scale, 0) - radial * 0.05
			var b := mid[j] + Vector3(0, 0.08 * scale, 0) - radial * 0.05
			st2.add_vertex(a)
			st2.add_vertex(snow_peak)
			st2.add_vertex(b)
		st2.generate_normals()
		cap.mesh = st2.commit()
		cap.material_override = snow
		parent.add_child(cap)


func _add_facing_cliff_walls(parent: Node3D, rock: Material, snow: Material) -> void:
	# Camera-facing irregular rock walls with broken snow lips + mid-face snow shelves.
	# Proof (cf11b_proof): LeftCliff owns default left silhouette — hide_LeftCliff restores pale Ground.
	# FishingSpot is at (1.4, 0, -12.8); FishCliff sits behind it as an amphitheater.
	var specs: Array = [
		# Kept far outside the expanded town ring so pans never eat a dark wall face.
		{"dir": Vector3(-0.82, 0.0, 0.57).normalized(), "name": "LeftCliff", "lat": 9.0, "dist": 18.5, "h": 4.4},
		{"dir": Vector3(0.82, 0.0, -0.57).normalized(), "name": "RightCliff", "lat": 8.6, "dist": 18.8, "h": 4.2},
		{"dir": Vector3(0.08, 0.0, -1.0).normalized(), "name": "FishCliff", "lat": 10.5, "dist": 21.0, "h": 4.0},
		{"dir": Vector3(0.92, 0.0, -0.38).normalized(), "name": "FishLeftCliff", "lat": 7.2, "dist": 19.0, "h": 3.8},
	]
	for spec in specs:
		var center_dir: Vector3 = spec["dir"]
		var tangent := Vector3(-center_dir.z, 0.0, center_dir.x)
		var dist: float = spec["dist"]
		var lat: float = spec["lat"]
		var wall_h: float = spec["h"]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		var snow_st := SurfaceTool.new()
		snow_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var cols := 14
		var rows := 9
		var grid: Array = []
		for i in cols + 1:
			var u := float(i) / float(cols)
			var across := (u - 0.5) * lat
			# jagged silhouette — not a regular grid ridge
			var jag_u := 0.85 * sin(u * 13.0 + dist * 0.7) + 0.55 * sin(u * 27.0 + 1.3) + 0.35 * sin(u * 41.0)
			var col: Array[Vector3] = []
			for j in rows + 1:
				var v := float(j) / float(rows)
				var y := -0.35 + wall_h * v + 2.2 * sin(u * 7.0 + float(j) * 0.9) * v * (1.0 - v * 0.3)
				# shelves: push out on some bands so top normals catch snow in the rock shader
				var shelf := 0.0
				var band := sin(u * 9.0 + float(j) * 1.7 + dist)
				var band2 := sin(u * 19.0 + float(j) * 3.1)
				if band > 0.15 and v > 0.25 and v < 0.92:
					shelf = 0.7 + 1.1 * band + 0.35 * band2
				elif band < -0.4:
					shelf = -0.85 * absf(band)
				# occasional deep recess for broken look
				if sin(u * 31.0 + float(j)) > 0.82:
					shelf -= 1.1
				var out := jag_u + shelf + 0.55 * sin(float(j) * 1.4 + u * 4.5)
				var p := center_dir * (dist + out * 0.40) + tangent * (across + 0.35 * sin(float(j) * 1.9 + u * 3.0))
				p.y = y
				var xz := Vector2(p.x, p.z).length()
				# keep outside building ring (~10) except FishCliff which is far south
				var min_r := 14.2
				if str(spec["name"]).begins_with("Fish"):
					min_r = 15.0
				if xz < min_r:
					p = Vector3(p.x, y, p.z) * (min_r / maxf(xz, 0.01))
					p.y = y
				col.append(p)
			grid.append(col)
		for i in cols:
			for j in rows:
				var a: Vector3 = grid[i][j]
				var b: Vector3 = grid[i + 1][j]
				var c: Vector3 = grid[i + 1][j + 1]
				var d: Vector3 = grid[i][j + 1]
				st.add_vertex(a)
				st.add_vertex(d)
				st.add_vertex(c)
				st.add_vertex(a)
				st.add_vertex(c)
				st.add_vertex(b)
				# mid-face snow shelves: whenever a row is a strong shelf band, add a snow slab on top of the ledge
				var vmid := (float(j) + 0.5) / float(rows)
				var umid := (float(i) + 0.5) / float(cols)
				var shelf_n := sin(umid * 9.0 + float(j) * 1.7 + dist)
				if shelf_n > 0.35 and vmid > 0.30 and vmid < 0.88 and sin(umid * 14.0 + float(j)) > -0.2:
					var rad := center_dir
					var lift := 0.12 + 0.18 * absf(sin(float(i) * 2.7))
					var out_s := 0.35 + 0.55 * shelf_n
					var a_s := a + Vector3(0, lift, 0) + rad * 0.05
					var b_s := b + Vector3(0, lift, 0) + rad * 0.05
					var a_o := a + Vector3(0, lift + 0.08, 0) + rad * out_s
					var b_o := b + Vector3(0, lift + 0.06, 0) + rad * (out_s * 0.9)
					snow_st.add_vertex(a_s)
					snow_st.add_vertex(a_o)
					snow_st.add_vertex(b_o)
					snow_st.add_vertex(a_s)
					snow_st.add_vertex(b_o)
					snow_st.add_vertex(b_s)
				# broken uneven top snow lip
				if j >= rows - 1:
					var gap := sin(float(i) * 5.3 + dist * 1.1) + 0.35 * sin(float(i) * 11.0)
					if gap < -0.65:
						continue  # missing chunks
					if gap > 0.75 and sin(float(i) * 3.0) > 0.3:
						continue  # extra gaps for irregularity
					var lift2 := 0.45 + 1.35 * absf(sin(float(i) * 2.9 + 0.7))
					var out_a := 0.75 + 1.45 * absf(sin(float(i) * 4.1))
					var out_b := 0.65 + 1.55 * absf(cos(float(i) * 3.7 + 0.4))
					var rad_a := Vector3(a.x, 0, a.z).normalized()
					var rad_b := Vector3(b.x, 0, b.z).normalized()
					# overhang lip with height jitter
					var a2 := a + Vector3(0, lift2, 0) + rad_a * out_a
					var b2 := b + Vector3(0, lift2 * (0.55 + 0.55 * absf(sin(float(i) * 1.8))), 0) + rad_b * out_b
					var a3 := a + Vector3(0, 0.08, 0) + rad_a * 0.08
					var b3 := b + Vector3(0, 0.08, 0) + rad_b * 0.08
					# top crust
					snow_st.add_vertex(a3)
					snow_st.add_vertex(a2)
					snow_st.add_vertex(b2)
					snow_st.add_vertex(a3)
					snow_st.add_vertex(b2)
					snow_st.add_vertex(b3)
					# drooping underside for thickness
					var a4 := a2 - Vector3(0, 0.35 + 0.25 * absf(sin(float(i))), 0) + rad_a * 0.15
					var b4 := b2 - Vector3(0, 0.30 + 0.20 * absf(cos(float(i))), 0) + rad_b * 0.12
					snow_st.add_vertex(a2)
					snow_st.add_vertex(a4)
					snow_st.add_vertex(b4)
					snow_st.add_vertex(a2)
					snow_st.add_vertex(b4)
					snow_st.add_vertex(b2)
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.name = str(spec["name"])
		mi.mesh = st.commit()
		mi.material_override = rock
		parent.add_child(mi)
		snow_st.generate_normals()
		var sm := MeshInstance3D.new()
		sm.name = str(spec["name"]) + "Snow"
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
	var snow_cap := BuildingFactory3D.make_mat(Color(0.72, 0.76, 0.86), 0.92)
	snow_cap.cull_mode = BaseMaterial3D.CULL_DISABLED
	var snow_mat := ShaderMaterial.new()
	snow_mat.shader = load("res://src/ui/city_view/snow_ground.gdshader")
	snow_mat.set_shader_parameter("snow_base", Color(0.90, 0.93, 0.98))
	snow_mat.set_shader_parameter("snow_cool", Color(0.74, 0.80, 0.90))
	snow_mat.set_shader_parameter("snow_warm", Color(0.94, 0.96, 0.99))

	_add_canyon_cliff(canyon, rock_mat, snow_cap)
	var facing_snow := BuildingFactory3D.make_mat(Color(0.90, 0.93, 0.98), 0.96)
	facing_snow.cull_mode = BaseMaterial3D.CULL_DISABLED
	# v3: broken facing rock cheeks (not solid slabs) so the pit rim reads.
	_add_facing_cliff_walls(canyon, rock_mat, facing_snow)
	_add_canyon_entrance_wall(canyon, rock_mat, facing_snow)

	# Outer snow is the plateau the canyon is cut into, almost level with the rim.
	var ost := SurfaceTool.new()
	ost.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outer_steps := 112

	# Outer snow stays outside the crest so default/left views hit dark rock, not a pale slope.
	var rings := [0.0, 4.0, 10.0, 20.0, 34.0, 50.0, 68.0]
	var grid: Array = []
	for rr in rings:
		var ring: Array[Vector3] = []
		for i in outer_steps:
			var t := float(i) / float(outer_steps) * TAU
			var anchor := _rim_anchor(t)
			var radial := Vector3(anchor.x, 0.0, anchor.z).normalized()
			var left_arc := exp(-pow(_ang_diff(t, 2.48) / 0.85, 2.0))
			var right_arc := exp(-pow(_ang_diff(t, 5.60) / 0.90, 2.0))
			var fish_arc := exp(-pow(_ang_diff(t, 4.72) / 0.75, 2.0))
			var side_face := maxf(left_arc, maxf(right_arc, fish_arc))
			# v3: crest-level bright snow band that high views can read as land outside the pit.
			var thick := 0.55 + 0.25 * sin(t * 2.6 + 0.3)
			thick += 0.25 * exp(-pow(_ang_diff(t, 0.35) / 0.95, 2.0))
			var lip := anchor + radial * (0.15 + 0.12 * sin(t * 8.0))
			var p := lip + radial * (thick + float(rr))
			var h := _rim_top(t) + 1.15 - 0.02 * float(rr)
			h += 0.28 * sin(p.x * 0.12 + 0.4) * cos(p.z * 0.10) * clampf(float(rr) / 10.0, 0.0, 1.0)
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
	outer_mi.name = "OuterSnowPlateau"
	outer_mi.mesh = ost.commit()
	var outer_bright := BuildingFactory3D.make_mat(Color(0.96, 0.97, 1.0), 0.99)
	outer_bright.cull_mode = BaseMaterial3D.CULL_DISABLED
	outer_mi.material_override = outer_bright
	canyon.add_child(outer_mi)

	# v2: no exterior trees beyond the rim (they read as clipping / clutter outside the pit).
	# Interior decor trees stay via _rebuild_decor.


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
	spot.position = Vector3(2.0, 0.0, -24.0)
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
	spot.add_child(BuildingFactory3D.cyl(1.7, 0.055, ice_deep, Vector3(2.0, 0.13, -0.2), 14))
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
		var seam := BuildingFactory3D.box(Vector3(1.58, 0.055, 0.045), wood_dark, Vector3(0.0, 0.99, 2.2 - float(i) * 0.46))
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
	for i in 10:
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(12.0, 20.0)
		var m := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = rng.randf_range(0.22, 0.42)
		sph.height = sph.radius * 2.0
		m.mesh = sph
		m.material_override = drift if i % 2 == 0 else drift_cool
		m.position = Vector3(cos(ang) * rad, 0.02, sin(ang) * rad)
		m.scale = Vector3(rng.randf_range(0.8, 1.15), 0.08, rng.randf_range(0.55, 0.9))
		m.rotation.y = rng.randf() * TAU
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m)



# ---- cf12a: pit edge -------------------------------------------------------
# The town Ground is shaped to the expanded pit. Perimeter buildings sit near
# the rim, so edge clipping must keep floor under them while still showing rock.

func _square_edge_radius(t: float) -> float:
	var dx := cos(t)
	var dz := sin(t) * 0.96
	var s := INF
	if absf(dx) > 0.0001:
		s = minf(s, 30.0 / absf(dx))
	if absf(dz) > 0.0001:
		s = minf(s, 30.0 / absf(dz))
	return s * Vector2(dx, dz).length()


func _edge_weight(t: float, center: float, half_width: float, feather: float) -> float:
	var d := absf(_ang_diff(t, center))
	if d <= half_width:
		return 1.0
	return 1.0 - smoothstep(half_width, half_width + feather, d)


func _perimeter_keep() -> Array:
	# [building center, radius of ground that must stay under it]
	return [
		[Vector3(2.2, 0.0, 11.0), 14.0],
		[Vector3(6.6, 0.0, 11.0), 14.5],
		[Vector3(-4.4, 0.0, 8.8), 12.5],
		[Vector3(11.0, 0.0, 6.6), 14.0],
		[Vector3(0.0, 0.0, 6.6), 10.5],
	]


func _ground_edge_radius(t: float) -> float:
	# Lower-left foreground corner (around t 2.2) and fishing-left corner (around t 3.93).
	var w := maxf(_edge_weight(t, 2.12, 0.62, 0.22), _edge_weight(t, 3.98, 0.40, 0.20))
	var jag := 0.30 * sin(t * 9.0 + 0.6) + 0.18 * sin(t * 17.0 + 1.9) + 0.12 * sin(t * 29.0)
	var target := _rim_radius(t) + 0.55 + jag
	var sq := _square_edge_radius(t)
	var edge := lerpf(sq, target, w)
	# Never cut the floor out from under a perimeter building (march hall sits at r~14.4).
	for bp in _perimeter_keep():
		var c: Vector3 = bp[0]
		var bt := atan2(c.z / 0.96, c.x)
		var d := absf(_ang_diff(t, bt))
		var keep_r: float = bp[1]
		if d < 0.34:
			edge = maxf(edge, lerpf(keep_r, target, smoothstep(0.16, 0.34, d)))
	return minf(sq, edge)


func _shape_town_ground() -> void:
	if ground == null:
		return
	var steps := 192
	var rings := [0.0, 0.35, 0.7, 0.9, 1.0]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array = []
	for rf in rings:
		var ring: Array[Vector3] = []
		for i in steps:
			var t := float(i) / float(steps) * TAU
			var rr: float = _ground_edge_radius(t) * float(rf)
			ring.append(Vector3(cos(t) * rr, 0.0, sin(t) * rr * 0.96))
		grid.append(ring)
	for i in steps:
		var j := (i + 1) % steps
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(grid[0][j])
		st.add_vertex(grid[0][i])
	for r_i in rings.size() - 1:
		for i in steps:
			var j := (i + 1) % steps
			var a: Vector3 = grid[r_i][i]
			var b: Vector3 = grid[r_i][j]
			var c: Vector3 = grid[r_i + 1][j]
			var d: Vector3 = grid[r_i + 1][i]
			st.add_vertex(a)
			st.add_vertex(b)
			st.add_vertex(c)
			st.add_vertex(a)
			st.add_vertex(c)
			st.add_vertex(d)
	st.generate_normals()
	ground.mesh = st.commit()


func _edge_point(t: float, radius: float) -> Vector3:
	return Vector3(cos(t) * radius, 0.0, sin(t) * radius * 0.96)


func _add_edge_rock() -> void:
	var canyon := get_node_or_null("Canyon")
	if canyon == null:
		return
	var old := canyon.get_node_or_null("EdgeRock")
	if old:
		old.queue_free()
	var root := Node3D.new()
	root.name = "EdgeRock"
	canyon.add_child(root)
	var rock := _rock_material(20.0)
	var snow := BuildingFactory3D.make_mat(Color(0.86, 0.89, 0.95), 0.96)
	snow.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Lower-left foreground: rock rim just outside march hall / ore pit, inside the old square corner.
	_build_edge_wall(root, rock, snow, 1.55, 2.70, "LowerLeftEdge")
	# Fishing-left corner.
	_build_edge_wall(root, rock, snow, 3.55, 4.40, "FishLeftEdge")
	# Soft rock cheeks beside the entrance mouth (avoid covering the gate).
	_build_edge_wall(root, rock, snow, ENTRANCE_T + ENTRANCE_HALF + 0.08, ENTRANCE_T + ENTRANCE_HALF + 0.70, "EntranceRightCheek")
	_build_edge_wall(root, rock, snow, ENTRANCE_T - ENTRANCE_HALF - 0.70, ENTRANCE_T - ENTRANCE_HALF - 0.08, "EntranceLeftCheek")


func _build_edge_wall(parent: Node3D, rock: Material, snow: Material, t0: float, t1: float, wall_name: String) -> void:
	var cols := 30
	var rows := 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var snow_st := SurfaceTool.new()
	snow_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array = []
	var tops: Array[float] = []
	var bases: Array[Vector3] = []
	var radials: Array[Vector3] = []
	for i in cols + 1:
		var u := float(i) / float(cols)
		var t := lerpf(t0, t1, u)
		# Taper the ends so the wall does not stop as a flat cut.
		var taper := smoothstep(0.0, 0.16, u) * smoothstep(0.0, 0.16, 1.0 - u)
		var base_r := _ground_edge_radius(t) + 0.35
		var base := _edge_point(t, base_r)
		var radial := Vector3(base.x, 0.0, base.z).normalized()
		var tangent := Vector3(-radial.z, 0.0, radial.x)
		var h := 6.2 + 1.6 * sin(t * 3.1 + 0.4) + 1.1 * sin(t * 7.3 + 1.2) + 0.6 * sin(t * 13.0)
		h = maxf(h, 4.2) * (0.25 + 0.75 * taper)
		var col: Array[Vector3] = []
		for j in rows + 1:
			var v := float(j) / float(rows)
			var jag := 0.55 * sin(t * 6.0 + float(j) * 1.3) + 0.35 * sin(t * 15.0 + float(j) * 2.1)
			var ledge := 0.0
			var band := sin(t * 8.0 + float(j) * 1.9)
			if band > 0.25 and v > 0.15 and v < 0.9:
				ledge = 0.45 + 0.6 * band
			elif band < -0.35:
				ledge = -0.4
			# Slightly battered face: foot a bit inward, upper part steps back and forth.
			var out := -0.25 + 0.35 * v + jag * 0.6 + ledge
			var p := base + radial * out + tangent * (0.25 * sin(t * 11.0 + float(j)))
			p.y = -0.6 + (h + 0.6) * v
			col.append(p)
		grid.append(col)
		tops.append(h)
		bases.append(base)
		radials.append(radial)
	for i in cols:
		for j in rows:
			var a: Vector3 = grid[i][j]
			var b: Vector3 = grid[i + 1][j]
			var c: Vector3 = grid[i + 1][j + 1]
			var d: Vector3 = grid[i][j + 1]
			st.add_vertex(a)
			st.add_vertex(d)
			st.add_vertex(c)
			st.add_vertex(a)
			st.add_vertex(c)
			st.add_vertex(b)
	# Broken uneven snow lip: irregular overhanging chunks, gaps between them.
	for i in cols:
		var u := (float(i) + 0.5) / float(cols)
		var gap := sin(float(i) * 2.3 + 0.4) + 0.5 * sin(float(i) * 5.1)
		if gap < -0.55:
			continue
		if u < 0.08 or u > 0.92:
			continue
		var a: Vector3 = grid[i][rows]
		var b: Vector3 = grid[i + 1][rows]
		var ra: Vector3 = radials[i]
		var rb: Vector3 = radials[i + 1]
		var out_a := 0.55 + 0.9 * absf(sin(float(i) * 1.7 + 0.3))
		var out_b := 0.55 + 0.9 * absf(sin(float(i + 1) * 1.7 + 0.3))
		var lift_a := 0.25 + 0.55 * absf(sin(float(i) * 2.1))
		var lift_b := 0.25 + 0.55 * absf(sin(float(i + 1) * 2.1))
		var a_in := a - ra * 0.35
		var b_in := b - rb * 0.35
		var a_out := a + ra * out_a + Vector3(0, lift_a, 0)
		var b_out := b + rb * out_b + Vector3(0, lift_b, 0)
		snow_st.add_vertex(a_in)
		snow_st.add_vertex(a_out)
		snow_st.add_vertex(b_out)
		snow_st.add_vertex(a_in)
		snow_st.add_vertex(b_out)
		snow_st.add_vertex(b_in)
		# underside lip thickness
		var a_dn := a_out - Vector3(0, 0.35 + 0.2 * absf(sin(float(i))), 0) - ra * 0.1
		var b_dn := b_out - Vector3(0, 0.35 + 0.2 * absf(sin(float(i + 1))), 0) - rb * 0.1
		snow_st.add_vertex(a_out)
		snow_st.add_vertex(a_dn)
		snow_st.add_vertex(b_dn)
		snow_st.add_vertex(a_out)
		snow_st.add_vertex(b_dn)
		snow_st.add_vertex(b_out)
	# Snow patches on a few mid-face ledges.
	for i in cols:
		for j in range(2, rows - 1):
			var band := sin(((float(i) + 0.5) / float(cols)) * (t1 - t0) * 8.0 + t0 * 8.0 + float(j) * 1.9)
			if band < 0.55 or sin(float(i) * 3.7 + float(j)) < 0.1:
				continue
			var a: Vector3 = grid[i][j]
			var b: Vector3 = grid[i + 1][j]
			var ra: Vector3 = radials[i]
			snow_st.add_vertex(a - ra * 0.1 + Vector3(0, 0.08, 0))
			snow_st.add_vertex(a - ra * 0.55 + Vector3(0, 0.16, 0))
			snow_st.add_vertex(b - ra * 0.55 + Vector3(0, 0.14, 0))
			snow_st.add_vertex(a - ra * 0.1 + Vector3(0, 0.08, 0))
			snow_st.add_vertex(b - ra * 0.55 + Vector3(0, 0.14, 0))
			snow_st.add_vertex(b - ra * 0.1 + Vector3(0, 0.08, 0))
	# Outer skirt: dark rock dropping away behind the crest so a cut corner never shows background.
	var skirt := SurfaceTool.new()
	skirt.begin(Mesh.PRIMITIVE_TRIANGLES)
	skirt.set_smooth_group(-1)
	for i in cols:
		var a: Vector3 = grid[i][rows]
		var b: Vector3 = grid[i + 1][rows]
		var ra: Vector3 = radials[i]
		var rb: Vector3 = radials[i + 1]
		var a2 := a + ra * 3.0 + Vector3(0, -1.2, 0)
		var b2 := b + rb * 3.0 + Vector3(0, -1.2, 0)
		var a3 := a + ra * 9.0 + Vector3(0, -9.0, 0)
		var b3 := b + rb * 9.0 + Vector3(0, -9.0, 0)
		for tri in [[a, a2, b2], [a, b2, b], [a2, a3, b3], [a2, b3, b2]]:
			skirt.add_vertex(tri[0])
			skirt.add_vertex(tri[1])
			skirt.add_vertex(tri[2])
	skirt.generate_normals()
	var sk := MeshInstance3D.new()
	sk.name = wall_name + "Skirt"
	sk.mesh = skirt.commit()
	sk.material_override = rock
	parent.add_child(sk)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = wall_name
	mi.mesh = st.commit()
	mi.material_override = rock
	parent.add_child(mi)
	snow_st.generate_normals()
	var sm := MeshInstance3D.new()
	sm.name = wall_name + "Snow"
	sm.mesh = snow_st.commit()
	sm.material_override = snow
	parent.add_child(sm)



func _add_canyon_entrance_wall(parent: Node3D, rock: Material, snow: Material) -> void:
	# SW funnel mouth: cheeks converge onto the posts; gate spans exact rim gap.
	var root := Node3D.new()
	root.name = "CanyonEntrance"
	parent.add_child(root)

	var left_t := ENTRANCE_T - ENTRANCE_HALF
	var right_t := ENTRANCE_T + ENTRANCE_HALF
	var left_rim: Vector3 = _rim_anchor(left_t)
	var right_rim: Vector3 = _rim_anchor(right_t)
	var mid_rim: Vector3 = _rim_anchor(ENTRANCE_T)
	var radial := Vector3(mid_rim.x, 0.0, mid_rim.z).normalized()
	var tangent := (right_rim - left_rim)
	if tangent.length() < 0.001:
		tangent = Vector3(-radial.z, 0.0, radial.x)
	else:
		tangent = tangent.normalized()
	# Gate center sits on the mouth chord between the two rim cheeks.
	var gate_pos: Vector3 = (left_rim + right_rim) * 0.5 - radial * 0.05
	var yaw := atan2(radial.x, radial.z)
	var span: float = left_rim.distance_to(right_rim)
	# Opening is most of the chord; wings seat into the rock (overlap).
	var opening_w: float = clampf(span * 0.55, 3.8, 6.0)
	var wall_span: float = span + 4.5

	var stone := BuildingFactory3D.make_mat(Color(0.40, 0.42, 0.46), 0.90)
	var stone_warm := BuildingFactory3D.make_mat(Color(0.48, 0.44, 0.38), 0.88)
	var wood := BuildingFactory3D.make_mat(Color(0.34, 0.23, 0.14), 0.84)
	var wood_dark := BuildingFactory3D.make_mat(Color(0.12, 0.08, 0.05), 0.78)
	var lamp_mat := BuildingFactory3D.make_mat(Color(1.0, 0.72, 0.35), 0.2, 0.0, Color(1.0, 0.55, 0.2), 2.6)

	# Converging rock cheeks: from deep-inside (wide) to mouth posts (tight).
	for side in [-1.0, 1.0]:
		var post: Vector3 = left_rim if side < 0.0 else right_rim
		var deep: Vector3 = mid_rim - radial * 14.0 + tangent * (side * 9.0)
		for k in 4:
			var u := float(k) / 3.0
			var p: Vector3 = deep.lerp(post, u)
			# Nudge last segment onto the post so it kisses the curtain end.
			if k == 3:
				p = post + radial * 0.4 + tangent * (side * 0.6)
			var cheek := MeshInstance3D.new()
			cheek.name = ("EntranceLeftCheek_%d" % k) if side < 0.0 else ("EntranceRightCheek_%d" % k)
			var cm := BoxMesh.new()
			var w: float = lerpf(5.0, 2.6, u)
			var h: float = lerpf(6.0, 4.8, u)
			var d: float = lerpf(5.5, 3.4, u)
			cm.size = Vector3(w, h, d)
			cheek.mesh = cm
			cheek.material_override = rock
			cheek.position = p + Vector3(0, h * 0.42, 0)
			cheek.rotation.y = yaw + side * lerpf(0.65, 0.08, u)
			root.add_child(cheek)
		
	# Stone curtain wings — total wall_span so ends bury into cheek rock.
	var wing_w: float = (wall_span - opening_w) * 0.5
	for side in [-1.0, 1.0]:
		var seg := MeshInstance3D.new()
		seg.name = "EntranceCurtainL" if side < 0.0 else "EntranceCurtainR"
		var smesh := BoxMesh.new()
		smesh.size = Vector3(maxi(wing_w, 1.2), 4.2, 1.9)
		seg.mesh = smesh
		seg.material_override = stone
		var mid_t: float = side * (opening_w * 0.5 + wing_w * 0.5)
		seg.position = gate_pos + tangent * mid_t + Vector3(0, 2.1, 0)
		seg.rotation.y = yaw
		root.add_child(seg)
		var lip := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(maxi(wing_w, 1.2) * 0.98, 0.55, 0.55)
		lip.mesh = lm
		lip.material_override = stone_warm
		lip.position = seg.position + radial * 0.7 + Vector3(0, 2.25, 0)
		lip.rotation.y = yaw
		root.add_child(lip)

	var lintel := MeshInstance3D.new()
	var lim := BoxMesh.new()
	lim.size = Vector3(opening_w + 1.2, 1.2, 2.0)
	lintel.mesh = lim
	lintel.material_override = stone_warm
	lintel.position = gate_pos + Vector3(0, 4.0, 0)
	lintel.rotation.y = yaw
	root.add_child(lintel)

	var recess := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(opening_w - 0.25, 3.3, 0.3)
	recess.mesh = rm
	recess.material_override = wood_dark
	recess.position = gate_pos - radial * 0.4 + Vector3(0, 1.7, 0)
	recess.rotation.y = yaw
	root.add_child(recess)
	for side in [-1.0, 1.0]:
		var door := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(opening_w * 0.26, 2.85, 0.18)
		door.mesh = dm
		door.material_override = wood
		door.position = gate_pos + radial * 0.25 + tangent * (side * opening_w * 0.2) + Vector3(0, 1.5, 0)
		door.rotation.y = yaw + side * 0.35
		root.add_child(door)

	for side in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		post.name = "GatePost_%s" % ("L" if side < 0.0 else "R")
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.6
		cyl.bottom_radius = 0.75
		cyl.height = 4.8
		cyl.radial_segments = 8
		post.mesh = cyl
		post.material_override = stone
		post.position = gate_pos + tangent * (side * opening_w * 0.5) + Vector3(0, 2.4, 0)
		root.add_child(post)
		var lamp := MeshInstance3D.new()
		var lpm := SphereMesh.new()
		lpm.radius = 0.15
		lpm.height = 0.3
		lamp.mesh = lpm
		lamp.material_override = lamp_mat
		lamp.position = post.position + radial * 0.9 + Vector3(0, 0.1, 0)
		root.add_child(lamp)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.68, 0.32)
		light.light_energy = 1.35
		light.omni_range = 6.0
		light.position = lamp.position
		root.add_child(light)

	var locator := Node3D.new()
	locator.name = "EntranceWall"
	locator.position = gate_pos + Vector3(0, 2.0, 0)
	root.add_child(locator)



func _hide_exterior_scenery() -> void:
	# Trees, logs and props standing past the pit edge (outside the rim) are hidden.
	var roots: Array = [decor_root, get_node_or_null("Canyon"), get_node_or_null("SnowDrifts")]
	for r in roots:
		if r == null:
			continue
		for c in (r as Node).get_children():
			if not (c is Node3D):
				continue
			var n := c as Node3D
			if String(n.name) in ["CliffRock", "CliffSnowCap", "OuterSnowPlateau", "EdgeRock", "CanyonEntrance"]:
				continue
			var is_drift := String((r as Node).name) == "SnowDrifts"
			if n is MeshInstance3D and not is_drift:
				continue  # generated rock masses stay
			var pos := n.position
			var t := atan2(pos.z / 0.96, pos.x)
			var rr := Vector2(pos.x, pos.z).length()
			var limit := _rim_radius(t) + 0.2
			if r == decor_root or String((r as Node).name) == "SnowDrifts":
				limit = maxf(_ground_edge_radius(t) + 0.6, _rim_radius(t) - 0.4)
			if rr > limit and rr > 14.0:
				n.visible = false
