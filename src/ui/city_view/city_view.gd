extends Control
## Phase 1 city screen: an empty snowfield with the HUD.
## Shows the clock, pause and speed controls, resource stock loaded from
## data files, and the list of building definitions.

@onready var day_label: Label = %DayLabel
@onready var pause_button: Button = %PauseButton
@onready var speed_button: Button = %SpeedButton
@onready var resource_bar: HBoxContainer = %ResourceBar
@onready var building_list: VBoxContainer = %BuildingList
@onready var save_status: Label = %SaveStatus
@onready var load_notice: Label = %LoadNotice

var _resource_labels: Dictionary = {}


func _ready() -> void:
	theme = UiTheme.get_theme()
	_build_resource_bar()
	_build_building_list()
	pause_button.pressed.connect(func() -> void: GameClock.toggle_pause())
	speed_button.pressed.connect(func() -> void: GameClock.cycle_speed())
	%SaveButton.pressed.connect(_on_save)
	%MenuButton.pressed.connect(func() -> void: GameSession.return_to_menu())
	GameClock.pause_changed.connect(func(_p: bool) -> void: _refresh_clock())
	GameClock.speed_changed.connect(func(_s: float) -> void: _refresh_clock())
	load_notice.text = "已读取上次存档" if GameSession.loaded_from_save else "新的营地"
	save_status.text = ""
	_refresh_clock()


func _process(_delta: float) -> void:
	_refresh_clock()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		GameSession.return_to_menu()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.keycode == KEY_SPACE:
			GameClock.toggle_pause()
		elif key.keycode == KEY_TAB:
			GameClock.cycle_speed()


func _refresh_clock() -> void:
	day_label.text = "第 %d 天  %s" % [GameClock.get_day(), GameClock.get_time_text()]
	pause_button.text = "继续" if GameClock.paused else "暂停"
	speed_button.text = "速度 ×%d" % int(GameClock.speed)


func _build_resource_bar() -> void:
	for child in resource_bar.get_children():
		child.queue_free()
	_resource_labels.clear()
	for def in DataLoader.resources:
		var id := str(def["id"])
		var label := Label.new()
		var amount := float(GameSession.resources.get(id, 0.0))
		label.text = "%s %s" % [str(def.get("name_zh", id)), _format_amount(amount)]
		label.add_theme_color_override("font_color", Color(str(def.get("color", "#e8eef6"))))
		resource_bar.add_child(label)
		_resource_labels[id] = label


func _build_building_list() -> void:
	for child in building_list.get_children():
		child.queue_free()
	var built_ids := {}
	for b in GameSession.buildings:
		if typeof(b) == TYPE_DICTIONARY:
			built_ids[str(b.get("id", ""))] = int(b.get("level", 1))
	for def in DataLoader.buildings:
		var id := str(def["id"])
		var label := Label.new()
		var state := "等级 %d" % built_ids[id] if built_ids.has(id) else "未建造"
		label.text = "%s · %s" % [str(def.get("name_zh", id)), state]
		if not built_ids.has(id):
			label.add_theme_color_override("font_color", UiTheme.COLOR_TEXT_MUTED)
		building_list.add_child(label)


func _on_save() -> void:
	var ok := GameSession.save_game()
	save_status.text = "已保存" if ok else "保存失败"


static func _format_amount(value: float) -> String:
	if value >= 1000000.0:
		return "%.1fM" % (value / 1000000.0)
	if value >= 10000.0:
		return "%.1fK" % (value / 1000.0)
	return str(int(value))
