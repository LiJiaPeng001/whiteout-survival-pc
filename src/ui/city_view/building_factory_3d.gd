class_name BuildingFactory3D
extends RefCounted
## Builds original low-poly settlement buildings from primitive meshes.
## Signature buildings (hearth, kitchen, lumber) include animation hooks.

const TILE := 2.0


static func make_mat(color: Color, roughness: float = 0.85, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return m


static func mesh_instance(mesh: Mesh, mat: Material, pos := Vector3.ZERO, scale := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale
	return mi


static func box(size: Vector3, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return mesh_instance(b, mat, pos)


static func cyl(radius: float, height: float, mat: Material, pos := Vector3.ZERO, sides: int = 12) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = sides
	return mesh_instance(c, mat, pos)


static func cone(radius: float, height: float, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = 0.01
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 10
	return mesh_instance(c, mat, pos)


static func prism_roof(width: float, depth: float, height: float, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	# Approximate a pitched roof with a scaled box rotated — readable low-poly look.
	var b := BoxMesh.new()
	b.size = Vector3(width, height, depth)
	var mi := mesh_instance(b, mat, pos)
	mi.rotation_degrees = Vector3(0, 45, 0)
	mi.scale = Vector3(1.0, 1.0, 1.0)
	# Better: two slanted slabs
	return mi


static func pitched_roof(parent: Node3D, width: float, depth: float, height: float, y: float, mat: Material, snow_mat: Material) -> void:
	# Two slanted panels meeting at a ridge along X.
	var thickness := 0.12
	var half_w := width * 0.5
	var len := depth
	var angle := atan2(height, half_w)
	var panel_w := sqrt(half_w * half_w + height * height)
	for side in [-1, 1]:
		var panel := BoxMesh.new()
		panel.size = Vector3(panel_w, thickness, len + 0.1)
		var mi := MeshInstance3D.new()
		mi.mesh = panel
		mi.material_override = mat
		mi.position = Vector3(side * half_w * 0.5, y + height * 0.5, 0)
		mi.rotation = Vector3(0, 0, -side * angle)
		parent.add_child(mi)
		# snow cap
		var snow := BoxMesh.new()
		snow.size = Vector3(panel_w * 0.92, 0.06, len * 0.9)
		var si := MeshInstance3D.new()
		si.mesh = snow
		si.material_override = snow_mat
		si.position = Vector3(side * half_w * 0.5, y + height * 0.5 + 0.06, 0)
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


static func add_label(root: Node3D, text: String, height: float) -> Label3D:
	var label := Label3D.new()
	label.name = "Label"
	label.text = text
	label.font_size = 64
	label.pixel_size = 0.016
	label.position = Vector3(0, height + 0.35, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 8
	label.modulate = Color(0.95, 0.97, 1.0)
	label.outline_modulate = Color(0, 0, 0, 0.85)
	root.add_child(label)
	return label


static func add_subtitle(root: Node3D, height: float) -> Label3D:
	var label := Label3D.new()
	label.name = "Subtitle"
	label.text = ""
	label.font_size = 48
	label.pixel_size = 0.013
	label.position = Vector3(0, height + 0.05, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 6
	label.modulate = Color(0.85, 0.9, 0.95)
	label.outline_modulate = Color(0, 0, 0, 0.8)
	root.add_child(label)
	return label


static func selection_ring(root: Node3D, radius: float) -> MeshInstance3D:
	var tor := TorusMesh.new()
	tor.inner_radius = radius * 0.92
	tor.outer_radius = radius
	tor.rings = 12
	tor.ring_segments = 24
	var mat := make_mat(Color(0.95, 0.82, 0.35), 0.4)
	mat.emission_enabled = true
	mat.emission = Color(0.95, 0.75, 0.3)
	mat.emission_energy_multiplier = 0.6
	var mi := mesh_instance(tor, mat, Vector3(0, 0.05, 0))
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
			_build_cabin(root, name_zh, Color(0.45, 0.32, 0.2), Color(0.35, 0.25, 0.16))
		"infirmary_hut":
			_build_cabin(root, name_zh, Color(0.35, 0.55, 0.38), Color(0.25, 0.42, 0.28), true)
		"fuel_pit":
			_build_pit(root, name_zh, Color(0.25, 0.2, 0.16), true)
		"ore_pit":
			_build_pit(root, name_zh, Color(0.35, 0.38, 0.42), false)
		"hunting_lodge":
			_build_cabin(root, name_zh, Color(0.42, 0.3, 0.2), Color(0.3, 0.22, 0.14))
		"storehouse":
			_build_warehouse(root, name_zh)
		"study_hall":
			_build_cabin(root, name_zh, Color(0.35, 0.4, 0.55), Color(0.25, 0.3, 0.42))
		"march_hall":
			_build_barracks(root, name_zh, Color(0.4, 0.35, 0.28))
		"shield_barracks", "spear_barracks", "bow_barracks":
			_build_barracks(root, name_zh, Color(0.32, 0.36, 0.45))
		"rest_ward":
			_build_cabin(root, name_zh, Color(0.4, 0.5, 0.42), Color(0.28, 0.4, 0.32))
		_:
			_build_cabin(root, name_zh, Color(0.45, 0.4, 0.35), Color(0.35, 0.3, 0.25))
	return root


static func _build_hearth(root: Node3D, name_zh: String) -> void:
	var stone := make_mat(Color(0.42, 0.40, 0.38))
	var dark := make_mat(Color(0.18, 0.15, 0.14))
	var ember := make_mat(Color(1.0, 0.42, 0.08), 0.3)
	ember.emission_enabled = true
	ember.emission = Color(1.0, 0.35, 0.05)
	ember.emission_energy_multiplier = 4.0
	var snow := make_mat(Color(0.9, 0.94, 0.98), 0.95)
	var metal := make_mat(Color(0.35, 0.34, 0.36), 0.4, 0.3)

	root.add_child(cyl(2.1, 0.3, stone, Vector3(0, 0.15, 0), 18))
	root.add_child(cyl(1.75, 0.45, dark, Vector3(0, 0.4, 0), 16))
	# furnace body
	root.add_child(cyl(1.25, 1.4, stone, Vector3(0, 1.15, 0), 14))
	root.add_child(cyl(1.05, 0.35, metal, Vector3(0, 1.85, 0), 14))
	# glowing core
	var core := cyl(0.7, 0.85, ember, Vector3(0, 1.05, 0), 12)
	core.name = "Ember"
	root.add_child(core)
	# flame cones
	var flame_mat := make_mat(Color(1.0, 0.55, 0.12), 0.25)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.45, 0.05)
	flame_mat.emission_energy_multiplier = 3.5
	for i in 3:
		var flame := cone(0.28 - i * 0.05, 0.7 + i * 0.15, flame_mat, Vector3((i - 1) * 0.18, 1.7 + i * 0.05, 0.05 * (i - 1)))
		flame.name = "Flame%d" % i
		root.add_child(flame)
	# chimney stack
	root.add_child(box(Vector3(0.45, 1.5, 0.45), stone, Vector3(0.85, 2.3, -0.55)))
	root.add_child(box(Vector3(0.58, 0.16, 0.58), dark, Vector3(0.85, 3.08, -0.55)))
	# snow only on outer rim, not covering fire
	root.add_child(cyl(1.9, 0.08, snow, Vector3(0, 0.58, 0), 18))

	var fire_fx := _fire_particles()
	fire_fx.name = "FireFX"
	fire_fx.position = Vector3(0, 1.55, 0)
	root.add_child(fire_fx)
	var smoke := _smoke_particles()
	smoke.name = "SmokeFX"
	smoke.position = Vector3(0.85, 3.2, -0.55)
	root.add_child(smoke)
	var light := OmniLight3D.new()
	light.name = "FireLight"
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 4.5
	light.omni_range = 12.0
	light.position = Vector3(0, 1.8, 0)
	root.add_child(light)

	add_collision(root, Vector3(4.2, 3.4, 4.2))
	add_label(root, name_zh, 3.4)
	add_subtitle(root, 3.0)
	selection_ring(root, 2.2)


static func _build_kitchen(root: Node3D, name_zh: String, map_size: Vector2) -> void:
	var wood := make_mat(Color(0.62, 0.28, 0.2))
	var dark := make_mat(Color(0.28, 0.12, 0.1))
	var snow := make_mat(Color(0.92, 0.95, 0.98))
	var glow := make_mat(Color(1.0, 0.78, 0.3), 0.35)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.65, 0.2)
	glow.emission_energy_multiplier = 2.0
	var iron := make_mat(Color(0.18, 0.18, 0.2), 0.4, 0.45)

	var w := maxf(map_size.x * TILE * 0.95, 3.6)
	var d := maxf(map_size.y * TILE * 1.1, 2.4)
	root.add_child(box(Vector3(w + 0.5, 0.22, d + 0.5), make_mat(Color(0.62, 0.56, 0.48)), Vector3(0, 0.11, 0)))
	root.add_child(box(Vector3(w, 1.65, d), wood, Vector3(0, 1.0, 0)))
	pitched_roof(root, w + 0.35, d + 0.25, 1.0, 1.75, dark, snow)
	root.add_child(box(Vector3(0.65, 1.2, 0.1), dark, Vector3(0, 0.8, d * 0.5 + 0.04)))
	root.add_child(box(Vector3(0.55, 0.5, 0.08), glow, Vector3(-w * 0.3, 1.15, d * 0.5 + 0.05)))
	root.add_child(box(Vector3(0.55, 0.5, 0.08), glow, Vector3(w * 0.3, 1.15, d * 0.5 + 0.05)))
	# chimney
	root.add_child(box(Vector3(0.4, 1.35, 0.4), make_mat(Color(0.38, 0.32, 0.28)), Vector3(-w * 0.28, 2.55, -d * 0.12)))
	root.add_child(box(Vector3(0.52, 0.14, 0.52), dark, Vector3(-w * 0.28, 3.25, -d * 0.12)))
	# cook pot
	root.add_child(cyl(0.35, 0.45, iron, Vector3(w * 0.35, 0.6, d * 0.38), 12))
	root.add_child(cyl(0.38, 0.08, iron, Vector3(w * 0.35, 0.85, d * 0.38), 12))
	var steam := _steam_particles()
	steam.name = "SteamFX"
	steam.position = Vector3(w * 0.35, 1.0, d * 0.38)
	root.add_child(steam)
	var smoke := _smoke_particles()
	smoke.name = "SmokeFX"
	smoke.position = Vector3(-w * 0.28, 3.4, -d * 0.12)
	root.add_child(smoke)
	# warm window light
	var kl := OmniLight3D.new()
	kl.name = "KitchenLight"
	kl.light_color = Color(1.0, 0.7, 0.35)
	kl.light_energy = 1.6
	kl.omni_range = 5.0
	kl.position = Vector3(0, 1.2, d * 0.2)
	root.add_child(kl)

	add_collision(root, Vector3(w + 0.8, 3.4, d + 0.8))
	add_label(root, name_zh, 3.5)
	add_subtitle(root, 3.15)
	selection_ring(root, maxf(w, d) * 0.55)


static func _build_lumber(root: Node3D, name_zh: String) -> void:
	var wood := make_mat(Color(0.58, 0.4, 0.22))
	var dark := make_mat(Color(0.32, 0.2, 0.1))
	var snow := make_mat(Color(0.9, 0.94, 0.98))
	var steel := make_mat(Color(0.7, 0.73, 0.78), 0.3, 0.65)
	var cut := make_mat(Color(0.82, 0.68, 0.42))
	var dirt := make_mat(Color(0.55, 0.48, 0.38))

	root.add_child(cyl(2.4, 0.14, dirt, Vector3(0, 0.06, 0), 20))
	# shed walls (open front)
	root.add_child(box(Vector3(2.8, 1.9, 0.18), wood, Vector3(-0.5, 1.05, -1.1)))
	root.add_child(box(Vector3(0.18, 1.9, 2.2), wood, Vector3(-1.85, 1.05, 0)))
	root.add_child(box(Vector3(0.18, 1.9, 2.2), wood, Vector3(0.85, 1.05, 0)))
	pitched_roof(root, 3.2, 2.6, 0.85, 1.95, dark, snow)
	for xz in [Vector3(1.55, 1.0, 1.15), Vector3(1.55, 1.0, -1.15), Vector3(-1.6, 1.0, 1.15)]:
		root.add_child(box(Vector3(0.18, 2.0, 0.18), dark, xz))
	# log stacks — very readable
	for row in 3:
		for i in (4 - row):
			var y := 0.28 + row * 0.36
			var z := -0.15 + i * 0.35
			var log := cyl(0.22, 1.7, wood, Vector3(1.55, y, z), 8)
			log.rotation_degrees = Vector3(0, 0, 90)
			root.add_child(log)
			var end := cyl(0.22, 0.06, cut, Vector3(1.55 + 0.85, y, z), 8)
			end.rotation_degrees = Vector3(0, 0, 90)
			root.add_child(end)
	# big saw
	var saw := Node3D.new()
	saw.name = "SawPivot"
	saw.position = Vector3(0.2, 1.15, 0.7)
	var blade := cyl(0.75, 0.1, steel, Vector3.ZERO, 20)
	blade.name = "Blade"
	blade.rotation_degrees = Vector3(90, 0, 0)
	saw.add_child(blade)
	var hub := cyl(0.18, 0.16, dark, Vector3.ZERO, 10)
	hub.rotation_degrees = Vector3(90, 0, 0)
	saw.add_child(hub)
	root.add_child(saw)
	root.add_child(cyl(0.4, 0.5, dark, Vector3(-0.7, 0.3, 1.2), 10))
	var dust := _sawdust_particles()
	dust.name = "SawdustFX"
	dust.position = Vector3(0.2, 1.15, 0.7)
	root.add_child(dust)

	add_collision(root, Vector3(4.8, 3.0, 4.4))
	add_label(root, name_zh, 3.1)
	add_subtitle(root, 2.75)
	selection_ring(root, 2.4)


static func _build_cabin(root: Node3D, name_zh: String, wall: Color, roof: Color, clinic: bool = false) -> void:
	var wood := make_mat(wall)
	var roof_m := make_mat(roof)
	var snow := make_mat(Color(0.92, 0.95, 0.98))
	var dark := make_mat(Color(wall.r * 0.55, wall.g * 0.55, wall.b * 0.55))
	root.add_child(box(Vector3(3.2, 0.2, 3.0), make_mat(Color(0.68, 0.64, 0.55)), Vector3(0, 0.1, 0)))
	root.add_child(box(Vector3(3.1, 1.7, 2.9), wood, Vector3(0, 1.05, 0)))
	pitched_roof(root, 3.4, 3.1, 1.05, 1.85, roof_m, snow)
	root.add_child(box(Vector3(0.55, 1.05, 0.08), dark, Vector3(0, 0.75, 1.32)))
	root.add_child(box(Vector3(0.4, 0.35, 0.06), make_mat(Color(0.7, 0.85, 0.95)), Vector3(-0.8, 1.15, 1.32)))
	root.add_child(box(Vector3(0.4, 0.35, 0.06), make_mat(Color(0.7, 0.85, 0.95)), Vector3(0.8, 1.15, 1.32)))
	if clinic:
		var cross_v := box(Vector3(0.12, 0.55, 0.08), make_mat(Color(0.95, 0.95, 0.95)), Vector3(0, 1.7, 1.35))
		var cross_h := box(Vector3(0.45, 0.12, 0.08), make_mat(Color(0.95, 0.95, 0.95)), Vector3(0, 1.7, 1.35))
		root.add_child(cross_v)
		root.add_child(cross_h)
	add_collision(root, Vector3(3.4, 2.8, 3.2))
	add_label(root, name_zh, 2.85)
	add_subtitle(root, 2.5)
	selection_ring(root, 1.9)


static func _build_barracks(root: Node3D, name_zh: String, wall: Color) -> void:
	_build_cabin(root, name_zh, wall, Color(wall.r * 0.7, wall.g * 0.7, wall.b * 0.7))
	var pole := box(Vector3(0.08, 2.2, 0.08), make_mat(Color(0.35, 0.28, 0.2)), Vector3(1.4, 1.2, 1.0))
	root.add_child(pole)
	var flag := box(Vector3(0.7, 0.4, 0.04), make_mat(Color(0.75, 0.25, 0.2)), Vector3(1.75, 2.0, 1.0))
	root.add_child(flag)


static func _build_warehouse(root: Node3D, name_zh: String) -> void:
	var wood := make_mat(Color(0.5, 0.4, 0.28))
	var roof := make_mat(Color(0.38, 0.3, 0.2))
	var snow := make_mat(Color(0.92, 0.95, 0.98))
	root.add_child(box(Vector3(3.4, 1.8, 2.8), wood, Vector3(0, 1.0, 0)))
	pitched_roof(root, 3.6, 3.0, 0.8, 1.85, roof, snow)
	for i in 3:
		root.add_child(box(Vector3(0.55, 0.45, 0.45), make_mat(Color(0.42, 0.32, 0.2)), Vector3(-1.0 + i * 0.85, 0.4, 1.5)))
	add_collision(root, Vector3(3.8, 2.9, 3.2))
	add_label(root, name_zh, 2.9)
	add_subtitle(root, 2.55)
	selection_ring(root, 2.0)


static func _build_pit(root: Node3D, name_zh: String, dirt: Color, fuel: bool) -> void:
	var ground := make_mat(dirt)
	var rim := make_mat(Color(0.45, 0.42, 0.38))
	root.add_child(cyl(1.8, 0.35, rim, Vector3(0, 0.15, 0), 16))
	root.add_child(cyl(1.35, 0.5, ground, Vector3(0, 0.05, 0), 14))
	if fuel:
		var glow := make_mat(Color(1.0, 0.4, 0.1), 0.5)
		glow.emission_enabled = true
		glow.emission = Color(1.0, 0.35, 0.05)
		glow.emission_energy_multiplier = 0.8
		root.add_child(cyl(0.5, 0.2, glow, Vector3(0, 0.2, 0), 10))
	else:
		for i in 5:
			var ang := i * TAU / 5.0
			root.add_child(box(Vector3(0.25, 0.35, 0.15), make_mat(Color(0.55, 0.58, 0.62)), Vector3(cos(ang) * 0.7, 0.35, sin(ang) * 0.7)))
	add_collision(root, Vector3(3.6, 1.2, 3.6))
	add_label(root, name_zh, 1.5)
	add_subtitle(root, 1.15)
	selection_ring(root, 1.9)


static func _fire_particles() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 28
	p.lifetime = 0.7
	p.explosiveness = 0.05
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 25.0
	mat.initial_velocity_min = 0.6
	mat.initial_velocity_max = 1.6
	mat.gravity = Vector3(0, 1.5, 0)
	mat.scale_min = 0.15
	mat.scale_max = 0.35
	mat.color = Color(1.0, 0.55, 0.15, 0.9)
	p.process_material = mat
	var draw := SphereMesh.new()
	draw.radius = 0.12
	draw.height = 0.24
	var dm := make_mat(Color(1.0, 0.5, 0.1))
	dm.emission_enabled = true
	dm.emission = Color(1.0, 0.4, 0.05)
	dm.emission_energy_multiplier = 2.0
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mi := MeshInstance3D.new()
	# GPUParticles uses draw_pass
	p.draw_pass_1 = draw
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(1.0, 0.55, 0.12, 0.85)
	dmat.emission_enabled = true
	dmat.emission = Color(1.0, 0.4, 0.05)
	dmat.emission_energy_multiplier = 2.5
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.vertex_color_use_as_albedo = true
	draw.material = dmat
	return p


static func _smoke_particles() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 18
	p.lifetime = 2.2
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0.15, 1, 0)
	mat.spread = 18.0
	mat.initial_velocity_min = 0.3
	mat.initial_velocity_max = 0.7
	mat.gravity = Vector3(0.1, 0.4, 0)
	mat.scale_min = 0.2
	mat.scale_max = 0.55
	mat.color = Color(0.75, 0.78, 0.82, 0.45)
	p.process_material = mat
	var draw := SphereMesh.new()
	draw.radius = 0.18
	draw.height = 0.36
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.8, 0.83, 0.88, 0.35)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw.material = dmat
	p.draw_pass_1 = draw
	return p


static func _steam_particles() -> GPUParticles3D:
	var p := _smoke_particles()
	p.amount = 12
	p.lifetime = 1.2
	var mat := p.process_material as ParticleProcessMaterial
	mat.color = Color(0.92, 0.94, 0.96, 0.4)
	mat.initial_velocity_min = 0.2
	mat.initial_velocity_max = 0.5
	return p


static func _sawdust_particles() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 20
	p.lifetime = 0.8
	p.emitting = false
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(1, 0.4, 0.2)
	mat.spread = 40.0
	mat.initial_velocity_min = 0.5
	mat.initial_velocity_max = 1.4
	mat.gravity = Vector3(0, -2.0, 0)
	mat.scale_min = 0.05
	mat.scale_max = 0.12
	mat.color = Color(0.82, 0.7, 0.45, 0.8)
	p.process_material = mat
	var draw := SphereMesh.new()
	draw.radius = 0.05
	draw.height = 0.1
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.8, 0.68, 0.4)
	draw.material = dmat
	p.draw_pass_1 = draw
	return p
