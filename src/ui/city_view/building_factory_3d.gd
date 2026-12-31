class_name BuildingFactory3D
extends RefCounted
## Original low-poly settlement buildings. Signature buildings are readable from the town camera.

const TILE := 2.0



static func _kit_texture(kit: String) -> Texture2D:
	var path := "res://assets/kenney/%s/Textures/colormap.png" % kit
	if ResourceLoader.exists(path):
		return load(path)
	return null


static func paint_kenney(node: Node, kit: String) -> void:
	var tex := _kit_texture(kit)
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			for i in mi.mesh.get_surface_count():
				var mat: Material = mi.get_active_material(i)
				if mat is BaseMaterial3D:
					var bm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					# Kenney nature glTFs ship metallicFactor 1. With no reflection probe those
					# faces render as solid black rocks and trees in daylight.
					bm.metallic = 0.0
					bm.roughness = 0.88
					if tex != null and bm.albedo_texture == null:
						bm.albedo_texture = tex
						bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
					if kit == "nature":
						var n := str(bm.resource_name)
						if n.begins_with("dirt") or n.begins_with("woodBark"):
							bm.albedo_color = Color(0.46, 0.32, 0.22)
						elif n.begins_with("leafs") or n.begins_with("grass"):
							bm.albedo_color = Color(0.22, 0.48, 0.40)
					mi.set_surface_override_material(i, bm)
	for child in node.get_children():
		paint_kenney(child, kit)


static func spawn_kenney(parent: Node3D, path: String, pos: Vector3, yaw_deg: float = 0.0, scale: float = 1.0, kit: String = "holiday") -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path)
	if packed == null:
		return null
	var node: Node3D = packed.instantiate()
	node.position = pos
	node.rotation.y = deg_to_rad(yaw_deg)
	node.scale = Vector3.ONE * scale
	parent.add_child(node)
	paint_kenney(node, kit)
	return node



static func add_cabin_roof(root: Node3D, scale: float, roof_file: String) -> void:
	var wood := make_mat(Color(0.42, 0.24, 0.12), 0.82)
	var wood_dark := make_mat(Color(0.30, 0.16, 0.08), 0.8)
	var snow := make_mat(Color(0.80, 0.87, 0.94), 0.92)
	var snow_shade := make_mat(Color(0.66, 0.76, 0.86), 0.94)
	var half := scale * 0.62
	var depth := scale * 1.28
	var rise := scale * 0.52
	var y := scale * 0.96
	var thick := 0.16
	var panel_len := sqrt(half * half + rise * rise) + 0.18
	var angle := atan2(rise, half)
	for side in [-1.0, 1.0]:
		var panel := box(Vector3(panel_len, thick, depth), wood, Vector3(side * half * 0.5, y + rise * 0.5, 0))
		panel.rotation.z = -side * angle
		root.add_child(panel)
		var cap := box(Vector3(panel_len * 0.92, 0.10, depth * 0.90), snow if side < 0.0 else snow_shade, Vector3(side * half * 0.5, y + rise * 0.5 + 0.12, 0))
		cap.rotation.z = -side * angle
		root.add_child(cap)
		# snow ridges so the roof reads as layered snow, not a flat slab
		for k in 3:
			var t := 0.22 + float(k) * 0.26
			var rx: float = side * half * (1.0 - t)
			var ry: float = y + rise * t + 0.16
			var ridge := box(Vector3(0.10, 0.08, depth * 0.86), make_mat(Color(0.58, 0.70, 0.82)), Vector3(rx, ry, 0))
			ridge.rotation.z = -side * angle
			root.add_child(ridge)
	# ridge cap
	root.add_child(box(Vector3(0.22, 0.16, depth + 0.08), wood_dark, Vector3(0, y + rise + 0.08, 0)))
	root.add_child(box(Vector3(0.34, 0.10, depth * 0.92), snow, Vector3(0, y + rise + 0.18, 0)))
	# closed gable ends
	for zside in [-1.0, 1.0]:
		var gable := prism_gable(half * 0.92, rise * 0.92, 0.12, wood)
		gable.position = Vector3(0, y, zside * (depth * 0.5 - 0.02))
		root.add_child(gable)
	if roof_file.contains("chimney"):
		add_stone_chimney(root, Vector3(scale * 0.28, y + rise * 0.35, -scale * 0.18))
	elif roof_file.contains("dormer"):
		var dormer := box(Vector3(0.85, 0.7, 0.7), wood, Vector3(0.15, y + rise * 0.42, depth * 0.28))
		root.add_child(dormer)
		root.add_child(box(Vector3(0.42, 0.38, 0.08), make_mat(Color(0.95, 0.78, 0.38), 0.4, 0.0, Color(1.0, 0.7, 0.25), 1.4), Vector3(0.15, y + rise * 0.42, depth * 0.28 + 0.38)))
		var d_roof := box(Vector3(1.05, 0.12, 0.9), snow, Vector3(0.15, y + rise * 0.42 + 0.42, depth * 0.28))
		root.add_child(d_roof)


static func prism_gable(half_w: float, height: float, thickness: float, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z0 := -thickness * 0.5
	var z1 := thickness * 0.5
	var pts := [
		Vector3(-half_w, 0, z0), Vector3(half_w, 0, z0), Vector3(0, height, z0),
		Vector3(half_w, 0, z1), Vector3(-half_w, 0, z1), Vector3(0, height, z1),
	]
	# Front and back triangles. Winding is reversed so generated normals face outward;
	# inward normals made the gables read as black holes.
	var faces := [
		Vector3(-half_w, 0, z1), Vector3(half_w, 0, z1), Vector3(0, height, z1),
		Vector3(half_w, 0, z0), Vector3(-half_w, 0, z0), Vector3(0, height, z0),
	]
	for p in faces:
		st.add_vertex(p)
	# sides
	var side_quads := [
		[Vector3(-half_w, 0, z0), Vector3(-half_w, 0, z1), Vector3(0, height, z1), Vector3(0, height, z0)],
		[Vector3(half_w, 0, z1), Vector3(half_w, 0, z0), Vector3(0, height, z0), Vector3(0, height, z1)],
		[Vector3(-half_w, 0, z1), Vector3(half_w, 0, z1), Vector3(half_w, 0, z0), Vector3(-half_w, 0, z0)],
	]
	for q in side_quads:
		st.add_vertex(q[0]); st.add_vertex(q[1]); st.add_vertex(q[2])
		st.add_vertex(q[0]); st.add_vertex(q[2]); st.add_vertex(q[3])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if mat is BaseMaterial3D:
		(mat as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	return mi


static func add_stone_chimney(root: Node3D, pos: Vector3) -> void:
	var stone := make_mat(Color(0.38, 0.34, 0.32), 0.92)
	var dark := make_mat(Color(0.22, 0.20, 0.19), 0.9)
	var stack := box(Vector3(0.42, 1.15, 0.42), stone, pos + Vector3(0, 0.55, 0))
	stack.name = "Chimney"
	root.add_child(stack)
	root.add_child(box(Vector3(0.54, 0.12, 0.54), dark, pos + Vector3(0, 1.16, 0)))
	root.add_child(box(Vector3(0.28, 0.08, 0.28), make_mat(Color(0.08, 0.07, 0.07)), pos + Vector3(0, 1.24, 0)))


static func add_log_cabin(root: Node3D, scale: float, roof_file: String, front: String, side_a: String, side_b: String) -> void:
	var h := "res://assets/kenney/holiday/"
	spawn_kenney(root, h + "floor-wood.glb", Vector3.ZERO, 0.0, scale)
	spawn_kenney(root, h + front, Vector3.ZERO, 0.0, scale)
	spawn_kenney(root, h + "cabin-wall.glb", Vector3.ZERO, 180.0, scale)
	spawn_kenney(root, h + side_a, Vector3.ZERO, 90.0, scale)
	spawn_kenney(root, h + side_b, Vector3.ZERO, -90.0, scale)
	# Original pitched roof. Kenney snow roofs are nearly the same white as the ground,
	# so only their orange gable boards and ridge edges remained visible and read as broken slabs.
	add_cabin_roof(root, scale, roof_file)
	for yaw in [0.0, 90.0, 180.0, 270.0]:
		spawn_kenney(root, h + "cabin-corner-logs.glb", Vector3.ZERO, yaw, scale)


static func make_mat(color: Color, roughness: float = 0.82, metallic: float = 0.0, emission: Color = Color(0, 0, 0, 0), emission_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_energy
	return m


static func mesh_instance(mesh: Mesh, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	return mi


static func box(size: Vector3, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return mesh_instance(b, mat, pos)


static func cyl(radius: float, height: float, mat: Material, pos := Vector3.ZERO, sides: int = 12, top_radius: float = -1.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = radius if top_radius < 0.0 else top_radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = sides
	return mesh_instance(c, mat, pos)


static func cone(radius: float, height: float, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	return cyl(radius, height, mat, pos, 10, 0.02)


static func pitched_roof(parent: Node3D, width: float, depth: float, height: float, y: float, mat: Material, snow_mat: Material) -> void:
	var thickness := 0.14
	var half_w := width * 0.5
	var angle := atan2(height, half_w)
	var panel_w := sqrt(half_w * half_w + height * height)
	for side in [-1.0, 1.0]:
		var panel := BoxMesh.new()
		panel.size = Vector3(panel_w, thickness, depth + 0.12)
		var mi := MeshInstance3D.new()
		mi.mesh = panel
		mi.material_override = mat
		mi.position = Vector3(side * half_w * 0.5, y + height * 0.5, 0)
		mi.rotation = Vector3(0, 0, -side * angle)
		parent.add_child(mi)
		var snow := BoxMesh.new()
		snow.size = Vector3(panel_w * 0.9, 0.07, depth * 0.88)
		var si := MeshInstance3D.new()
		si.mesh = snow
		si.material_override = snow_mat
		si.position = Vector3(side * half_w * 0.5, y + height * 0.5 + 0.07, 0)
		si.rotation = Vector3(0, 0, -side * angle)
		parent.add_child(si)


static func add_collision(root: Node3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "PickBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	shape.position = Vector3(0, size.y * 0.5, 0)
	body.add_child(shape)
	root.add_child(body)


## Ground-level nameplate. Hidden until hover/selection.
static func add_nameplate(root: Node3D, text: String) -> Node3D:
	var plate := Node3D.new()
	plate.name = "Nameplate"
	plate.visible = false
	plate.position = Vector3(0, 0.02, 1.85)
	var board := box(Vector3(1.6, 0.08, 0.55), make_mat(Color(0.08, 0.1, 0.14, 0.92), 0.9), Vector3(0, 0.12, 0))
	var board_mat := board.material_override as StandardMaterial3D
	board_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	board_mat.albedo_color = Color(0.07, 0.09, 0.12, 0.82)
	plate.add_child(board)
	var title := Label3D.new()
	title.name = "Label"
	title.text = text
	title.font_size = 42
	title.pixel_size = 0.01
	title.position = Vector3(0, 0.28, 0.02)
	title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	title.outline_size = 6
	title.modulate = Color(0.96, 0.98, 1.0)
	title.outline_modulate = Color(0, 0, 0, 0.9)
	plate.add_child(title)
	var subtitle := Label3D.new()
	subtitle.name = "Subtitle"
	subtitle.text = ""
	subtitle.font_size = 32
	subtitle.pixel_size = 0.009
	subtitle.position = Vector3(0, 0.08, 0.02)
	subtitle.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	subtitle.outline_size = 5
	subtitle.modulate = Color(0.85, 0.9, 0.95)
	subtitle.outline_modulate = Color(0, 0, 0, 0.85)
	plate.add_child(subtitle)
	root.add_child(plate)
	return plate


static func selection_ring(root: Node3D, radius: float) -> MeshInstance3D:
	var tor := TorusMesh.new()
	tor.inner_radius = radius * 0.9
	tor.outer_radius = radius
	tor.rings = 10
	tor.ring_segments = 24
	var mat := make_mat(Color(0.95, 0.82, 0.35), 0.35, 0.0, Color(0.95, 0.75, 0.3), 0.8)
	var mi := mesh_instance(tor, mat, Vector3(0, 0.06, 0))
	mi.name = "SelectRing"
	mi.visible = false
	root.add_child(mi)
	return mi


static func build(building_id: String, name_zh: String, map_size: Vector2) -> Node3D:
	var root := Node3D.new()
	root.name = building_id
	match building_id:
		"hearth":
			_build_hearth(root, name_zh)
		"kitchen":
			_build_kitchen(root, name_zh, map_size)
		"lumber_camp":
			_build_lumber(root, name_zh)
		"bunkhouse":
			_build_cabin(root, name_zh, Color(0.48, 0.33, 0.2), Color(0.32, 0.22, 0.14), "dorm")
		"infirmary_hut":
			_build_cabin(root, name_zh, Color(0.32, 0.55, 0.38), Color(0.22, 0.4, 0.28), "clinic")
		"fuel_pit":
			_build_pit(root, name_zh, true)
		"ore_pit":
			_build_pit(root, name_zh, false)
		"hunting_lodge":
			_build_cabin(root, name_zh, Color(0.4, 0.28, 0.18), Color(0.28, 0.2, 0.12), "hunt")
		"storehouse":
			_build_warehouse(root, name_zh)
		"study_hall":
			_build_cabin(root, name_zh, Color(0.32, 0.38, 0.55), Color(0.22, 0.28, 0.4), "study")
		"march_hall":
			_build_hall(root, name_zh, Color(0.42, 0.34, 0.26))
		"shield_barracks":
			_build_tent(root, name_zh, Color(0.55, 0.58, 0.62), Color(0.75, 0.2, 0.18))
		"spear_barracks":
			_build_tent(root, name_zh, Color(0.45, 0.55, 0.42), Color(0.2, 0.55, 0.3))
		"bow_barracks":
			_build_tent(root, name_zh, Color(0.4, 0.48, 0.6), Color(0.2, 0.35, 0.7))
		"rest_ward":
			_build_cabin(root, name_zh, Color(0.38, 0.5, 0.44), Color(0.26, 0.38, 0.32), "ward")
		_:
			_build_cabin(root, name_zh, Color(0.45, 0.4, 0.35), Color(0.32, 0.28, 0.22), "")
	return root


static func _build_hearth(root: Node3D, name_zh: String) -> void:
	var stone := make_mat(Color(0.40, 0.38, 0.36), 0.94)
	var stone_dark := make_mat(Color(0.26, 0.24, 0.23), 0.9)
	var iron := make_mat(Color(0.22, 0.22, 0.24), 0.35, 0.7)
	var soot := make_mat(Color(0.06, 0.05, 0.05), 0.8)
	var fire_hi := make_mat(Color(1.0, 0.78, 0.22), 0.2, 0.0, Color(1.0, 0.55, 0.05), 7.0)
	var fire_mid := make_mat(Color(1.0, 0.38, 0.05), 0.25, 0.0, Color(1.0, 0.28, 0.02), 5.5)
	var fire_lo := make_mat(Color(0.75, 0.12, 0.02), 0.3, 0.0, Color(0.7, 0.08, 0.0), 3.2)

	# heavy stone plinth
	root.add_child(cyl(2.35, 0.32, stone_dark, Vector3(0, 0.16, 0), 10))
	root.add_child(cyl(2.05, 0.22, stone, Vector3(0, 0.4, 0), 10))
	# furnace drum, octagonal, no house roof
	root.add_child(cyl(1.55, 2.15, stone, Vector3(0, 1.5, 0), 8))
	# iron bands
	root.add_child(cyl(1.62, 0.16, iron, Vector3(0, 0.85, 0), 8))
	root.add_child(cyl(1.62, 0.16, iron, Vector3(0, 2.15, 0), 8))
	# stepped stone crown instead of a roof
	root.add_child(cyl(1.25, 0.38, stone_dark, Vector3(0, 2.7, 0), 8))
	root.add_child(cyl(0.85, 0.32, stone, Vector3(0, 3.02, 0), 8))
	# chimney stack from the crown
	root.add_child(cyl(0.38, 1.35, stone_dark, Vector3(0, 3.8, -0.15), 8))
	root.add_child(cyl(0.5, 0.16, iron, Vector3(0, 4.5, -0.15), 8))

	# arched fire mouth on +Z, then the whole furnace is yawed toward the camera
	var mouth := Node3D.new()
	mouth.name = "Mouth"
	root.add_child(mouth)
	mouth.add_child(box(Vector3(1.35, 1.15, 0.35), soot, Vector3(0, 1.15, 1.42)))
	# arch stones
	mouth.add_child(box(Vector3(0.28, 1.25, 0.32), stone_dark, Vector3(-0.78, 1.15, 1.5)))
	mouth.add_child(box(Vector3(0.28, 1.25, 0.32), stone_dark, Vector3(0.78, 1.15, 1.5)))
	for i in 7:
		var a := PI * (0.12 + 0.76 * float(i) / 6.0)
		var ax := cos(a) * 0.78
		var ay := 1.55 + sin(a) * 0.55
		var stone_bit := box(Vector3(0.32, 0.26, 0.34), stone, Vector3(ax, ay, 1.52))
		stone_bit.rotation.z = a - PI * 0.5
		mouth.add_child(stone_bit)
	# iron lintel ring hint
	mouth.add_child(box(Vector3(1.9, 0.12, 0.18), iron, Vector3(0, 0.52, 1.55)))

	var ember := box(Vector3(1.15, 0.42, 0.46), fire_lo, Vector3(0, 0.78, 1.34))
	ember.name = "Ember"
	mouth.add_child(ember)

	var flame_root := Node3D.new()
	flame_root.name = "Flames"
	flame_root.position = Vector3(0, 0.85, 1.32)
	for i in 5:
		var h := 1.05 + float(i % 3) * 0.22
		var f := cone(0.26, h, fire_hi if i % 2 == 0 else fire_mid, Vector3((i - 2) * 0.2, h * 0.42, 0.08))
		f.name = "Flame%d" % i
		flame_root.add_child(f)
	mouth.add_child(flame_root)

	var fire_fx := _fire_particles()
	fire_fx.name = "FireFX"
	fire_fx.position = Vector3(0, 1.15, 1.35)
	mouth.add_child(fire_fx)


	var smoke := _plume_particles(false)
	smoke.name = "SmokeFX"
	smoke.position = Vector3(0.12, 4.75, 0.85)
	root.add_child(smoke)
	smoke.visible = false
	var puff_root := Node3D.new()
	puff_root.name = "SmokePuffs"
	puff_root.position = Vector3(0.12, 4.85, 0.85)
	_add_soft_plume(puff_root, 2, 0.18, 0.07, Color(0.82, 0.86, 0.92), 0.14)
	root.add_child(puff_root)

	var light := OmniLight3D.new()
	light.name = "FireLight"
	light.light_color = Color(1.0, 0.48, 0.12)
	light.light_energy = 6.5
	light.omni_range = 14.0
	light.position = Vector3(0, 1.3, 1.8)
	mouth.add_child(light)


	# firewood and stones around the furnace
	spawn_kenney(root, "res://assets/kenney/nature/log_stack.glb", Vector3(-2.15, 0.0, 0.7), 70.0, 3.4, "nature")
	spawn_kenney(root, "res://assets/kenney/nature/campfire_stones.glb", Vector3(1.9, 0.0, 1.5), 15.0, 3.2, "nature")
	spawn_kenney(root, "res://assets/kenney/holiday/lantern.glb", Vector3(-1.8, 0.0, 1.7), 20.0, 0.85)

	# Face the mouth toward the town camera (yaw ~38 deg).
	root.rotation.y = deg_to_rad(38.0)

	add_collision(root, Vector3(4.6, 4.6, 4.6))
	add_nameplate(root, name_zh)
	var plate: Node3D = root.get_node("Nameplate")
	plate.position = Vector3(1.7, 0.02, 2.5)
	selection_ring(root, 2.45)

static func _build_kitchen(root: Node3D, name_zh: String, map_size: Vector2) -> void:
	var wood := make_mat(Color(0.58, 0.24, 0.16), 0.82)
	var dark := make_mat(Color(0.24, 0.1, 0.08), 0.75)
	var snow := make_mat(Color(0.9, 0.93, 0.97), 0.96)
	var glow := make_mat(Color(1.0, 0.78, 0.28), 0.35, 0.0, Color(1.0, 0.6, 0.15), 2.2)
	var iron := make_mat(Color(0.34, 0.35, 0.38), 0.48, 0.12)
	var board := make_mat(Color(0.62, 0.44, 0.24), 0.8)
	var brick := brick_mat()
	var bowl := make_mat(Color(0.86, 0.78, 0.58), 0.6)
	var soup := make_mat(Color(0.72, 0.42, 0.16), 0.4, 0.0, Color(0.8, 0.4, 0.1), 0.6)

	# log kitchen cabin with chimney roof, then outdoor cooking props in front
	add_log_cabin(root, 2.45, "cabin-roof-snow-chimney.glb", "cabin-doorway.glb", "cabin-window-a.glb", "cabin-window-large.glb")
	var awning := box(Vector3(2.6, 0.08, 1.05), make_mat(Color(0.72, 0.28, 0.18)), Vector3(-0.15, 2.05, 1.55))
	awning.rotation_degrees = Vector3(-16, 0, 0)
	root.add_child(awning)
	spawn_kenney(root, "res://assets/kenney/holiday/bench.glb", Vector3(-2.15, 0.0, 0.4), 90.0, 1.1)
	spawn_kenney(root, "res://assets/kenney/nature/log_stack.glb", Vector3(-2.3, 0.0, -1.3), 15.0, 2.6, "nature")

	# big outdoor stove in front-right
	var sx := 1.7
	var sz := 1.85
	root.add_child(box(Vector3(1.8, 0.95, 1.45), brick, Vector3(sx, 0.55, sz)))
	root.add_child(box(Vector3(1.95, 0.14, 1.55), iron, Vector3(sx, 1.08, sz)))
	# fire glow in stove mouth
	root.add_child(box(Vector3(0.7, 0.4, 0.08), make_mat(Color(1.0, 0.45, 0.08), 0.3, 0.0, Color(1.0, 0.35, 0.02), 3.5), Vector3(sx, 0.5, sz + 0.74)))
	# large pot
	root.add_child(cyl(0.72, 0.85, iron, Vector3(sx, 1.55, sz), 14))
	root.add_child(cyl(0.62, 0.08, soup, Vector3(sx, 1.95, sz), 14))
	root.add_child(cyl(0.78, 0.1, iron, Vector3(sx, 2.02, sz), 14))
	var h1 := cyl(0.08, 0.42, metal_handle(), Vector3(sx - 0.78, 1.7, sz), 6)
	h1.rotation_degrees = Vector3(0, 0, 90)
	root.add_child(h1)
	var h2 := cyl(0.08, 0.42, metal_handle(), Vector3(sx + 0.78, 1.7, sz), 6)
	h2.rotation_degrees = Vector3(0, 0, 90)
	root.add_child(h2)

	# serving counter in front-left with big bowls
	root.add_child(box(Vector3(2.3, 0.16, 0.85), board, Vector3(-1.15, 0.95, 1.85)))
	root.add_child(box(Vector3(0.14, 0.9, 0.14), dark, Vector3(-2.1, 0.48, 1.85)))
	root.add_child(box(Vector3(0.14, 0.9, 0.14), dark, Vector3(-0.2, 0.48, 1.85)))
	for i in 4:
		root.add_child(cyl(0.22, 0.16, bowl, Vector3(-1.9 + i * 0.5, 1.12, 1.85), 10))
		root.add_child(cyl(0.14, 0.05, soup, Vector3(-1.9 + i * 0.5, 1.2, 1.85), 8))


	var steam := _plume_particles(true)
	steam.name = "SteamFX"
	steam.position = Vector3(sx, 2.55, sz + 0.55)
	steam.amount = 36
	steam.visible = false
	root.add_child(steam)
	var steam_puffs := Node3D.new()
	steam_puffs.name = "SteamPuffs"
	steam_puffs.position = Vector3(sx, 2.25, sz + 0.25)
	_add_soft_plume(steam_puffs, 2, 0.16, 0.06, Color(0.94, 0.96, 0.99), 0.12)
	root.add_child(steam_puffs)

	# Chimney plume: soft light wisp, cool-gray so it reads on snow (not beads, not capsule).
	var smoke := _plume_particles(true)
	smoke.name = "SmokeFX"
	smoke.position = Vector3(0.55, 4.95, -0.35)
	smoke.amount = 64
	smoke.lifetime = 2.40
	var spm := smoke.process_material as ParticleProcessMaterial
	if spm:
		spm.initial_velocity_min = 0.95
		spm.initial_velocity_max = 1.65
		spm.gravity = Vector3(0.01, 0.55, 0.0)
		spm.scale_min = 1.0
		spm.scale_max = 1.9
		spm.color = Color(0.82, 0.86, 0.92, 0.78)
	var sdraw := smoke.draw_pass_1 as QuadMesh
	if sdraw:
		sdraw.size = Vector2(1.05, 1.55)
		var sdmat := sdraw.material as StandardMaterial3D
		if sdmat:
			sdmat.albedo_color = Color(0.88, 0.91, 0.95, 1.0)
			sdmat.emission = Color(0.80, 0.84, 0.90)
			sdmat.emission_energy_multiplier = 0.70
	smoke.visible = false
	root.add_child(smoke)
	var smoke_puffs := Node3D.new()
	smoke_puffs.name = "SmokePuffs"
	smoke_puffs.position = Vector3(0.55, 5.05, -0.35)
	_add_soft_plume(smoke_puffs, 2, 0.18, 0.07, Color(0.86, 0.89, 0.94), 0.12)
	root.add_child(smoke_puffs)

	var kl := OmniLight3D.new()
	kl.name = "KitchenLight"
	kl.light_color = Color(1.0, 0.7, 0.35)
	kl.light_energy = 2.2
	kl.omni_range = 6.5
	kl.position = Vector3(0.2, 1.4, 0.6)
	root.add_child(kl)

	add_collision(root, Vector3(5.4, 4.0, 4.6))
	add_nameplate(root, name_zh)
	var plate: Node3D = root.get_node("Nameplate")
	plate.position = Vector3(-2.3, 0.02, 2.7)
	selection_ring(root, 2.5)

static func brick_mat() -> StandardMaterial3D:
	return make_mat(Color(0.5, 0.28, 0.18), 0.9)


static func metal_handle() -> StandardMaterial3D:
	return make_mat(Color(0.35, 0.35, 0.38), 0.4, 0.5)


static func _build_lumber(root: Node3D, name_zh: String) -> void:
	var wood := make_mat(Color(0.55, 0.36, 0.18), 0.82)
	var dark := make_mat(Color(0.28, 0.16, 0.08), 0.75)
	var snow := make_mat(Color(0.9, 0.94, 0.98), 0.96)
	var steel := make_mat(Color(0.62, 0.66, 0.72), 0.28, 0.65)
	var tooth_mat := make_mat(Color(0.18, 0.19, 0.22), 0.35, 0.55)
	var cut := make_mat(Color(0.86, 0.7, 0.4), 0.7)
	var dirt := make_mat(Color(0.48, 0.4, 0.28), 0.95)
	var hub_mat := make_mat(Color(0.18, 0.16, 0.14), 0.4, 0.4)

	root.add_child(box(Vector3(5.2, 0.14, 4.4), dirt, Vector3(0, 0.07, 0)))
	# open shed behind the saw
	root.add_child(box(Vector3(3.0, 2.0, 0.18), wood, Vector3(-0.4, 1.1, -1.5)))
	root.add_child(box(Vector3(0.18, 2.0, 2.4), wood, Vector3(-1.9, 1.1, -0.4)))
	root.add_child(box(Vector3(0.18, 2.0, 2.4), wood, Vector3(1.1, 1.1, -0.4)))
	pitched_roof(root, 3.4, 2.7, 1.15, 2.05, dark, snow)
	root.add_child(box(Vector3(0.16, 2.1, 0.16), dark, Vector3(-1.9, 1.05, 0.7)))
	root.add_child(box(Vector3(0.16, 2.1, 0.16), dark, Vector3(1.1, 1.05, 0.7)))

	# stacked logs with cut ends facing the town camera
	for row in 3:
		for i in (4 - row):
			var y := 0.32 + row * 0.48
			var x := 2.15 + i * 0.5
			var log := cyl(0.28, 2.1, wood, Vector3(x, y, 0.15), 10)
			log.rotation_degrees = Vector3(90, 0, 0)
			root.add_child(log)
			var end := cyl(0.29, 0.08, cut, Vector3(x, y, 1.22), 10)
			end.rotation_degrees = Vector3(90, 0, 0)
			root.add_child(end)
			var ring := cyl(0.16, 0.09, make_mat(Color(0.62, 0.42, 0.2)), Vector3(x, y, 1.24), 8)
			ring.rotation_degrees = Vector3(90, 0, 0)
			root.add_child(ring)
	spawn_kenney(root, "res://assets/kenney/nature/log_stack.glb", Vector3(-2.15, 0.0, 1.85), 10.0, 4.2, "nature")
	spawn_kenney(root, "res://assets/kenney/nature/log_stack.glb", Vector3(2.55, 0.0, 1.7), -20.0, 3.8, "nature")
	spawn_kenney(root, "res://assets/kenney/holiday/train-wagon-logs.glb", Vector3(-2.3, 0.0, -1.3), 25.0, 1.15)
	spawn_kenney(root, "res://assets/kenney/factory/box-large.glb", Vector3(-2.2, 0.0, 1.6), 15.0, 0.45, "factory")
	# timber planks
	for i in 3:
		root.add_child(box(Vector3(1.6, 0.1, 0.28), make_mat(Color(0.72, 0.52, 0.28)), Vector3(0.9, 0.18 + i * 0.12, 2.15)))

	# circular saw facing the town camera
	var saw := Node3D.new()
	saw.name = "SawPivot"
	saw.position = Vector3(-0.15, 1.45, 1.15)
	saw.rotation.y = deg_to_rad(38.0)
	var blade := cyl(1.05, 0.08, steel, Vector3.ZERO, 32)
	blade.name = "Blade"
	blade.rotation_degrees = Vector3(90, 0, 0) # axis along local Z, face toward camera
	saw.add_child(blade)
	# teeth around the rim, in the disk plane (XY)
	for i in 18:
		var ang := i * TAU / 18.0
		var tooth := box(Vector3(0.22, 0.42, 0.1), tooth_mat, Vector3(cos(ang) * 1.22, sin(ang) * 1.22, 0.02))
		tooth.rotation.z = ang - PI * 0.5
		saw.add_child(tooth)
	# dark rim so the disk reads as a saw, not a millstone
	var rim := TorusMesh.new()
	rim.inner_radius = 0.92
	rim.outer_radius = 1.06
	rim.rings = 8
	rim.ring_segments = 28
	var rim_mi := mesh_instance(rim, make_mat(Color(0.28, 0.3, 0.34), 0.3, 0.6), Vector3.ZERO)
	rim_mi.rotation_degrees = Vector3(90, 0, 0)
	saw.add_child(rim_mi)
	var hub := cyl(0.22, 0.16, hub_mat, Vector3.ZERO, 12)
	hub.rotation_degrees = Vector3(90, 0, 0)
	saw.add_child(hub)
	# radial marks so rotation is readable
	for i in 4:
		var mark := box(Vector3(0.08, 0.7, 0.03), hub_mat, Vector3(0, 0.42, 0.06))
		mark.rotation.z = i * PI * 0.5
		saw.add_child(mark)
	root.add_child(saw)
	# stand
	root.add_child(box(Vector3(0.22, 1.15, 0.22), dark, Vector3(-0.15, 0.55, 0.85)))
	root.add_child(box(Vector3(1.3, 0.16, 0.7), wood, Vector3(-0.15, 0.28, 1.15)))

	# stump
	root.add_child(cyl(0.42, 0.5, dark, Vector3(-1.7, 0.32, 1.5), 10))
	root.add_child(cyl(0.42, 0.08, cut, Vector3(-1.7, 0.6, 1.5), 10))

	var dust := _sawdust_particles()
	dust.name = "SawdustFX"
	dust.position = Vector3(-0.15, 1.45, 1.3)
	root.add_child(dust)

	add_collision(root, Vector3(5.4, 3.2, 4.8))
	add_nameplate(root, name_zh)
	var plate: Node3D = root.get_node("Nameplate")
	# Opposite side of the yard so the reversed lumber camera keeps the nameplate on screen.
	plate.position = Vector3(0.2, 0.02, 3.4)
	selection_ring(root, 2.6)

static func _build_cabin(root: Node3D, name_zh: String, wall: Color, roof: Color, kind: String) -> void:
	var scale := 2.35
	var roof_file := "cabin-roof-snow-point.glb"
	var front := "cabin-doorway.glb"
	var side_a := "cabin-window-a.glb"
	var side_b := "cabin-window-large.glb"
	match kind:
		"dorm":
			roof_file = "cabin-roof-snow.glb"
			scale = 2.5
		"hunt":
			roof_file = "cabin-roof-snow-point.glb"
			side_a = "cabin-wall.glb"
		"study":
			roof_file = "cabin-roof-snow-dormer.glb"
			scale = 2.45
		"clinic":
			roof_file = "cabin-roof-snow-chimney.glb"
			front = "cabin-wall-wreath.glb"
		"ward":
			roof_file = "cabin-roof-snow.glb"
			side_b = "cabin-window-a.glb"
		_:
			roof_file = "cabin-roof-snow-chimney.glb"
	add_log_cabin(root, scale, roof_file, front, side_a, side_b)
	if kind == "clinic":
		var cross_v := box(Vector3(0.16, 0.7, 0.08), make_mat(Color(0.95, 0.95, 0.97)), Vector3(0.85, 1.55, scale * 0.72))
		var cross_h := box(Vector3(0.62, 0.16, 0.08), make_mat(Color(0.92, 0.28, 0.26)), Vector3(0.85, 1.55, scale * 0.72))
		cross_v.material_override = make_mat(Color(0.92, 0.28, 0.26))
		root.add_child(cross_v)
		root.add_child(cross_h)
	elif kind == "hunt":
		spawn_kenney(root, "res://assets/kenney/holiday/sled.glb", Vector3(1.7, 0.0, 1.5), -25.0, 1.15)
	elif kind == "dorm":
		spawn_kenney(root, "res://assets/kenney/holiday/bench.glb", Vector3(-1.6, 0.0, 1.7), 10.0, 1.2)
	elif kind == "study":
		spawn_kenney(root, "res://assets/kenney/holiday/lantern.glb", Vector3(1.6, 0.0, 1.5), 0.0, 0.8)
	add_collision(root, Vector3(3.8, 3.6, 3.8))
	add_nameplate(root, name_zh)
	var plate: Node3D = root.get_node("Nameplate")
	plate.position = Vector3(0.0, 0.02, 2.35)
	selection_ring(root, 2.15)


static func _build_tent(root: Node3D, name_zh: String, cloth: Color, banner: Color) -> void:
	# Barracks as a small log cabin with a colored banner, not thin tilted slabs.
	add_log_cabin(root, 2.15, "cabin-roof-snow-point.glb", "cabin-doorway.glb", "cabin-wall.glb", "cabin-window-a.glb")
	root.add_child(box(Vector3(0.1, 2.3, 0.1), make_mat(Color(0.32, 0.22, 0.12)), Vector3(1.55, 1.25, 1.35)))
	root.add_child(box(Vector3(0.85, 0.48, 0.06), make_mat(banner), Vector3(2.0, 2.15, 1.35)))
	root.add_child(box(Vector3(0.7, 0.12, 0.08), make_mat(cloth), Vector3(1.95, 1.82, 1.35)))
	add_collision(root, Vector3(3.6, 3.4, 3.6))
	add_nameplate(root, name_zh)
	selection_ring(root, 2.0)


static func _build_hall(root: Node3D, name_zh: String, wall: Color) -> void:
	_build_cabin(root, name_zh, wall, Color(wall.r * 0.7, wall.g * 0.7, wall.b * 0.7), "")
	root.add_child(box(Vector3(0.1, 2.6, 0.1), make_mat(Color(0.35, 0.25, 0.15)), Vector3(1.5, 1.4, 1.2)))
	root.add_child(box(Vector3(0.85, 0.5, 0.06), make_mat(Color(0.85, 0.7, 0.25)), Vector3(1.95, 2.4, 1.2)))


static func _build_warehouse(root: Node3D, name_zh: String) -> void:
	var wood := make_mat(Color(0.5, 0.38, 0.24), 0.82)
	var roof := make_mat(Color(0.35, 0.28, 0.18), 0.8)
	var snow := make_mat(Color(0.92, 0.95, 0.98), 0.96)
	# taller blocky warehouse
	root.add_child(box(Vector3(3.6, 2.2, 3.0), wood, Vector3(0, 1.2, 0)))
	pitched_roof(root, 3.9, 3.3, 0.85, 2.25, roof, snow)
	root.add_child(box(Vector3(1.2, 1.4, 0.12), make_mat(Color(0.25, 0.18, 0.1)), Vector3(0, 0.9, 1.52)))
	for i in 3:
		root.add_child(box(Vector3(0.65, 0.55, 0.55), make_mat(Color(0.42, 0.3, 0.18)), Vector3(-1.1 + i * 0.95, 0.4, 1.7)))
	add_collision(root, Vector3(4.0, 3.3, 3.5))
	add_nameplate(root, name_zh)
	selection_ring(root, 2.15)


static func _build_pit(root: Node3D, name_zh: String, fuel: bool) -> void:
	var rim := make_mat(Color(0.42, 0.38, 0.32), 0.9)
	var hole := make_mat(Color(0.12, 0.1, 0.08) if fuel else Color(0.22, 0.24, 0.28), 0.95)
	root.add_child(cyl(2.0, 0.35, rim, Vector3(0, 0.15, 0), 16))
	root.add_child(cyl(1.45, 0.55, hole, Vector3(0, 0.0, 0), 14))
	if fuel:
		var glow := make_mat(Color(1.0, 0.4, 0.08), 0.4, 0.0, Color(1.0, 0.3, 0.02), 1.8)
		root.add_child(cyl(0.55, 0.25, glow, Vector3(0, 0.2, 0), 10))
		for i in 6:
			var ang := i * TAU / 6.0
			root.add_child(box(Vector3(0.35, 0.25, 0.2), make_mat(Color(0.2, 0.16, 0.12)), Vector3(cos(ang) * 0.9, 0.35, sin(ang) * 0.9)))
	else:
		for i in 5:
			var ang := i * TAU / 5.0
			root.add_child(box(Vector3(0.3, 0.4, 0.18), make_mat(Color(0.55, 0.58, 0.62)), Vector3(cos(ang) * 0.8, 0.4, sin(ang) * 0.8)))
		root.add_child(box(Vector3(0.8, 0.15, 0.15), make_mat(Color(0.4, 0.3, 0.2)), Vector3(0, 0.7, 0)))
	add_collision(root, Vector3(4.0, 1.4, 4.0))
	add_nameplate(root, name_zh)
	var plate: Node3D = root.get_node("Nameplate")
	plate.position = Vector3(0, 0.02, 2.0)
	selection_ring(root, 2.05)


static func _fire_particles() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 40
	p.lifetime = 0.65
	p.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 4, 4))
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0.15)
	mat.spread = 28.0
	mat.initial_velocity_min = 0.8
	mat.initial_velocity_max = 2.0
	mat.gravity = Vector3(0, 1.2, 0)
	mat.scale_min = 0.2
	mat.scale_max = 0.45
	mat.color = Color(1.0, 0.5, 0.1, 0.95)
	p.process_material = mat
	var draw := SphereMesh.new()
	draw.radius = 0.14
	draw.height = 0.28
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(1.0, 0.5, 0.1, 0.9)
	dmat.emission_enabled = true
	dmat.emission = Color(1.0, 0.4, 0.05)
	dmat.emission_energy_multiplier = 3.5
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw.material = dmat
	p.draw_pass_1 = draw
	return p



static func _soft_plume_texture() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var c := Vector2(31.5, 31.5)
	for y in 64:
		for x in 64:
			var d := Vector2(float(x), float(y)).distance_to(c) / 31.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (0.35 + 0.65 * a)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


static func _plume_particles(steam: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 18 if steam else 14
	p.lifetime = 2.05 if steam else 2.50
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 10, 6))
	p.explosiveness = 0.02
	p.randomness = 0.55
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0.02, 1.0, 0.01)
	mat.spread = 3.0 if steam else 5.0
	mat.initial_velocity_min = 0.75 if steam else 0.50
	mat.initial_velocity_max = 1.35 if steam else 1.05
	mat.gravity = Vector3(0.02, 0.45, 0.0) if steam else Vector3(0.03, 0.32, 0.0)
	mat.scale_min = 0.22 if steam else 0.20
	mat.scale_max = 0.42 if steam else 0.38
	if steam:
		mat.color = Color(0.93, 0.96, 0.99, 0.72)
	else:
		mat.color = Color(0.78, 0.82, 0.88, 0.62)
	var grad := Gradient.new()
	if steam:
		grad.colors = PackedColorArray([
			Color(0.95, 0.97, 1.0, 0.0),
			Color(0.96, 0.98, 1.0, 0.55),
			Color(0.90, 0.93, 0.97, 0.45),
			Color(0.88, 0.90, 0.94, 0.0),
		])
	else:
		grad.colors = PackedColorArray([
			Color(0.72, 0.76, 0.82, 0.0),
			Color(0.74, 0.78, 0.84, 0.50),
			Color(0.68, 0.72, 0.78, 0.40),
			Color(0.66, 0.70, 0.76, 0.0),
		])
	grad.offsets = PackedFloat32Array([0.0, 0.18, 0.62, 1.0])
	var gtex := GradientTexture1D.new()
	gtex.gradient = grad
	mat.color_ramp = gtex
	p.process_material = mat
	var draw := QuadMesh.new()
	draw.size = Vector2(0.18, 0.24) if steam else Vector2(0.16, 0.22)
	var dmat := StandardMaterial3D.new()
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dmat.vertex_color_use_as_albedo = true
	dmat.albedo_texture = _soft_plume_texture()
	if steam:
		dmat.albedo_color = Color(0.97, 0.98, 1.0, 1.0)
		dmat.emission_enabled = true
		dmat.emission = Color(0.93, 0.95, 0.99)
		dmat.emission_energy_multiplier = 0.55
	else:
		dmat.albedo_color = Color(0.84, 0.88, 0.92, 1.0)
		dmat.emission_enabled = true
		dmat.emission = Color(0.78, 0.82, 0.88)
		dmat.emission_energy_multiplier = 0.32
	draw.material = dmat
	p.draw_pass_1 = draw
	return p


static func _smoke_particles(thick: bool) -> GPUParticles3D:
	var p := _plume_particles(false)
	if thick:
		p.amount = 36
	else:
		p.amount = 22
	return p


static func _steam_particles() -> GPUParticles3D:
	return _plume_particles(true)


static func _sawdust_particles() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 28
	p.lifetime = 0.7
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 3, 4))
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0.8, 0.5, 0.3)
	mat.spread = 45.0
	mat.initial_velocity_min = 0.7
	mat.initial_velocity_max = 1.8
	mat.gravity = Vector3(0, -2.5, 0)
	mat.scale_min = 0.06
	mat.scale_max = 0.14
	mat.color = Color(0.82, 0.68, 0.4, 0.85)
	p.process_material = mat
	var draw := SphereMesh.new()
	draw.radius = 0.05
	draw.height = 0.1
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.8, 0.66, 0.38)
	draw.material = dmat
	p.draw_pass_1 = draw
	return p



## Soft rising plume made of billboard quads with a radial falloff texture.
## Replaces the large overlapping particle quads that collapsed into a gray blob.
static func _add_soft_plume(parent: Node3D, count: int, rise: float, size0: float, tint: Color, alpha: float) -> void:
	var tex := _soft_plume_texture()
	for i in count:
		var f := float(i) / float(maxi(count - 1, 1))
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_texture = tex
		mat.albedo_color = Color(tint.r, tint.g, tint.b, alpha * (1.0 - 0.55 * f))
		mat.emission_enabled = true
		mat.emission = tint
		mat.emission_energy_multiplier = 0.35
		var q := QuadMesh.new()
		var w := size0 * (0.70 + 0.35 * f)
		q.size = Vector2(w, w * 1.35)
		q.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.position = Vector3(0.16 * sin(float(i) * 1.5), 0.05 + float(i) * rise, 0.06 * cos(float(i) * 1.2))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("steam_wisp", true)
		parent.add_child(mi)
