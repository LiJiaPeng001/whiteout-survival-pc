extends Control
## 2D top-down city map with clickable building plots on a snowfield.

signal building_selected(building_uid: String)

const TILE := 56.0

var _plots: Dictionary = {}
var _camera_offset := Vector2(0, 36)
var _dragging := false
var _drag_from := Vector2.ZERO
var _offset_from := Vector2.ZERO
@onready var plot_layer: Control = $PlotLayer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_rebuild)
	gui_input.connect(_on_gui_input)


func bind_sim(sim: CitySim) -> void:
	_rebuild()
	refresh(sim)


func _rebuild() -> void:
	for child in plot_layer.get_children():
		child.queue_free()
	_plots.clear()
	var origin := size * 0.5 + _camera_offset
	for def in DataLoader.buildings:
		var id := str(def["id"])
		var map_pos: Array = def.get("map_pos", [0, 0])
		var map_size: Array = def.get("map_size", [2, 2])
		var px := Vector2(float(map_pos[0]) * TILE, float(map_pos[1]) * TILE)
		var sz := Vector2(float(map_size[0]) * TILE, float(map_size[1]) * TILE)
		var plot_script: GDScript = load("res://src/ui/city_view/building_plot.gd")
		var plot: Control = Control.new()
		plot.set_script(plot_script)
		plot_layer.add_child(plot)
		plot.setup(id, def, sz)
		plot.position = origin + px - sz * 0.5
		plot.selected.connect(_on_plot_selected)
		_plots[id] = plot
	queue_redraw()


func refresh(sim: CitySim) -> void:
	for uid in _plots:
		var plot: Control = _plots[uid]
		if plot.has_method("refresh"):
			plot.refresh(sim)


func set_selected(uid: String) -> void:
	for id in _plots:
		var plot: Control = _plots[id]
		if plot.has_method("set_selected"):
			plot.set_selected(id == uid)


func _on_plot_selected(uid: String) -> void:
	set_selected(uid)
	building_selected.emit(uid)


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_dragging = true
				_drag_from = mb.position
				_offset_from = _camera_offset
			else:
				_dragging = false
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			# Click empty snow clears selection only when not on a plot.
			pass
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_camera_offset = _offset_from + (mm.position - _drag_from)
		_rebuild()
		if GameSession.sim != null:
			refresh(GameSession.sim)


func _draw() -> void:
	# Soft grid for top-down readability.
	var origin := size * 0.5 + _camera_offset
	var grid := Color(0.55, 0.65, 0.78, 0.12)
	var extent := 12
	for x in range(-extent, extent + 1):
		var sx := origin.x + float(x) * TILE
		draw_line(Vector2(sx, origin.y - extent * TILE), Vector2(sx, origin.y + extent * TILE), grid, 1.0)
	for y in range(-extent, extent + 1):
		var sy := origin.y + float(y) * TILE
		draw_line(Vector2(origin.x - extent * TILE, sy), Vector2(origin.x + extent * TILE, sy), grid, 1.0)
	# Center marker under the hearth.
	draw_circle(origin, 6.0, Color(0.9, 0.55, 0.25, 0.35))
