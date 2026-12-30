extends Control
## 2D top-down city map with clickable building plots on a snowfield.
## Right or middle drag pans, the wheel zooms, Home resets the view.

signal building_selected(building_uid: String)

const TILE := 56.0
const DEFAULT_OFFSET := Vector2(0, 36)
const MIN_ZOOM := 0.6
const MAX_ZOOM := 1.8
const ZOOM_STEP := 1.12
const PLOT_SCRIPT := preload("res://src/ui/city_view/building_plot.gd")

var _plots: Dictionary = {}
var _camera_offset := DEFAULT_OFFSET
var _zoom := 1.0
var _dragging := false
var _drag_from := Vector2.ZERO
var _offset_from := Vector2.ZERO
@onready var plot_layer: Control = $PlotLayer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_layout)
	gui_input.connect(_on_gui_input)


func bind_sim(sim: CitySim) -> void:
	_rebuild()
	refresh(sim)


func _rebuild() -> void:
	for child in plot_layer.get_children():
		child.queue_free()
	_plots.clear()
	for def in DataLoader.buildings:
		var id := str(def["id"])
		var plot: Control = Control.new()
		plot.set_script(PLOT_SCRIPT)
		plot_layer.add_child(plot)
		plot.setup(id, def, Vector2.ONE * TILE)
		plot.selected.connect(_on_plot_selected)
		plot.camera_input.connect(_on_gui_input)
		_plots[id] = plot
	_layout()


## Moves and scales existing plots. Panning and zooming never recreate nodes.
func _layout() -> void:
	var origin := size * 0.5 + _camera_offset
	var tile := TILE * _zoom
	for def in DataLoader.buildings:
		var id := str(def["id"])
		if not _plots.has(id):
			continue
		var map_pos: Array = def.get("map_pos", [0, 0])
		var map_size: Array = def.get("map_size", [2, 2])
		var px := Vector2(float(map_pos[0]) * tile, float(map_pos[1]) * tile)
		var sz := Vector2(float(map_size[0]) * tile, float(map_size[1]) * tile)
		var plot: Control = _plots[id]
		plot.position = origin + px - sz * 0.5
		plot.size = sz
		if plot.has_method("set_zoom"):
			plot.set_zoom(_zoom)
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


func get_zoom() -> float:
	return _zoom


## Zooms around a point in map coordinates, keeping that point under the cursor.
func zoom_at(factor: float, pivot: Vector2) -> void:
	var new_zoom := clampf(_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(new_zoom, _zoom):
		return
	var center := size * 0.5
	var ratio := new_zoom / _zoom
	_camera_offset = pivot - center - (pivot - center - _camera_offset) * ratio
	_zoom = new_zoom
	_clamp_offset()
	_layout()
	if GameSession.sim != null:
		refresh(GameSession.sim)


func zoom_center(factor: float) -> void:
	zoom_at(factor, size * 0.5)


func reset_view() -> void:
	_camera_offset = DEFAULT_OFFSET
	_zoom = 1.0
	_layout()
	if GameSession.sim != null:
		refresh(GameSession.sim)


func focus_building(uid: String) -> void:
	for def in DataLoader.buildings:
		if str(def["id"]) != uid:
			continue
		var map_pos: Array = def.get("map_pos", [0, 0])
		var map_size: Array = def.get("map_size", [2, 2])
		var middle := Vector2(float(map_pos[0]) + float(map_size[0]) * 0.5, float(map_pos[1]) + float(map_size[1]) * 0.5)
		_camera_offset = -middle * TILE * _zoom
		_clamp_offset()
		_layout()
		return


func _clamp_offset() -> void:
	var limit := Vector2(14, 10) * TILE * _zoom + size * 0.5
	_camera_offset = _camera_offset.clamp(-limit, limit)


func _on_plot_selected(uid: String) -> void:
	set_selected(uid)
	building_selected.emit(uid)


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		# Events forwarded from a plot are in plot coordinates; convert to map coordinates.
		var local := mb.position
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_dragging = true
				_drag_from = local
				_offset_from = _camera_offset
			else:
				_dragging = false
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_at(ZOOM_STEP, local)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_at(1.0 / ZOOM_STEP, local)
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_camera_offset = _offset_from + (mm.position - _drag_from)
		_clamp_offset()
		_layout()
		if GameSession.sim != null:
			refresh(GameSession.sim)


func _draw() -> void:
	# Soft grid for top-down readability.
	var origin := size * 0.5 + _camera_offset
	var grid := Color(0.55, 0.65, 0.78, 0.12)
	var tile := TILE * _zoom
	var extent := 16
	for x in range(-extent, extent + 1):
		var sx := origin.x + float(x) * tile
		draw_line(Vector2(sx, origin.y - extent * tile), Vector2(sx, origin.y + extent * tile), grid, 1.0)
	for y in range(-extent, extent + 1):
		var sy := origin.y + float(y) * tile
		draw_line(Vector2(origin.x - extent * tile, sy), Vector2(origin.x + extent * tile, sy), grid, 1.0)
	# Center marker under the hearth.
	draw_circle(origin, 6.0, Color(0.9, 0.55, 0.25, 0.35))
