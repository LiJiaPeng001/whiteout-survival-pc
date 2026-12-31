class_name BuildingFactory3D
extends RefCounted
## Original low-poly settlement buildings. Signature buildings are readable from the town camera.

const TILE := 2.0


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
	var stone := make_mat(Color(0.45, 0.43, 0.41), 0.92)
	var dark := make_mat(Color(0.12, 0.1, 0.09), 0.7)
	var metal := make_mat(Color(0.5, 0.5, 0.55), 0.3, 0.65)
	var snow := make_mat(Color(0.9, 0.94, 0.98), 0.96)
	var fire_hi := make_mat(Color(1.0, 0.9, 0.35), 0.15, 0.0, Color(1.0, 0.6, 0.05), 8.0)
	var fire_mid := make_mat(Color(1.0, 0.4, 0.05), 0.2, 0.0, Color(1.0, 0.3, 0.0), 6.5)
	var fire_lo := make_mat(Color(0.85, 0.15, 0.0), 0.25, 0.0, Color(0.8, 0.1, 0.0), 4.0)

	# stone platform
	root.add_child(box(Vector3(4.0, 0.28, 4.0), stone, Vector3(0, 0.14, 0)))
	root.add_child(cyl(2.1, 0.1, snow, Vector3(0, 0.3, 0), 18))
	# square forge body (not a plain drum)
	root.add_child(box(Vector3(2.6, 1.8, 2.2), stone, Vector3(0, 1.15, -0.15)))
	root.add_child(box(Vector3(2.8, 0.2, 2.4), metal, Vector3(0, 2.1, -0.15)))
	# back wall taller with chimney
	root.add_child(box(Vector3(1.2, 2.4, 0.45), stone, Vector3(0, 1.9, -1.1)))
	root.add_child(box(Vector3(0.7, 1.5, 0.7), stone, Vector3(0, 3.2, -1.1)))
	root.add_child(box(Vector3(0.9, 0.18, 0.9), metal, Vector3(0, 3.95, -1.1)))
	# deep fire mouth opening toward +Z / camera
	root.add_child(box(Vector3(1.6, 1.2, 0.25), dark, Vector3(0, 1.1, 0.95)))
	# interior ember bed
	var ember := box(Vector3(1.3, 0.45, 1.0), fire_lo, Vector3(0, 0.7, 0.2))
	ember.name = "Ember"
	root.add_child(ember)
	# BIG flames sticking out of the mouth toward the camera
	var flame_root := Node3D.new()
	flame_root.name = "Flames"
	flame_root.position = Vector3(0, 1.0, 1.15)
	for i in 6:
		var f := cone(0.38 - i * 0.035, 1.4 + (i % 3) * 0.3, fire_hi if i % 2 == 0 else fire_mid, Vector3((i - 2.5) * 0.18, 0.7, 0.15 + (i % 2) * 0.1))
		f.name = "Flame%d" % i
		flame_root.add_child(f)
	flame_root.add_child(box(Vector3(1.2, 0.7, 0.35), fire_hi, Vector3(0, 0.25, 0.2)))
	root.add_child(flame_root)
	# metal grate at mouth
	for i in 5:
		root.add_child(box(Vector3(0.07, 0.85, 0.07), metal, Vector3(-0.5 + i * 0.25, 0.85, 1.2)))
	# coal pile beside
	root.add_child(cyl(0.45, 0.35, dark, Vector3(-1.5, 0.4, 0.8), 10))

	var fire_fx := _fire_particles()
	fire_fx.name = "FireFX"
	fire_fx.position = Vector3(0, 1.5, 1.25)
	root.add_child(fire_fx)
	var smoke := _smoke_particles(true)
	smoke.name = "SmokeFX"
	smoke.position = Vector3(0, 4.15, -1.1)
	root.add_child(smoke)
	var puff_root := Node3D.new()
	puff_root.name = "SmokePuffs"
	puff_root.position = Vector3(0, 4.2, -1.1)
	var smoke_mat := make_mat(Color(0.78, 0.8, 0.84, 0.5), 1.0)
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 5:
		puff_root.add_child(cyl(0.28 + i * 0.09, 0.22, smoke_mat, Vector3(0.1 * (i % 3 - 1), 0.3 + i * 0.38, -0.06 * i), 8))
	root.add_child(puff_root)

	var light := OmniLight3D.new()
	light.name = "FireLight"
	light.light_color = Color(1.0, 0.5, 0.15)
	light.light_energy = 7.0
	light.omni_range = 16.0
	light.position = Vector3(0, 1.4, 1.4)
	root.add_child(light)

	add_collision(root, Vector3(4.4, 4.2, 4.4))
	add_nameplate(root, name_zh)
	var plate: Node3D = root.get_node("Nameplate")
	plate.position = Vector3(0, 0.02, 2.35)
	selection_ring(root, 2.4)


static func _build_kitchen(root: Node3D, name_zh: String, map_size: Vector2) -> void:
	var wood := make_mat(Color(0.62, 0.26, 0.18), 0.8)
	var dark := make_mat(Color(0.25, 0.1, 0.08), 0.75)
	var snow := make_mat(Color(0.92, 0.95, 0.98), 0.96)
	var glow := make_mat(Color(1.0, 0.78, 0.28), 0.35, 0.0, Color(1.0, 0.6, 0.15), 2.4)
	var iron := make_mat(Color(0.16, 0.16, 0.18), 0.4, 0.5)
	var board := make_mat(Color(0.55, 0.4, 0.25), 0.85)

	var w := maxf(map_size.x * TILE * 0.95, 3.8)
	var d := maxf(map_size.y * TILE * 1.15, 2.6)
	root.add_child(box(Vector3(w + 0.6, 0.2, d + 0.7), make_mat(Color(0.58, 0.52, 0.42)), Vector3(0, 0.1, 0)))
	root.add_child(box(Vector3(w, 1.75, d), wood, Vector3(0, 1.05, 0)))
	pitched_roof(root, w + 0.4, d + 0.3, 1.05, 1.85, dark, snow)
	# door + glowing windows
	root.add_child(box(Vector3(0.7, 1.25, 0.1), dark, Vector3(0, 0.85, d * 0.5 + 0.04)))
	root.add_child(box(Vector3(0.6, 0.55, 0.08), glow, Vector3(-w * 0.32, 1.25, d * 0.5 + 0.05)))
	root.add_child(box(Vector3(0.6, 0.55, 0.08), glow, Vector3(w * 0.32, 1.25, d * 0.5 + 0.05)))
	# chimney
	root.add_child(box(Vector3(0.48, 1.6, 0.48), make_mat(Color(0.4, 0.32, 0.28)), Vector3(-w * 0.3, 2.75, -d * 0.15)))
	root.add_child(box(Vector3(0.62, 0.16, 0.62), dark, Vector3(-w * 0.3, 3.58, -d * 0.15)))
	# outdoor stove + large cook pot (readable from town camera)
	root.add_child(box(Vector3(1.35, 0.7, 1.1), brick_mat(), Vector3(w * 0.42, 0.45, d * 0.55)))
	root.add_child(box(Vector3(1.45, 0.12, 1.2), dark, Vector3(w * 0.42, 0.85, d * 0.55)))
	root.add_child(cyl(0.55, 0.7, iron, Vector3(w * 0.42, 1.15, d * 0.55), 14))
	root.add_child(cyl(0.6, 0.1, iron, Vector3(w * 0.42, 1.55, d * 0.55), 14))
	root.add_child(cyl(0.08, 0.35, metal_handle(), Vector3(w * 0.42 - 0.55, 1.35, d * 0.55), 6))
	root.add_child(cyl(0.08, 0.35, metal_handle(), Vector3(w * 0.42 + 0.55, 1.35, d * 0.55), 6))
	# serving counter
	root.add_child(box(Vector3(1.6, 0.12, 0.55), board, Vector3(-0.2, 0.85, d * 0.55 + 0.35)))
	root.add_child(box(Vector3(0.12, 0.85, 0.12), dark, Vector3(-0.9, 0.42, d * 0.55 + 0.35)))
	root.add_child(box(Vector3(0.12, 0.85, 0.12), dark, Vector3(0.5, 0.42, d * 0.55 + 0.35)))
	# bowls on counter
	root.add_child(cyl(0.12, 0.1, make_mat(Color(0.75, 0.7, 0.6)), Vector3(-0.4, 0.98, d * 0.55 + 0.35), 8))
	root.add_child(cyl(0.12, 0.1, make_mat(Color(0.7, 0.65, 0.55)), Vector3(0.05, 0.98, d * 0.55 + 0.35), 8))

	var steam := _steam_particles()
	steam.name = "SteamFX"
	steam.position = Vector3(w * 0.38, 1.25, d * 0.42)
	root.add_child(steam)
	# still steam puffs over pot
	var steam_puffs := Node3D.new()
	steam_puffs.name = "SteamPuffs"
	steam_puffs.position = Vector3(w * 0.38, 1.3, d * 0.42)
	var steam_mat := make_mat(Color(0.92, 0.94, 0.96, 0.4), 1.0)
	steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 3:
		steam_puffs.add_child(cyl(0.16 + i * 0.05, 0.14, steam_mat, Vector3(0.05 * i, 0.2 + i * 0.28, 0), 8))
	root.add_child(steam_puffs)
	var smoke := _smoke_particles(false)
	smoke.name = "SmokeFX"
	smoke.position = Vector3(-w * 0.3, 3.75, -d * 0.15)
	root.add_child(smoke)
	var smoke_puffs := Node3D.new()
	smoke_puffs.name = "SmokePuffs"
	smoke_puffs.position = Vector3(-w * 0.3, 3.8, -d * 0.15)
	var sm := make_mat(Color(0.8, 0.82, 0.86, 0.4), 1.0)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 3:
		smoke_puffs.add_child(cyl(0.2 + i * 0.07, 0.16, sm, Vector3(0.06 * i, 0.22 + i * 0.32, -0.04 * i), 8))
	root.add_child(smoke_puffs)

	var kl := OmniLight3D.new()
	kl.name = "KitchenLight"
	kl.light_color = Color(1.0, 0.7, 0.35)
	kl.light_energy = 2.0
	kl.omni_range = 6.0
	kl.position = Vector3(0, 1.3, d * 0.15)
	root.add_child(kl)

	add_collision(root, Vector3(w + 1.0, 3.8, d + 1.2))
	add_nameplate(root, name_zh)
	# push nameplate further forward for wide building
	var plate: Node3D = root.get_node("Nameplate")
	plate.position = Vector3(0, 0.02, d * 0.5 + 1.1)
	selection_ring(root, maxf(w, d) * 0.55)


static func brick_mat() -> StandardMaterial3D:
	return make_mat(Color(0.5, 0.28, 0.18), 0.9)


static func metal_handle() -> StandardMaterial3D:
	return make_mat(Color(0.35, 0.35, 0.38), 0.4, 0.5)


static func _build_lumber(root: Node3D, name_zh: String) -> void:
	var wood := make_mat(Color(0.58, 0.38, 0.2), 0.82)
	var dark := make_mat(Color(0.28, 0.16, 0.08), 0.75)
	var snow := make_mat(Color(0.9, 0.94, 0.98), 0.96)
	var steel := make_mat(Color(0.72, 0.75, 0.8), 0.28, 0.7)
	var cut := make_mat(Color(0.85, 0.7, 0.42), 0.7)
	var dirt := make_mat(Color(0.5, 0.42, 0.3), 0.95)

	root.add_child(cyl(2.6, 0.16, dirt, Vector3(0, 0.08, 0), 20))
	# open sawmill shed — roof only on back half, front open toward +Z
	root.add_child(box(Vector3(3.2, 2.1, 0.2), wood, Vector3(0, 1.15, -1.35)))
	root.add_child(box(Vector3(0.2, 2.1, 2.6), wood, Vector3(-1.7, 1.15, -0.2)))
	root.add_child(box(Vector3(0.2, 2.1, 2.6), wood, Vector3(1.7, 1.15, -0.2)))
	pitched_roof(root, 3.6, 2.9, 0.9, 2.15, dark, snow)
	for p in [Vector3(-1.7, 1.1, 1.2), Vector3(1.7, 1.1, 1.2), Vector3(0, 1.1, 1.35)]:
		root.add_child(box(Vector3(0.18, 2.2, 0.18), dark, p))
	# stacked logs — large, readable
	for row in 4:
		for i in (5 - row):
			var y := 0.3 + row * 0.38
			var z := -0.5 + i * 0.38
			var log := cyl(0.24, 2.0, wood, Vector3(2.15, y, z), 8)
			log.rotation_degrees = Vector3(0, 0, 90)
			root.add_child(log)
			var end := cyl(0.24, 0.07, cut, Vector3(2.15 + 1.0, y, z), 8)
			end.rotation_degrees = Vector3(0, 0, 90)
			root.add_child(end)
	# large saw blade facing town camera
	var saw := Node3D.new()
	saw.name = "SawPivot"
	saw.position = Vector3(0.2, 1.55, 1.35)
	var blade := cyl(1.15, 0.12, steel, Vector3.ZERO, 28)
	blade.name = "Blade"
	blade.rotation_degrees = Vector3(0, 35, 90)
	saw.add_child(blade)
	# teeth markers
	for i in 8:
		var ang := i * TAU / 8.0
		var tooth := box(Vector3(0.12, 0.18, 0.08), dark, Vector3(0, cos(ang) * 0.95, sin(ang) * 0.95))
		saw.add_child(tooth)
	var hub := cyl(0.22, 0.18, dark, Vector3.ZERO, 10)
	hub.rotation_degrees = Vector3(0, 0, 90)
	saw.add_child(hub)
	# axle stand
	root.add_child(box(Vector3(0.2, 1.3, 0.2), dark, Vector3(-0.1, 0.65, 0.95)))
	root.add_child(saw)
	# stump + timber pile front
	root.add_child(cyl(0.45, 0.55, dark, Vector3(-1.1, 0.35, 1.35), 10))
	root.add_child(cyl(0.45, 0.08, cut, Vector3(-1.1, 0.65, 1.35), 10))
	for i in 3:
		var beam := box(Vector3(1.4, 0.18, 0.22), wood, Vector3(0.9, 0.25 + i * 0.2, 1.55))
		root.add_child(beam)

	var dust := _sawdust_particles()
	dust.name = "SawdustFX"
	dust.position = Vector3(-0.1, 1.35, 0.95)
	root.add_child(dust)

	add_collision(root, Vector3(5.2, 3.2, 4.6))
	add_nameplate(root, name_zh)
	var plate: Node3D = root.get_node("Nameplate")
	plate.position = Vector3(0, 0.02, 2.2)
	selection_ring(root, 2.5)


static func _build_cabin(root: Node3D, name_zh: String, wall: Color, roof: Color, kind: String) -> void:
	var wood := make_mat(wall, 0.82)
	var roof_m := make_mat(roof, 0.8)
	var snow := make_mat(Color(0.92, 0.95, 0.98), 0.96)
	var dark := make_mat(Color(wall.r * 0.5, wall.g * 0.5, wall.b * 0.5), 0.75)
	root.add_child(box(Vector3(3.4, 0.2, 3.2), make_mat(Color(0.62, 0.56, 0.46)), Vector3(0, 0.1, 0)))
	root.add_child(box(Vector3(3.0, 1.75, 2.8), wood, Vector3(0, 1.05, 0)))
	pitched_roof(root, 3.4, 3.1, 1.1, 1.85, roof_m, snow)
	root.add_child(box(Vector3(0.6, 1.15, 0.1), dark, Vector3(0, 0.8, 1.42)))
	root.add_child(box(Vector3(0.45, 0.4, 0.08), make_mat(Color(0.65, 0.8, 0.92)), Vector3(-0.85, 1.25, 1.42)))
	root.add_child(box(Vector3(0.45, 0.4, 0.08), make_mat(Color(0.65, 0.8, 0.92)), Vector3(0.85, 1.25, 1.42)))
	match kind:
		"clinic":
			root.add_child(box(Vector3(0.14, 0.6, 0.1), make_mat(Color(0.95, 0.95, 0.95)), Vector3(0, 1.85, 1.45)))
			root.add_child(box(Vector3(0.5, 0.14, 0.1), make_mat(Color(0.95, 0.95, 0.95)), Vector3(0, 1.85, 1.45)))
		"hunt":
			root.add_child(box(Vector3(1.2, 0.08, 0.08), dark, Vector3(0, 1.5, 1.5)))
			root.add_child(cyl(0.2, 0.35, make_mat(Color(0.55, 0.35, 0.25)), Vector3(-0.3, 1.2, 1.55), 8))
		"study":
			root.add_child(box(Vector3(1.1, 0.7, 0.1), make_mat(Color(0.75, 0.82, 0.92), 0.4, 0.0, Color(0.7, 0.8, 1.0), 0.6), Vector3(0, 1.3, 1.42)))
		"dorm":
			root.add_child(box(Vector3(0.35, 0.9, 0.7), dark, Vector3(-1.2, 0.6, 0.2)))
			root.add_child(box(Vector3(0.35, 0.9, 0.7), dark, Vector3(1.2, 0.6, 0.2)))
		"ward":
			root.add_child(box(Vector3(0.9, 0.35, 0.5), make_mat(Color(0.85, 0.88, 0.9)), Vector3(0.9, 0.5, 1.0)))
	add_collision(root, Vector3(3.6, 3.1, 3.4))
	add_nameplate(root, name_zh)
	selection_ring(root, 2.0)


static func _build_tent(root: Node3D, name_zh: String, cloth: Color, banner: Color) -> void:
	var c := make_mat(cloth, 0.85)
	var pole := make_mat(Color(0.35, 0.25, 0.15), 0.8)
	# A-frame tent silhouette
	root.add_child(box(Vector3(3.0, 0.12, 2.4), make_mat(Color(0.6, 0.55, 0.45)), Vector3(0, 0.06, 0)))
	var left := box(Vector3(0.12, 2.2, 2.2), c, Vector3(-0.7, 1.1, 0))
	left.rotation_degrees = Vector3(0, 0, 28)
	root.add_child(left)
	var right := box(Vector3(0.12, 2.2, 2.2), c, Vector3(0.7, 1.1, 0))
	right.rotation_degrees = Vector3(0, 0, -28)
	root.add_child(right)
	root.add_child(box(Vector3(0.12, 2.4, 0.12), pole, Vector3(0, 1.2, 1.0)))
	root.add_child(box(Vector3(0.12, 2.4, 0.12), pole, Vector3(0, 1.2, -1.0)))
	root.add_child(box(Vector3(0.7, 0.45, 0.06), make_mat(banner), Vector3(0.55, 2.0, 1.0)))
	add_collision(root, Vector3(3.2, 2.6, 2.8))
	add_nameplate(root, name_zh)
	selection_ring(root, 1.9)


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


static func _smoke_particles(thick: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 28 if thick else 18
	p.lifetime = 2.4
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 8, 6))
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0.12, 1, 0)
	mat.spread = 16.0
	mat.initial_velocity_min = 0.35
	mat.initial_velocity_max = 0.8
	mat.gravity = Vector3(0.08, 0.35, 0)
	mat.scale_min = 0.25
	mat.scale_max = 0.65
	mat.color = Color(0.75, 0.78, 0.82, 0.5)
	p.process_material = mat
	var draw := SphereMesh.new()
	draw.radius = 0.2
	draw.height = 0.4
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.8, 0.83, 0.88, 0.4)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw.material = dmat
	p.draw_pass_1 = draw
	return p


static func _steam_particles() -> GPUParticles3D:
	var p := _smoke_particles(false)
	p.amount = 16
	p.lifetime = 1.3
	var mat := p.process_material as ParticleProcessMaterial
	mat.color = Color(0.93, 0.95, 0.97, 0.45)
	mat.initial_velocity_min = 0.25
	mat.initial_velocity_max = 0.55
	return p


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
