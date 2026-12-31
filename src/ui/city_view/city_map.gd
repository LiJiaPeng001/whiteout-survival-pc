extends SubViewportContainer
## Hosts the 3D city world in a SubViewport. Keeps the CityMap API used by city_view.gd.

signal building_selected(building_uid: String)

const WORLD_SCRIPT := preload("res://src/ui/city_view/city_world_3d.gd")

var _world: Node3D
var _viewport: SubViewport


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_viewport = SubViewport.new()
	_viewport.name = "TownViewport"
	_viewport.transparent_bg = false
	_viewport.handle_input_locally = false
	_viewport.gui_disable_input = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	add_child(_viewport)
	_build_world()
	resized.connect(_sync_size)
	_sync_size()
	gui_input.connect(_on_gui_input)
	if _world and not _world.building_selected.is_connected(_on_world_selected):
		_world.building_selected.connect(_on_world_selected)


func _build_world() -> void:
	# Assemble a minimal 3D scene tree in code so city.tscn stays simple.
	_world = Node3D.new()
	_world.name = "CityWorld"
	_world.set_script(WORLD_SCRIPT)

	var env := WorldEnvironment.new()
	env.name = "WorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.55, 0.70, 0.86)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.75, 0.82, 0.9)
	environment.ambient_light_energy = 0.35
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = environment
	_world.add_child(env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	_world.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "FillLight"
	fill.rotation_degrees = Vector3(-20, -120, 0)
	fill.light_energy = 0.3
	fill.light_color = Color(0.7, 0.8, 0.95)
	_world.add_child(fill)

	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	# Must stay inside the canyon rim. A 120x120 plane painted the pale left "slope"
	# the camera sees past the town — confirmed by hide diagnosis (cf10_hide).
	var plane := PlaneMesh.new()
	plane.size = Vector2(24.8, 24.8)
	plane.subdivide_width = 36
	plane.subdivide_depth = 36
	ground.mesh = plane
	var gmat := ShaderMaterial.new()
	gmat.shader = load("res://src/ui/city_view/snow_ground.gdshader")
	ground.material_override = gmat
	_world.add_child(ground)

	# Soft snow mounds as low discs
	var snow_mat := BuildingFactory3D.make_mat(Color(0.74, 0.81, 0.89), 0.98)
	for i in 16:
		var mound := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.2 + (i % 4) * 0.4
		cyl.bottom_radius = cyl.top_radius + 0.8
		cyl.height = 0.18
		mound.mesh = cyl
		mound.material_override = snow_mat
		var ang := i * TAU / 16.0
		var rad := 4.2 + (i % 5) * 1.35
		mound.position = Vector3(cos(ang) * rad, 0.05, sin(ang) * rad)
		_world.add_child(mound)

	var buildings := Node3D.new()
	buildings.name = "Buildings"
	_world.add_child(buildings)
	var decor := Node3D.new()
	decor.name = "Decor"
	_world.add_child(decor)
	var paths := Node3D.new()
	paths.name = "Paths"
	_world.add_child(paths)

	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.fov = 40.0
	cam.current = true
	_world.add_child(cam)

	_viewport.add_child(_world)


func _sync_size() -> void:
	# With stretch enabled, SubViewportContainer already mirrors our size into
	# the child viewport. Setting size by hand only triggers engine warnings.
	if _viewport == null or stretch:
		return
	var s := Vector2i(maxi(2, int(size.x)), maxi(2, int(size.y)))
	_viewport.size = s


func bind_sim(sim: CitySim) -> void:
	if _world and _world.has_method("bind_sim"):
		_world.bind_sim(sim)


func refresh(sim: CitySim) -> void:
	if _world and _world.has_method("refresh"):
		_world.refresh(sim)


func set_selected(uid: String) -> void:
	if _world and _world.has_method("set_selected"):
		_world.set_selected(uid)


func get_zoom() -> float:
	if _world and _world.has_method("get_zoom"):
		return _world.get_zoom()
	return 1.0


func zoom_center(factor: float) -> void:
	if _world and _world.has_method("zoom_center"):
		_world.zoom_center(factor)


func reset_view() -> void:
	if _world and _world.has_method("reset_view"):
		_world.reset_view()


func focus_building(uid: String) -> void:
	if _world and _world.has_method("focus_building"):
		_world.focus_building(uid)


func _on_gui_input(event: InputEvent) -> void:
	if _world and _world.has_method("handle_input"):
		_world.handle_input(event, size)


func _on_world_selected(uid: String) -> void:
	building_selected.emit(uid)


func _enter_tree() -> void:
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_sync_size()
