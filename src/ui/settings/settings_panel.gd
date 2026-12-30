class_name SettingsPanel
extends PanelContainer
## Shared settings panel: volume, resolution, fullscreen and the shortcut list.

signal closed

const SHORTCUTS: Array = [
	["空格", "暂停 / 继续时间"],
	["Tab", "切换速度 1x / 2x / 4x"],
	["Esc", "关闭面板；城市中返回主菜单，其他界面返回城市"],
	["F1", "打开 / 关闭新手引导"],
	["F2", "打开 / 关闭设置"],
	["F5 或 Cmd/Ctrl+S", "保存游戏"],
	["F11", "切换全屏"],
	["H / G / E", "英雄 / 招募 / 探险"],
	["T / W", "部队 / 世界地图"],
	["R / Q", "研习 / 任务"],
	["+ / -", "放大 / 缩小城市地图"],
	["Home", "复位城市视角"],
	["右键或中键拖动", "移动城市视角"],
	["滚轮", "缩放城市地图"],
]

var _resolution_option: OptionButton
var _fullscreen_check: CheckButton
var _sliders: Dictionary = {}
var _syncing := false


func _ready() -> void:
	theme = UiTheme.get_theme()
	custom_minimum_size = Vector2(760, 0)
	_build()
	SettingsManager.settings_changed.connect(sync)
	sync()


func _label(text: String, size: int = 20, color: Color = UiTheme.COLOR_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _build() -> void:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 24)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 32)
	margin.add_child(columns)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 12)
	left.custom_minimum_size = Vector2(380, 0)
	columns.add_child(left)
	var heading := _label("设置", 30)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(heading)

	left.add_child(_label("声音", 22, UiTheme.COLOR_ACCENT))
	_add_volume_row(left, "主音量", "master")
	_add_volume_row(left, "音乐", "music")
	_add_volume_row(left, "音效", "sfx")

	left.add_child(_label("画面", 22, UiTheme.COLOR_ACCENT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var rl := _label("分辨率")
	rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rl)
	_resolution_option = OptionButton.new()
	_resolution_option.name = "ResolutionOption"
	_resolution_option.custom_minimum_size = Vector2(200, 40)
	for res in SettingsManager.RESOLUTIONS:
		_resolution_option.add_item("%d × %d" % [res.x, res.y])
	_resolution_option.item_selected.connect(_on_resolution_selected)
	row.add_child(_resolution_option)
	left.add_child(row)

	_fullscreen_check = CheckButton.new()
	_fullscreen_check.name = "FullscreenCheck"
	_fullscreen_check.text = "全屏（F11）"
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	left.add_child(_fullscreen_check)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(spacer)
	var close := Button.new()
	close.name = "SettingsCloseButton"
	close.text = "返回"
	close.custom_minimum_size = Vector2(0, 44)
	close.pressed.connect(func() -> void: closed.emit())
	left.add_child(close)

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	right.add_child(_label("快捷键", 22, UiTheme.COLOR_ACCENT))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 6)
	right.add_child(grid)
	for item in SHORTCUTS:
		grid.add_child(_label(str(item[0]), 17, UiTheme.COLOR_ACCENT))
		grid.add_child(_label(str(item[1]), 17))


func _add_volume_row(parent: VBoxContainer, title: String, kind: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l := _label(title)
	l.custom_minimum_size = Vector2(80, 0)
	row.add_child(l)
	var slider := HSlider.new()
	slider.name = "Volume_" + kind
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(160, 28)
	var value_label := _label("", 18, UiTheme.COLOR_TEXT_MUTED)
	value_label.custom_minimum_size = Vector2(56, 0)
	slider.value_changed.connect(func(v: float) -> void:
		value_label.text = "%d%%" % int(round(v))
		if not _syncing:
			SettingsManager.set_volume(kind, v / 100.0)
	)
	slider.drag_ended.connect(func(_changed: bool) -> void: AudioManager.play("confirm"))
	row.add_child(slider)
	row.add_child(value_label)
	parent.add_child(row)
	_sliders[kind] = [slider, value_label]


func sync() -> void:
	_syncing = true
	for kind in _sliders:
		var pair: Array = _sliders[kind]
		var slider := pair[0] as HSlider
		slider.value = round(SettingsManager.get_volume(str(kind)) * 100.0)
		(pair[1] as Label).text = "%d%%" % int(round(slider.value))
	var current := SettingsManager.RESOLUTIONS.find(SettingsManager.resolution)
	_resolution_option.select(maxi(current, 0))
	_resolution_option.disabled = SettingsManager.fullscreen
	_fullscreen_check.set_pressed_no_signal(SettingsManager.fullscreen)
	_syncing = false


func _on_resolution_selected(index: int) -> void:
	if _syncing:
		return
	if index >= 0 and index < SettingsManager.RESOLUTIONS.size():
		SettingsManager.set_resolution(SettingsManager.RESOLUTIONS[index])


func _on_fullscreen_toggled(on: bool) -> void:
	if _syncing:
		return
	SettingsManager.set_fullscreen(on)
