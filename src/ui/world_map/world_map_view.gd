extends Control
## Solo world map: gather nodes, beasts, marches, formation and battle reports.

@onready var status_label: Label = %StatusLabel
@onready var node_list: ItemList = %NodeList
@onready var detail_label: Label = %DetailLabel
@onready var troop_box: VBoxContainer = %TroopBox
@onready var hero_box: HBoxContainer = %HeroBox
@onready var march_button: Button = %MarchButton
@onready var auto_button: Button = %AutoButton
@onready var clear_button: Button = %ClearButton
@onready var marches_label: Label = %MarchesLabel
@onready var report_label: Label = %ReportLabel
@onready var map_draw: Control = %MapDraw
@onready var back_button: Button = %BackButton

var _selected_node: String = ""
var _alloc: Dictionary = {}
var _spin: Dictionary = {}
var _hero_buttons: Array = []
var _connected := false


func _ready() -> void:
	theme = UiTheme.get_theme()
	back_button.pressed.connect(func() -> void: GameSession.return_to_city())
	march_button.pressed.connect(_on_march)
	auto_button.pressed.connect(_on_auto_formation)
	clear_button.pressed.connect(_on_clear_formation)
	node_list.item_selected.connect(_on_node_selected)
	if map_draw:
		map_draw.set_script(load("res://src/ui/world_map/map_canvas.gd"))
		map_draw.drawer = _draw_map
		map_draw.gui_input.connect(_on_map_input)
		map_draw.mouse_filter = Control.MOUSE_FILTER_STOP
	_connect_signals()
	_rebuild_nodes()
	_rebuild_troop_alloc()
	_rebuild_heroes()
	_refresh()
	if GameSession.world != null and not GameSession.world.last_report.is_empty():
		_show_report(GameSession.world.last_report)


func _process(_delta: float) -> void:
	_refresh()
	if map_draw:
		map_draw.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if DesktopShell.is_settings_open():
		return
	if event.is_action_pressed("ui_cancel"):
		GameSession.return_to_city()


func _connect_signals() -> void:
	if _connected or GameSession.world == null:
		return
	GameSession.world.battle_resolved.connect(_show_report)
	GameSession.world.log_message.connect(func(t: String) -> void: status_label.text = t)
	_connected = true


func _rebuild_nodes() -> void:
	node_list.clear()
	if GameSession.world == null:
		return
	for node in GameSession.world.get_nodes():
		if typeof(node) != TYPE_DICTIONARY:
			continue
		var kind := str(node.get("kind", ""))
		var tag := "采集" if kind == "resource" else "野怪"
		var nid := str(node.get("id", ""))
		var status := GameSession.world.node_status_text(nid)
		var text := "[%s] %s %d级 · %s" % [tag, str(node.get("name_zh", "")), int(node.get("level", 1)), status]
		node_list.add_item(text)
		node_list.set_item_metadata(node_list.item_count - 1, nid)


func _rebuild_troop_alloc() -> void:
	for child in troop_box.get_children():
		child.queue_free()
	_spin.clear()
	_alloc.clear()
	var troops: TroopForce = GameSession.troops
	if troops == null:
		return
	for troop_class in TroopForce.CLASSES:
		for tier in TroopForce.TIERS:
			var ready := troops.get_ready(troop_class, tier)
			if ready <= 0 and tier != "t1":
				continue
			var row := HBoxContainer.new()
			var label := Label.new()
			label.custom_minimum_size = Vector2(250, 0)
			label.text = "%s（%d）" % [troops.get_unit_name_zh("%s_%s" % [troop_class, tier]), ready]
			row.add_child(label)
			var spin := SpinBox.new()
			spin.min_value = 0
			spin.max_value = maxi(ready, 0)
			spin.value = 0
			spin.custom_minimum_size = Vector2(110, 0)
			var key := "%s_%s" % [troop_class, tier]
			spin.value_changed.connect(func(v: float) -> void: _alloc[key] = int(v))
			row.add_child(spin)
			troop_box.add_child(row)
			_spin[key] = spin


func _rebuild_heroes() -> void:
	for child in hero_box.get_children():
		child.queue_free()
	_hero_buttons.clear()
	var world: MarchSystem = GameSession.world
	var heroes: HeroRoster = GameSession.heroes
	if world == null or heroes == null:
		return
	for i in 3:
		var col := VBoxContainer.new()
		var title := Label.new()
		title.text = "英雄位 %d" % (i + 1)
		col.add_child(title)
		var opt := OptionButton.new()
		opt.custom_minimum_size = Vector2(150, 32)
		opt.add_item("（空）", 0)
		opt.set_item_metadata(0, "")
		var selected := 0
		var idx := 1
		for hid in heroes.owned_ids():
			var id := str(hid)
			var occupied := world.is_hero_occupied(id)
			var label := "%s·%s" % [heroes.hero_name(id), heroes.class_name_zh(str(heroes.get_def(id).get("troop_class", "")))]
			if occupied:
				label += "（出征中）"
			opt.add_item(label, idx)
			opt.set_item_metadata(idx, id)
			# Keep the currently assigned slot selectable; block picking an occupied hero into another slot.
			opt.set_item_disabled(idx, occupied and str(world.formation[i]) != id)
			if str(world.formation[i]) == id:
				selected = idx
			idx += 1
		opt.select(selected)
		var slot := i
		opt.item_selected.connect(func( whichel: int) -> void:
			world.set_formation_slot(slot, str(opt.get_item_metadata(whichel)))
			GameSession.save_game()
		)
		col.add_child(opt)
		hero_box.add_child(col)
		_hero_buttons.append(opt)


func _on_node_selected(index: int) -> void:
	_selected_node = str(node_list.get_item_metadata(index))
	_update_detail()


func _update_detail() -> void:
	var world: MarchSystem = GameSession.world
	if world == null or _selected_node.is_empty():
		detail_label.text = "选择地图目标"
		return
	var node := world.get_node(_selected_node)
	if node.is_empty():
		detail_label.text = "未知目标"
		return
	var kind := str(node.get("kind", ""))
	var status := world.node_status_text(_selected_node)
	if kind == "resource":
		detail_label.text = "%s
资源：%s · 当前 %d / 满载 %d
状态：%s
距离约 %.1f" % [
			str(node.get("name_zh", "")),
			_resource_name(str(node.get("resource", ""))),
			world.get_node_remaining(_selected_node),
			int(node.get("load", 0)),
			status,
			_distance(node),
		]
	else:
		var enemy: Dictionary = node.get("troops", {}) if typeof(node.get("troops", {})) == TYPE_DICTIONARY else {}
		var parts: PackedStringArray = []
		for key in enemy:
			parts.append("%s×%d" % [_troop_name(str(key)), int(enemy[key])])
		detail_label.text = "%s %d级
敌军：%s
状态：%s
距离约 %.1f" % [
			str(node.get("name_zh", "")),
			int(node.get("level", 1)),
			"、".join(parts) if not parts.is_empty() else "无",
			status,
			_distance(node),
		]


func _distance(node: Dictionary) -> float:
	return Vector2(float(node.get("x", 0)), float(node.get("y", 0))).length()


func _composition_from_ui() -> Dictionary:
	var comp := {}
	for key in _alloc:
		var n := int(_alloc[key])
		if n > 0:
			comp[str(key)] = n
	# Also read spins in case value_changed did not fire.
	for key in _spin:
		var spin: SpinBox = _spin[key]
		var n := int(spin.value)
		if n > 0:
			comp[str(key)] = n
	return comp


func _on_march() -> void:
	if _selected_node.is_empty():
		status_label.text = "请先选择目标"
		return
	var world: MarchSystem = GameSession.world
	var troops: TroopForce = GameSession.troops
	var sim: CitySim = GameSession.sim
	if world == null or troops == null or sim == null:
		return
	var hall := _level("march_hall")
	var comp := _composition_from_ui()
	var gate := world.can_start_march(_selected_node, comp, hall, troops)
	if not bool(gate.get("ok", false)):
		status_label.text = str(gate.get("reason", "无法出征"))
		return
	if world.start_march(_selected_node, comp, GameSession.heroes, troops, hall):
		status_label.text = "部队已出发"
		GameSession.save_game()
		_rebuild_troop_alloc()
	_refresh()


func _on_auto_formation() -> void:
	if GameSession.world != null and GameSession.heroes != null:
		GameSession.world.auto_formation(GameSession.heroes)
		_rebuild_heroes()
		GameSession.save_game()


func _on_clear_formation() -> void:
	if GameSession.world != null:
		GameSession.world.clear_formation()
		_rebuild_heroes()
		GameSession.save_game()


func _refresh() -> void:
	var world: MarchSystem = GameSession.world
	var sim: CitySim = GameSession.sim
	if world == null or sim == null:
		return
	var hall := _level("march_hall")
	status_label.text = "行军 %d/%d · 点击目标后分配部队出征" % [world.active_march_count(), world.march_slots(hall)]
	var lines: PackedStringArray = []
	for m in world.marches:
		if typeof(m) != TYPE_DICTIONARY:
			continue
		var node := world.get_node(str(m.get("node_id", "")))
		var phase := str(m.get("phase", ""))
		var phase_zh := "未知状态"
		match phase:
			"outbound":
				phase_zh = "前往中 %.0f 秒" % float(m.get("travel_remaining", 0))
			"gathering":
				phase_zh = "采集中 %.0f 秒" % float(m.get("gather_remaining", 0))
			"returning":
				phase_zh = "返回中 %.0f 秒" % float(m.get("travel_remaining", 0))
		lines.append("%s · %s" % [str(node.get("name_zh", "未知目标")), phase_zh])
	marches_label.text = "进行中的行军：\n" + ("\n".join(lines) if not lines.is_empty() else "无")
	_update_detail()



func _report_history_text() -> String:
	var world: MarchSystem = GameSession.world
	if world == null or world.report_log.is_empty():
		return ""
	var lines: PackedStringArray = ["最近战报："]
	for i in mini(5, world.report_log.size()):
		var item: Dictionary = world.report_log[i]
		var tag := "胜" if bool(item.get("victory", false)) else "负"
		lines.append("  [%s] %s · %d 回合" % [tag, str(item.get("node_name", "未知")), int(item.get("rounds", 0))])
	return "
".join(lines)

func _show_report(report: Dictionary) -> void:
	var scroll := get_node_or_null("%ReportScroll") as ScrollContainer
	if scroll:
		scroll.scroll_vertical = 0
	if report.is_empty():
		report_label.text = "暂无战报" + _report_history_text()
		return
	var lines: PackedStringArray = []
	lines.append("战报 · %s" % str(report.get("node_name", "未知目标")))
	var result_index := lines.size()
	lines.append("结果：%s（%s）" % ["胜利" if bool(report.get("victory", false)) else "失败", str(report.get("reason", ""))])
	var wounded: Dictionary = report.get("attacker_wounded", {}) if typeof(report.get("attacker_wounded", {})) == TYPE_DICTIONARY else {}
	var dead: Dictionary = report.get("attacker_dead", {}) if typeof(report.get("attacker_dead", {})) == TYPE_DICTIONARY else {}
	var w_total := 0
	var d_total := 0
	for k in wounded:
		w_total += int(wounded[k])
	for k in dead:
		d_total += int(dead[k])
	lines[result_index] += "　｜　我军阵亡 %d · 伤兵 %d" % [d_total, w_total]
	var hero_ids: Variant = report.get("heroes", [])
	if typeof(hero_ids) == TYPE_ARRAY and not (hero_ids as Array).is_empty() and GameSession.heroes != null:
		var hero_names: PackedStringArray = []
		for hid in hero_ids:
			hero_names.append(str(GameSession.heroes.get_def(str(hid)).get("name_zh", "未知英雄")))
		lines.append("出征英雄：" + "、".join(hero_names))
	for section in [
		["attacker_start", "我军出征"],
		["defender_start", "敌军"],
		["attacker_wounded", "我军伤兵"],
		["attacker_dead", "我军阵亡"],
	]:
		var values: Variant = report.get(section[0], {})
		if typeof(values) == TYPE_DICTIONARY and not (values as Dictionary).is_empty():
			lines.append("%s：%s" % [section[1], _format_composition(values)])
	var rounds: Array = report.get("rounds", []) if typeof(report.get("rounds", [])) == TYPE_ARRAY else []
	for round in rounds:
		if typeof(round) != TYPE_DICTIONARY:
			continue
		lines.append("第 %d 回合" % int(round.get("round", 0)))
		var events: Array = round.get("events", []) if typeof(round.get("events", [])) == TYPE_ARRAY else []
		for ev in events:
			lines.append("  · %s" % _localize_report_event(str(ev)))
	var history := _report_history_text()
	if not history.is_empty():
		lines.append("")
		lines.append(history.strip_edges())
	report_label.text = "\n".join(lines)


func _resource_name(resource_id: String) -> String:
	return str(DataLoader.get_resource(resource_id).get("name_zh", "未知资源"))


func _troop_name(key: String) -> String:
	var troops: TroopForce = GameSession.troops
	if troops == null:
		return "未知部队"
	return troops.get_unit_name_zh(key)


func _format_composition(composition: Dictionary) -> String:
	var parts: PackedStringArray = []
	for key in composition:
		parts.append("%s×%d" % [_troop_name(str(key)), int(composition[key])])
	return "、".join(parts) if not parts.is_empty() else "无"


## Translate identifiers retained in battle events from earlier saves.
func _localize_report_event(event_text: String) -> String:
	var regex := RegEx.new()
	regex.compile("(infantry|lancer|marksman)_t[0-9]+(?:[x×]([0-9]+))?")
	var matches := regex.search_all(event_text)
	var result := event_text
	for i in range(matches.size() - 1, -1, -1):
		var found: RegExMatch = matches[i]
		var raw := found.get_string()
		var count := found.get_string(2)
		var key := raw
		if not count.is_empty():
			key = raw.substr(0, raw.length() - count.length() - 1)
		var replacement := _troop_name(key)
		if not count.is_empty():
			replacement += "×" + count
		result = result.substr(0, found.get_start()) + replacement + result.substr(found.get_end())
	for resource_id in ["food", "wood", "fuel", "metal"]:
		result = result.replace(resource_id, _resource_name(resource_id))
	return result


func _level(building_id: String) -> int:
	var sim: CitySim = GameSession.sim
	if sim == null:
		return 0
	var b := sim.get_building(building_id)
	if b.is_empty() or not bool(b.get("built", false)):
		return 0
	return int(b.get("level", 1))


func _draw_map() -> void:
	if map_draw == null or GameSession.world == null:
		return
	var center := map_draw.size * 0.5
	var scale := 42.0
	map_draw.draw_circle(center, 14.0, Color(0.90, 0.55, 0.28, 1))
	map_draw.draw_string(UiTheme.get_theme().default_font, center + Vector2(-80, 32), "营地", HORIZONTAL_ALIGNMENT_CENTER, 160, 16, Color(0.95, 0.95, 1))
	for node in GameSession.world.get_nodes():
		if typeof(node) != TYPE_DICTIONARY:
			continue
		var pos := center + Vector2(float(node.get("x", 0)), float(node.get("y", 0))) * scale
		var kind := str(node.get("kind", ""))
		var color := Color(0.45, 0.75, 0.55, 1) if kind == "resource" else Color(0.85, 0.40, 0.40, 1)
		if str(node.get("id", "")) == _selected_node:
			map_draw.draw_circle(pos, 16.0, Color(0.95, 0.85, 0.35, 0.9))
		map_draw.draw_circle(pos, 10.0, color)
		map_draw.draw_string(UiTheme.get_theme().default_font, pos + Vector2(-80, 32), str(node.get("name_zh", "")), HORIZONTAL_ALIGNMENT_CENTER, 160, 16, Color(0.9, 0.93, 1))
	for m in GameSession.world.marches:
		if typeof(m) != TYPE_DICTIONARY:
			continue
		var node := GameSession.world.get_node(str(m.get("node_id", "")))
		var dest := center + Vector2(float(node.get("x", 0)), float(node.get("y", 0))) * scale
		var total := maxf(0.01, float(m.get("travel_total", 1)))
		var rem := clampf(float(m.get("travel_remaining", 0)), 0.0, total)
		var phase := str(m.get("phase", ""))
		var t := 1.0 - rem / total
		if phase == "returning":
			t = rem / total
		elif phase == "gathering":
			t = 1.0
		var pos := center.lerp(dest, t)
		map_draw.draw_circle(pos, 6.0, Color(0.95, 0.95, 0.2, 1))


func _on_map_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT or GameSession.world == null:
		return
	var center := map_draw.size * 0.5
	var scale := 42.0
	var best := ""
	var best_d := 18.0
	for node in GameSession.world.get_nodes():
		if typeof(node) != TYPE_DICTIONARY:
			continue
		var pos := center + Vector2(float(node.get("x", 0)), float(node.get("y", 0))) * scale
		var d := pos.distance_to(mb.position)
		if d < best_d:
			best_d = d
			best = str(node.get("id", ""))
	if best.is_empty():
		return
	_selected_node = best
	for i in node_list.item_count:
		if str(node_list.get_item_metadata(i)) == best:
			node_list.select(i)
			break
	_update_detail()
	map_draw.queue_redraw()
