extends Control
## Phase 5 research screen: development, economy and battle trees.

var _tree: String = "development"
var _selected: String = ""
var _tree_buttons: Dictionary = {}
var _list: VBoxContainer
var _detail: VBoxContainer
var _status: Label
var _hall: Label


func _ready() -> void:
	theme = UiTheme.get_theme()
	_build_ui()
	if GameSession.research != null:
		var first: Array = GameSession.research.techs_in_tree(_tree)
		if not first.is_empty():
			_selected = str(first[0].get("id", ""))
	_refresh()


func _process(_delta: float) -> void:
	_refresh_status()
	_refresh_detail_progress()


func _unhandled_input(event: InputEvent) -> void:
	if DesktopShell.is_settings_open():
		return
	if event.is_action_pressed("ui_cancel"):
		GameSession.return_to_city()


func _label(text: String, size: int = 20, color: Color = UiTheme.COLOR_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.14, 0.20, 1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	margin.add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	root.add_child(top)
	var title := _label("研习所 · 研究", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_hall = _label("", 20, UiTheme.COLOR_TEXT_MUTED)
	_hall.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_hall)
	var back := Button.new()
	back.text = "返回城市"
	back.custom_minimum_size = Vector2(120, 40)
	back.pressed.connect(func() -> void: GameSession.return_to_city())
	top.add_child(back)

	_status = _label("", 20)
	root.add_child(_status)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	root.add_child(tabs)
	for tree in ResearchLab.TREE_IDS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(140, 40)
		var key := tree
		b.pressed.connect(func() -> void: _show_tree(key))
		tabs.add_child(b)
		_tree_buttons[tree] = b

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root.add_child(body)

	var list_panel := PanelContainer.new()
	list_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_panel.size_flags_stretch_ratio = 1.3
	body.add_child(list_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_panel.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)

	var detail_panel := PanelContainer.new()
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(detail_panel)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 10)
	detail_panel.add_child(_detail)


func _show_tree(tree: String) -> void:
	_tree = tree
	var list: Array = GameSession.research.techs_in_tree(tree) if GameSession.research != null else []
	if not list.is_empty():
		_selected = str(list[0].get("id", ""))
	_refresh()


func _refresh() -> void:
	var lab: ResearchLab = GameSession.research
	var sim: CitySim = GameSession.sim
	if lab == null or sim == null:
		return
	var hall := lab.hall_level(sim)
	_hall.text = "研习所 %d 级" % hall if hall > 0 else "研习所尚未建造"
	for tree in _tree_buttons:
		var b: Button = _tree_buttons[tree]
		var done := 0
		var total := 0
		for t in lab.techs_in_tree(tree):
			done += lab.get_level(str(t.get("id", "")))
			total += lab.max_level(str(t.get("id", "")))
		b.text = "%s %d/%d" % [lab.tree_name_zh(tree), done, total]
		b.modulate = Color(1.2, 1.1, 0.8) if tree == _tree else Color.WHITE
	_rebuild_list()
	_rebuild_detail()
	_refresh_status()


func _rebuild_list() -> void:
	for c in _list.get_children():
		c.queue_free()
	var lab: ResearchLab = GameSession.research
	var sim: CitySim = GameSession.sim
	for t in lab.techs_in_tree(_tree):
		var id := str(t.get("id", ""))
		var row := Button.new()
		row.custom_minimum_size = Vector2(0, 64)
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var gate := lab.can_research(id, sim)
		var state := ""
		if not lab.active.is_empty() and str(lab.active.get("tech_id", "")) == id:
			state = "研究中"
		elif lab.get_level(id) >= lab.max_level(id):
			state = "已满级"
		elif bool(gate.get("ok", false)):
			state = "可研究"
		else:
			state = str(gate.get("reason", ""))
		row.text = "%s   %d/%d\n%s · %s" % [lab.tech_name_zh(id), lab.get_level(id), lab.max_level(id), lab.effect_text(id, lab.get_level(id)), state]
		if id == _selected:
			row.modulate = Color(1.25, 1.15, 0.85)
		row.pressed.connect(func() -> void:
			_selected = id
			_refresh())
		_list.add_child(row)


func _cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for rid in ["food", "wood", "fuel", "metal"]:
		var amount := int(cost.get(rid, 0))
		if amount > 0:
			parts.append("%s %d" % [str(DataLoader.get_resource(rid).get("name_zh", "资源")), amount])
	return "、".join(parts) if not parts.is_empty() else "无"


var _progress_label: Label


func _rebuild_detail() -> void:
	for c in _detail.get_children():
		c.queue_free()
	_progress_label = null
	var lab: ResearchLab = GameSession.research
	var sim: CitySim = GameSession.sim
	var t := lab.get_tech(_selected)
	if t.is_empty():
		_detail.add_child(_label("选择一项研究查看详情", 20, UiTheme.COLOR_TEXT_MUTED))
		return
	var level := lab.get_level(_selected)
	var max_level := lab.max_level(_selected)
	_detail.add_child(_label("%s  %d/%d" % [lab.tech_name_zh(_selected), level, max_level], 26, UiTheme.COLOR_ACCENT))
	var desc := _label(str(t.get("desc_zh", "")), 20)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(desc)
	_detail.add_child(_label("当前效果：%s" % lab.effect_text(_selected, level), 20))
	if level < max_level:
		_detail.add_child(_label("下一级：%s" % lab.effect_text(_selected, level + 1), 20))
		_detail.add_child(_label("消耗：%s" % _cost_text(lab.cost_for(_selected, level + 1)), 20))
		_detail.add_child(_label("时间：约 %.0f 秒" % lab.seconds_for(_selected, level + 1), 20))
	var req: PackedStringArray = []
	for r in t.get("requires", []):
		if typeof(r) == TYPE_DICTIONARY:
			req.append("%s %d 级" % [lab.tech_name_zh(str(r.get("id", ""))), int(r.get("level", 1))])
	var need_hall := maxi(int(t.get("hall_level", 1)), level + 1)
	req.append("研习所 %d 级" % need_hall)
	_detail.add_child(_label("条件：%s" % "、".join(req), 20, UiTheme.COLOR_TEXT_MUTED))

	_progress_label = _label("", 20, UiTheme.COLOR_ACCENT)
	_detail.add_child(_progress_label)

	var gate := lab.can_research(_selected, sim)
	var start := Button.new()
	start.custom_minimum_size = Vector2(0, 44)
	start.text = "开始研究"
	start.disabled = not bool(gate.get("ok", false))
	start.pressed.connect(func() -> void:
		GameSession.research.start_research(_selected, GameSession.sim)
		GameSession.save_game()
		_refresh())
	_detail.add_child(start)
	if not bool(gate.get("ok", false)):
		_detail.add_child(_label(str(gate.get("reason", "")), 18, Color(0.95, 0.6, 0.5)))
	if not lab.active.is_empty():
		var cancel := Button.new()
		cancel.text = "取消当前研究"
		cancel.pressed.connect(func() -> void:
			GameSession.research.cancel_research(GameSession.sim)
			GameSession.save_game()
			_refresh())
		_detail.add_child(cancel)
	_refresh_detail_progress()


func _refresh_detail_progress() -> void:
	if _progress_label == null or not is_instance_valid(_progress_label):
		return
	var lab: ResearchLab = GameSession.research
	if lab == null:
		return
	if lab.active.is_empty():
		_progress_label.text = ""
	else:
		_progress_label.text = "研究中：%s %d 级 · 剩余 %.0f 秒" % [
			lab.tech_name_zh(str(lab.active.get("tech_id", ""))),
			int(lab.active.get("to_level", 1)),
			float(lab.active.get("remaining", 0.0)),
		]


var _last_active_key := ""


func _refresh_status() -> void:
	var lab: ResearchLab = GameSession.research
	var sim: CitySim = GameSession.sim
	if lab == null or sim == null:
		return
	var bonus_speed := lab.bonus("research_speed")
	_status.text = "累计研究 %d 级 · 研究速度 +%d%% · 同一时间只能进行一项研究" % [lab.total_levels(), int(round(bonus_speed * 100.0))]
	if lab.hall_level(sim) < 1:
		_status.text = "研习所尚未建造。暖核 2 级后，在城市里点击研习所地块建造。"
	var key := str(lab.active.get("tech_id", "")) + ":" + str(lab.active.get("to_level", "")) + ":" + str(lab.total_levels())
	if key != _last_active_key:
		_last_active_key = key
		_rebuild_list()
		_rebuild_detail()
