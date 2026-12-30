class_name TutorialPanel
extends PanelContainer
## Beginner guidance shown on the city screen. Progress is stored in the save.

signal finished
signal step_changed(step: int)

const STEPS: Array = [
	{
		"title": "欢迎来到霜境",
		"body": "你带领幸存者在冰雪中建立营地。暖核是营地的核心：它提供温暖，它的等级也决定其他建筑能升到几级。\n\n左上角显示天数、时间和天气。夜里和暴风雪时会更冷。",
	},
	{
		"title": "照顾暖核",
		"body": "点击地图中央的暖核，可以开启或关闭它，也可以开启最大功率。最大功率更暖，但更耗燃料。\n\n燃料不足时暖核会熄灭，幸存者容易生病。",
		"building": "hearth",
	},
	{
		"title": "安排幸存者工作",
		"body": "点击伐木场、燃料坑、矿坑或狩猎屋，把空闲的幸存者派去工作，资源才会持续产出。木屋可以招募新的幸存者。",
	},
	{
		"title": "升级建筑",
		"body": "选中建筑后点击「升级」或「建造」。升级消耗资源并需要等待，其他建筑的等级不能超过暖核。\n\n右侧的任务栏会提示你当前的短期目标。",
	},
	{
		"title": "英雄、部队与世界",
		"body": "顶部按钮可以进入英雄、招募、探险、部队、世界、研习和任务。探险和远征能带回资源与养成材料，研习所的研究能提升整个营地。",
	},
	{
		"title": "常用操作",
		"body": "空格：暂停 / 继续    Tab：切换速度\n滚轮：缩放地图    右键或中键拖动：移动视角    Home：复位视角\nF2：设置    F5：保存    F11：全屏    Esc：返回\n\n随时按 F1 可以重新打开这份引导。",
	},
]

var step: int = 0
var _title: Label
var _body: Label
var _progress: Label
var _prev: Button
var _next: Button


func _ready() -> void:
	theme = UiTheme.get_theme()
	custom_minimum_size = Vector2(520, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 18)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var tag := Label.new()
	tag.text = "新手引导"
	tag.add_theme_color_override("font_color", UiTheme.COLOR_ACCENT)
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(tag)
	_progress = Label.new()
	_progress.add_theme_color_override("font_color", UiTheme.COLOR_TEXT_MUTED)
	header.add_child(_progress)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 26)
	column.add_child(_title)
	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(480, 0)
	_body.add_theme_font_size_override("font_size", 18)
	column.add_child(_body)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)
	var skip := Button.new()
	skip.name = "GuideSkip"
	skip.text = "跳过引导"
	skip.pressed.connect(func() -> void: finished.emit())
	buttons.add_child(skip)
	var grow := Control.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(grow)
	_prev = Button.new()
	_prev.name = "GuidePrev"
	_prev.text = "上一步"
	_prev.pressed.connect(func() -> void: show_step(step - 1))
	buttons.add_child(_prev)
	_next = Button.new()
	_next.name = "GuideNext"
	_next.text = "下一步"
	_next.pressed.connect(_on_next)
	buttons.add_child(_next)
	show_step(step)


func show_step(index: int) -> void:
	step = clampi(index, 0, STEPS.size() - 1)
	var data: Dictionary = STEPS[step]
	_title.text = str(data["title"])
	_body.text = str(data["body"])
	_progress.text = "%d / %d" % [step + 1, STEPS.size()]
	_prev.disabled = step == 0
	_next.text = "开始游戏" if step == STEPS.size() - 1 else "下一步"
	step_changed.emit(step)


func _on_next() -> void:
	if step >= STEPS.size() - 1:
		finished.emit()
	else:
		show_step(step + 1)


func focus_building() -> String:
	return str((STEPS[step] as Dictionary).get("building", ""))
