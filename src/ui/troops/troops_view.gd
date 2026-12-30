extends Control
## Troop overview: ready counts, training from barracks, wounded in rest ward.

@onready var summary_label: Label = %SummaryLabel
@onready var queue_label: Label = %QueueLabel
@onready var wounded_label: Label = %WoundedLabel
@onready var class_box: VBoxContainer = %ClassBox
@onready var train_class: OptionButton = %TrainClass
@onready var train_tier: OptionButton = %TrainTier
@onready var train_count: OptionButton = %TrainCount
@onready var train_button: Button = %TrainButton
@onready var train_hint: Label = %TrainHint
@onready var back_button: Button = %BackButton

var _log_connected := false


func _ready() -> void:
	theme = UiTheme.get_theme()
	back_button.pressed.connect(func() -> void: GameSession.return_to_city())
	train_button.pressed.connect(_on_train)
	_fill_options()
	_connect_logs()
	_refresh()


func _process(_delta: float) -> void:
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if DesktopShell.is_settings_open():
		return
	if event.is_action_pressed("ui_cancel"):
		GameSession.return_to_city()


func _connect_logs() -> void:
	if _log_connected or GameSession.troops == null:
		return
	GameSession.troops.log_message.connect(func(text: String) -> void: train_hint.text = text)
	_log_connected = true


func _fill_options() -> void:
	train_class.clear()
	train_class.add_item("步兵", 0)
	train_class.set_item_metadata(0, "infantry")
	train_class.add_item("枪骑兵", 1)
	train_class.set_item_metadata(1, "lancer")
	train_class.add_item("射手", 2)
	train_class.set_item_metadata(2, "marksman")
	train_tier.clear()
	train_tier.add_item("1阶 新兵", 0)
	train_tier.set_item_metadata(0, "t1")
	train_tier.add_item("2阶 戍卫", 1)
	train_tier.set_item_metadata(1, "t2")
	train_tier.add_item("3阶 精锐", 2)
	train_tier.set_item_metadata(2, "t3")
	train_count.clear()
	for n in [5, 10, 20]:
		train_count.add_item(str(n), train_count.item_count)
		train_count.set_item_metadata(train_count.item_count - 1, n)
	train_count.select(1)


func _refresh() -> void:
	var troops: TroopForce = GameSession.troops
	var sim: CitySim = GameSession.sim
	if troops == null or sim == null:
		summary_label.text = "无部队数据"
		return
	var hearth := sim.get_hearth_level()
	var rest_level := _level("rest_ward")
	summary_label.text = "就绪 %d · 伤兵 %d/%d · 暖核 %d级 · 最高可训 %s" % [
		troops.total_ready(),
		troops.total_wounded(),
		troops.infirmary_capacity(rest_level),
		hearth,
		troops.get_tier_label_zh(troops.max_trainable_tier(hearth)),
	]
	for child in class_box.get_children():
		child.queue_free()
	for troop_class in TroopForce.CLASSES:
		var line := Label.new()
		var parts: PackedStringArray = []
		for tier in TroopForce.TIERS:
			var n := troops.get_ready(troop_class, tier)
			if n > 0:
				parts.append("%s %d" % [troops.get_tier_label_zh(tier), n])
		if parts.is_empty():
			parts.append("无")
		line.text = "%s：%s" % [troops.get_class_name_zh(troop_class), " / ".join(parts)]
		class_box.add_child(line)
	var queue_lines: PackedStringArray = []
	for job in troops.training_queue:
		if typeof(job) != TYPE_DICTIONARY:
			continue
		var left := float(job.get("unit_seconds", 1)) - float(job.get("progress", 0))
		queue_lines.append("训练中 %d×%s%s · 下一名约 %.0f 秒" % [
			int(job.get("remaining_count", 0)),
			troops.get_tier_label_zh(str(job.get("tier", ""))),
			troops.get_class_name_zh(str(job.get("troop_class", ""))),
			maxf(0.0, left),
		])
	queue_label.text = "训练队列：\n" + ("\n".join(queue_lines) if not queue_lines.is_empty() else "空闲")
	var wounded_lines: PackedStringArray = []
	for troop_class in TroopForce.CLASSES:
		for tier in TroopForce.TIERS:
			var w := troops.get_wounded(troop_class, tier)
			if w > 0:
				wounded_lines.append("%s%s %d" % [troops.get_tier_label_zh(tier), troops.get_class_name_zh(troop_class), w])
	wounded_label.text = "归息所：\n" + ("\n".join(wounded_lines) if not wounded_lines.is_empty() else "无伤兵")


func _on_train() -> void:
	var troops: TroopForce = GameSession.troops
	var sim: CitySim = GameSession.sim
	if troops == null or sim == null:
		return
	var troop_class := str(train_class.get_item_metadata(train_class.selected))
	var tier := str(train_tier.get_item_metadata(train_tier.selected))
	var count := int(train_count.get_item_metadata(train_count.selected))
	var classes: Dictionary = troops.cfg.get("classes", {})
	var class_entry: Dictionary = classes.get(troop_class, {}) if typeof(classes.get(troop_class, {})) == TYPE_DICTIONARY else {}
	var barracks_id := str(class_entry.get("barracks_id", ""))
	var barracks_level := _level(barracks_id)
	var ok := troops.start_training(troop_class, tier, count, sim.get_hearth_level(), barracks_level, sim.resources)
	if ok:
		sim.changed.emit()
		GameSession.save_game()
	_refresh()


func _level(building_id: String) -> int:
	var sim: CitySim = GameSession.sim
	if sim == null:
		return 0
	var b := sim.get_building(building_id)
	if b.is_empty() or not bool(b.get("built", false)):
		return 0
	return int(b.get("level", 1))
