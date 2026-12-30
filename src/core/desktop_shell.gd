extends Node
## Global desktop shortcuts and the settings overlay, available in every scene.

const SETTINGS_PANEL := preload("res://src/ui/settings/settings_panel.gd")

var _layer: CanvasLayer
var _dim: ColorRect
var _panel: SettingsPanel
var _toast: Label
var _toast_left := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 50
	add_child(_layer)
	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.04, 0.08, 0.6)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = false
	_layer.add_child(_dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.add_child(center)
	_panel = SETTINGS_PANEL.new()
	center.add_child(_panel)
	_panel.closed.connect(close_settings)

	_toast = Label.new()
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_top = 120
	_toast.offset_left = -200
	_toast.offset_right = 200
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 22)
	_toast.add_theme_color_override("font_color", UiTheme.COLOR_ACCENT)
	_toast.visible = false
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_toast)


func _process(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_toast.visible = false


func is_settings_open() -> bool:
	return _dim.visible


func open_settings() -> void:
	_panel.sync()
	_dim.visible = true


func close_settings() -> void:
	_dim.visible = false


func toggle_settings() -> void:
	if _dim.visible:
		close_settings()
	else:
		open_settings()


func show_toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast_left = 1.8


func _scene_kind() -> String:
	var scene := get_tree().current_scene
	if scene == null:
		return ""
	var n := str(scene.name)
	if n == "MainMenu":
		return "menu"
	if n == "CityView" or n == "City":
		return "city"
	return "other"


func _is_save_key(key: InputEventKey) -> bool:
	return key.keycode == KEY_F5 or (key.keycode == KEY_S and (key.meta_pressed or key.ctrl_pressed))


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode == KEY_F11 or (key.keycode == KEY_ENTER and key.alt_pressed):
		SettingsManager.toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_F2:
		toggle_settings()
		get_viewport().set_input_as_handled()
		return
	if _dim.visible:
		if key.keycode == KEY_ESCAPE:
			close_settings()
			get_viewport().set_input_as_handled()
		return
	if _is_save_key(key) and GameSession.active:
		var ok := GameSession.save_game()
		show_toast("已保存" if ok else "保存失败，请检查磁盘空间或权限")
		AudioManager.play("confirm" if ok else "error")
		get_viewport().set_input_as_handled()
		return
	var kind := _scene_kind()
	if kind == "menu" or kind == "":
		return
	if key.keycode == KEY_F1:
		if kind != "city":
			GameSession.return_to_city()
		GameSession.guide_pending = true
		GameSession.guide_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if kind != "city":
		# From sub screens, the screen shortcuts jump straight to another screen.
		var target := _screen_for_key(key.keycode)
		if not target.is_empty():
			_open_screen(target)
			get_viewport().set_input_as_handled()


func _screen_for_key(keycode: int) -> String:
	match keycode:
		KEY_H:
			return "heroes"
		KEY_G:
			return "recruit"
		KEY_E:
			return "exploration"
		KEY_T:
			return "troops"
		KEY_W:
			return "world"
		KEY_R:
			return "research"
		KEY_Q:
			return "quests"
	return ""


func _open_screen(target: String) -> void:
	match target:
		"troops":
			GameSession.open_troops()
		"world":
			GameSession.open_world_map()
		"research":
			GameSession.open_research()
		"quests":
			GameSession.open_quests("chapter")
		_:
			GameSession.open_heroes(target)
