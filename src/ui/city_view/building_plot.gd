extends Control
## A single top-down building marker on the city map.

signal selected(building_uid: String)
## Pan, drag and wheel events, converted to city-map coordinates.
signal camera_input(event: InputEvent)

var building_uid: String = ""
var building_id: String = ""
var _fill: ColorRect
var _border: ColorRect
var _title: Label
var _subtitle: Label
var _selected: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	gui_input.connect(_on_gui_input)
	mouse_entered.connect(func() -> void: _set_hover(true))
	mouse_exited.connect(func() -> void: _set_hover(false))
	_border = ColorRect.new()
	_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_border.color = Color(0.15, 0.2, 0.28, 0.95)
	_border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_border)
	_fill = ColorRect.new()
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fill.offset_left = 3
	_fill.offset_top = 3
	_fill.offset_right = -3
	_fill.offset_bottom = -3
	add_child(_fill)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 8
	column.offset_top = 8
	column.offset_right = -8
	column.offset_bottom = -8
	column.add_theme_constant_override("separation", 2)
	add_child(column)
	_title = Label.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 15)
	_title.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	column.add_child(_title)
	_subtitle = Label.new()
	_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 12)
	_subtitle.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95, 0.9))
	column.add_child(_subtitle)


func setup(uid: String, def: Dictionary, pixel_size: Vector2) -> void:
	building_uid = uid
	building_id = str(def.get("id", uid))
	custom_minimum_size = Vector2.ZERO
	size = pixel_size
	tooltip_text = "点击查看%s" % str(def.get("name_zh", uid))
	_fill.color = Color(str(def.get("color", "#7a8699")))
	_title.text = str(def.get("name_zh", uid))
	refresh(null)


func refresh(sim: CitySim) -> void:
	if sim == null:
		_subtitle.text = ""
		return
	# Tint only the building surface so its name stays readable at night.
	var tint := Color.WHITE
	var night := sim.is_night()
	var blizzard := sim.blizzard_remaining > 0.0
	if night:
		tint = Color(0.48, 0.54, 0.72, 1)
		if blizzard:
			tint = Color(0.43, 0.55, 0.75, 1)
		if building_id == "hearth" and sim.hearth_on:
			tint = Color(0.95, 0.86, 0.75, 1)
	elif blizzard:
		tint = Color(0.62, 0.76, 0.90, 1)
	_fill.self_modulate = tint
	var b := sim.get_building(building_uid)
	if b.is_empty():
		_subtitle.text = ""
		return
	if not bool(b.get("built", false)):
		if float(b.get("upgrade_remaining", 0.0)) > 0.0:
			_subtitle.text = "建造中 %.0fs" % float(b.get("upgrade_remaining", 0.0))
			_fill.modulate = Color(1, 1, 1, 0.7)
		else:
			_subtitle.text = "未建造"
			_fill.modulate = Color(1, 1, 1, 0.35)
		return
	_fill.modulate = Color(1, 1, 1, 1)
	var level := int(b.get("level", 1))
	if float(b.get("upgrade_remaining", 0.0)) > 0.0:
		_subtitle.text = "升级中 %.0fs" % float(b.get("upgrade_remaining", 0.0))
	elif building_id == "hearth":
		var state := "熄灭"
		if sim.hearth_on:
			state = "最大功率" if sim.hearth_max_power else "燃烧中"
		_subtitle.text = "Lv%d · %s" % [level, state]
	else:
		var slots := sim.get_worker_slots(b)
		if slots > 0:
			_subtitle.text = "Lv%d · 工位 %d/%d" % [level, sim.count_assigned(building_uid), slots]
		else:
			_subtitle.text = "Lv%d" % level


func set_selected(value: bool) -> void:
	_selected = value
	_border.color = Color(0.95, 0.82, 0.35, 1.0) if _selected else Color(0.15, 0.2, 0.28, 0.95)


func _set_hover(on: bool) -> void:
	if _selected:
		return
	_border.color = Color(0.62, 0.76, 0.95, 1.0) if on else Color(0.15, 0.2, 0.28, 0.95)


func set_zoom(zoom: float) -> void:
	if _title == null:
		return
	_title.add_theme_font_size_override("font_size", int(clampf(15.0 * zoom, 10.0, 22.0)))
	_subtitle.add_theme_font_size_override("font_size", int(clampf(12.0 * zoom, 9.0, 18.0)))
	_title.visible = zoom >= 0.7
	_subtitle.visible = zoom >= 0.8


func _forward_camera_event(event: InputEvent) -> void:
	var copy := event.duplicate()
	if copy is InputEventMouse:
		(copy as InputEventMouse).position += position
	camera_input.emit(copy)
	accept_event()


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			selected.emit(building_uid)
		elif mb.button_index != MOUSE_BUTTON_LEFT:
			_forward_camera_event(event)
	elif event is InputEventMouseMotion:
		_forward_camera_event(event)
