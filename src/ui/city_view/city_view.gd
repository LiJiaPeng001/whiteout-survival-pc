extends Control
## Phase 2 city screen: 2D top-down map, resources, survivors, hearth and upgrades.

@onready var day_label: Label = %DayLabel
@onready var weather_label: Label = %WeatherLabel
@onready var temp_label: Label = %TempLabel
@onready var pause_button: Button = %PauseButton
@onready var speed_button: Button = %SpeedButton
@onready var resource_bar: HBoxContainer = %ResourceBar
@onready var survivor_label: Label = %SurvivorLabel
@onready var log_label: Label = %LogLabel
@onready var save_status: Label = %SaveStatus
@onready var detail_panel: PanelContainer = %DetailPanel
@onready var detail_title: Label = %DetailTitle
@onready var detail_body: Label = %DetailBody
@onready var upgrade_button: Button = %UpgradeButton
@onready var hearth_on_button: Button = %HearthOnButton
@onready var hearth_power_button: Button = %HearthPowerButton
@onready var assign_box: VBoxContainer = %AssignBox
@onready var recruit_button: Button = %RecruitButton
@onready var city_map: Control = %CityMap
@onready var blizzard_overlay: ColorRect = %BlizzardOverlay
@onready var night_overlay: ColorRect = %NightOverlay

const EVENT_LOG_VISIBLE := 6
var _event_log: GridContainer
var _event_entries: Array[Label] = []
var _fallback_log := ""
@onready var sky: ColorRect = %Sky

var _resource_labels: Dictionary = {}
var _selected_uid: String = ""
var _sim_connected: bool = false
var _quest_tracker: PanelContainer
var _quest_tracker_box: VBoxContainer
var _research_button: Button
var _tracker_signature := ""
var _detail_signature := ""
var _guide: TutorialPanel
var _auto_assign_button: Button
var _attendance_button: Button
var _guide_layer: CanvasLayer
var _detail_tween: Tween
var _detail_open := false


func _ready() -> void:
	theme = UiTheme.get_theme()
	_build_resource_bar()
	_setup_event_log()
	pause_button.pressed.connect(func() -> void: GameClock.toggle_pause())
	speed_button.pressed.connect(func() -> void: GameClock.cycle_speed())
	%SaveButton.pressed.connect(_on_save)
	%MenuButton.pressed.connect(func() -> void: GameSession.return_to_menu())
	%CloseDetailButton.pressed.connect(_hide_detail)
	upgrade_button.pressed.connect(_on_upgrade)
	hearth_on_button.pressed.connect(_on_toggle_hearth)
	hearth_power_button.pressed.connect(_on_toggle_power)
	recruit_button.pressed.connect(_on_recruit)
	GameClock.pause_changed.connect(func(_p: bool) -> void: _refresh_clock())
	GameClock.speed_changed.connect(func(_s: float) -> void: _refresh_clock())
	if city_map.has_signal("building_selected"):
		city_map.building_selected.connect(_on_building_selected)
	detail_panel.visible = false
	_sync_map_margins()
	_add_hero_buttons()
	_setup_quest_tracker()
	_setup_research_button()
	_setup_tooltips()
	_setup_guide()
	_setup_auto_assign()
	_setup_attendance()
	_layout_top_bar()
	_connect_sim()
	_refresh_all()
	if not GameSession.pending_notice.is_empty():
		save_status.text = GameSession.pending_notice
		GameSession.pending_notice = ""


func _process(_delta: float) -> void:
	_refresh_clock()
	_refresh_resources()
	_refresh_survivor_strip()
	_refresh_weather_visuals()
	if city_map.has_method("refresh") and GameSession.sim != null:
		city_map.refresh(GameSession.sim)
	if detail_panel.visible and not _selected_uid.is_empty():
		var signature := _compute_detail_signature(_selected_uid)
		if signature != _detail_signature:
			_populate_detail(_selected_uid)
	_refresh_quest_tracker()
	_refresh_quest_button()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or DesktopShell.is_settings_open():
		return
	# Handled here rather than in _unhandled_input so Tab and Space are not
	# swallowed by UI focus navigation or a focused button.
	if key.keycode == KEY_SPACE:
		GameClock.toggle_pause()
	elif key.keycode == KEY_TAB:
		GameClock.cycle_speed()
	elif key.keycode == KEY_ESCAPE:
		if _guide != null and _guide.visible:
			_close_guide()
		elif detail_panel.visible:
			_hide_detail()
		else:
			GameSession.return_to_menu()
	elif key.keycode == KEY_HOME:
		if city_map.has_method("reset_view"):
			city_map.reset_view()
	elif key.keycode == KEY_EQUAL or key.keycode == KEY_KP_ADD:
		city_map.zoom_center(1.12)
	elif key.keycode == KEY_MINUS or key.keycode == KEY_KP_SUBTRACT:
		city_map.zoom_center(1.0 / 1.12)
	else:
		match key.keycode:
			KEY_H:
				GameSession.open_heroes("heroes")
			KEY_G:
				GameSession.open_heroes("recruit")
			KEY_E:
				GameSession.open_heroes("exploration")
			KEY_T:
				GameSession.open_troops()
			KEY_W:
				GameSession.open_world_map()
			KEY_R:
				GameSession.open_research()
			KEY_Q:
				GameSession.open_quests("chapter")
			_:
				return
	# Opening another screen frees this scene, so the viewport may be gone.
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()


func _setup_tooltips() -> void:
	pause_button.tooltip_text = "暂停 / 继续（空格）"
	speed_button.tooltip_text = "切换速度（Tab）"
	%SaveButton.tooltip_text = "保存游戏（F5 或 Cmd/Ctrl+S）"
	%MenuButton.tooltip_text = "返回主菜单（Esc）"
	var tips := {
		"heroes": "英雄（H）", "recruit": "招募（G）", "exploration": "探险（E）",
		"troops": "部队（T）", "world": "世界地图（W）", "research": "研习（R）", "quests": "任务（Q）",
	}
	var row := pause_button.get_parent()
	for child in row.get_children():
		if child is Button and str(child.name).begins_with("Open_"):
			var key := str(child.name).trim_prefix("Open_")
			if tips.has(key):
				(child as Button).tooltip_text = str(tips[key])
	for b in row.get_children():
		if b is Button:
			(b as Control).focus_mode = Control.FOCUS_NONE


func _setup_guide() -> void:
	var row := pause_button.get_parent()
	var help := Button.new()
	help.name = "GuideButton"
	help.text = "引导"
	help.tooltip_text = "新手引导（F1）"
	help.custom_minimum_size = Vector2(64, 36)
	help.focus_mode = Control.FOCUS_NONE
	help.pressed.connect(_open_guide)
	row.add_child(help)
	row.move_child(help, %SaveButton.get_index())
	var settings := Button.new()
	settings.name = "SettingsButton"
	settings.text = "设置"
	settings.tooltip_text = "设置（F2）"
	settings.custom_minimum_size = Vector2(64, 36)
	settings.focus_mode = Control.FOCUS_NONE
	settings.pressed.connect(func() -> void: DesktopShell.open_settings())
	row.add_child(settings)
	row.move_child(settings, %SaveButton.get_index())

	_guide_layer = CanvasLayer.new()
	_guide_layer.layer = 20
	add_child(_guide_layer)
	_guide = TutorialPanel.new()
	_guide.name = "TutorialPanel"
	_guide_layer.add_child(_guide)
	_guide.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_guide.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_guide.offset_left = 28
	_guide.offset_bottom = -130
	_guide.offset_top = -130
	_guide.finished.connect(_close_guide)
	_guide.step_changed.connect(_on_guide_step)
	_guide.visible = false
	if not GameSession.guide_requested.is_connected(_open_guide):
		GameSession.guide_requested.connect(_open_guide)
	if GameSession.guide_pending:
		GameSession.guide_pending = false
		_open_guide()
	elif not bool(GameSession.tutorial.get("done", false)):
		_guide.show_step(int(GameSession.tutorial.get("step", 0)))
		_guide.visible = true


func _open_guide() -> void:
	if _guide == null:
		return
	var start := 0 if bool(GameSession.tutorial.get("done", false)) else int(GameSession.tutorial.get("step", 0))
	_guide.show_step(start)
	_guide.visible = true


func _close_guide() -> void:
	if _guide == null:
		return
	_guide.visible = false
	GameSession.tutorial = {"done": true, "step": _guide.step}
	GameSession.save_game()


func _on_guide_step(step: int) -> void:
	if not bool(GameSession.tutorial.get("done", false)):
		GameSession.tutorial["step"] = step
	var uid := _guide.focus_building()
	if not uid.is_empty() and city_map.has_method("focus_building"):
		city_map.focus_building(uid)
		_on_building_selected(uid)


func _compute_detail_signature(uid: String) -> String:
	var sim: CitySim = GameSession.sim
	if sim == null:
		return ""
	var parts: PackedStringArray = [uid, str(sim.hearth_on), str(sim.hearth_max_power)]
	var b := sim.get_building(uid)
	parts.append(str(b.get("level", 0)))
	parts.append(str(b.get("built", false)))
	parts.append("%.0f" % sim.get_upgrade_remaining_seconds(uid))
	var gate := sim.can_upgrade(uid)
	parts.append(str(gate.get("ok", false)))
	parts.append(str(gate.get("reason", "")))
	for rid in ["food", "wood", "fuel", "metal"]:
		parts.append("%.0f" % float(sim.resources.get(rid, 0.0)))
	for s in sim.survivors:
		parts.append("%s:%s:%s" % [str(s.get("uid", "")), str(s.get("state", "")), str(s.get("assigned_building", ""))])
	return "|".join(parts)


func _connect_sim() -> void:
	var sim: CitySim = GameSession.sim
	if sim == null:
		return
	if not _sim_connected:
		sim.changed.connect(_refresh_all)
		sim.log_message.connect(_on_log)
		_sim_connected = true
	if city_map.has_method("bind_sim"):
		city_map.bind_sim(sim)
	if not GameSession.loaded_from_save:
		_on_log("新的营地")
	else:
		_on_log("已读取上次存档")


func _refresh_all() -> void:
	_refresh_clock()
	_refresh_resources()
	_refresh_survivor_strip()
	_refresh_weather_visuals()
	if GameSession.sim != null:
		_refresh_log()



func _layout_top_bar() -> void:
	# Keep day/time readable by moving action buttons onto their own row.
	# ResourceBar stays resource-only so counts and storage stay trustworthy.
	day_label.custom_minimum_size = Vector2(250, 0)
	day_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	day_label.clip_text = false
	var top_bar := get_node_or_null("TopBar") as Control
	var top_column := get_node_or_null("TopBar/TopMargin/TopColumn") as VBoxContainer
	var clock_row := get_node_or_null("TopBar/TopMargin/TopColumn/ClockRow") as HBoxContainer
	if top_column == null or clock_row == null:
		return
	if top_bar != null:
		top_bar.offset_bottom = 150.0
	var action_row := top_column.get_node_or_null("ActionRow") as HBoxContainer
	if action_row == null:
		action_row = HBoxContainer.new()
		action_row.name = "ActionRow"
		action_row.add_theme_constant_override("separation", 10)
		top_column.add_child(action_row)
		# Place actions between the clock row and the resource strip.
		top_column.move_child(action_row, clock_row.get_index() + 1)
	var move_names := [
		"Open_heroes", "Open_recruit", "Open_exploration", "Open_troops",
		"Open_world", "Open_research", "Open_quests",
		"GuideButton", "SettingsButton", "AttendanceButton", "AutoAssignButton",
	]
	var spacer := action_row.get_node_or_null("ActionSpacer") as Control
	if spacer == null:
		spacer = Control.new()
		spacer.name = "ActionSpacer"
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action_row.add_child(spacer)
	for child_name in move_names:
		var node := clock_row.get_node_or_null(child_name)
		if node == null:
			node = action_row.get_node_or_null(child_name)
		if node == null:
			continue
		if node.get_parent() != action_row:
			node.get_parent().remove_child(node)
			action_row.add_child(node)
	# Keep the spacer first so actions sit on the right.
	action_row.move_child(spacer, 0)
	if _quest_tracker != null:
		_quest_tracker.offset_top = 166.0


func _refresh_clock() -> void:
	day_label.text = "第 %d 天  %s" % [GameClock.get_day(), GameClock.get_time_text()]
	pause_button.text = "继续" if GameClock.paused else "暂停"
	speed_button.text = "速度 ×%d" % int(GameClock.speed)
	var sim: CitySim = GameSession.sim
	if sim == null:
		return
	weather_label.text = sim.get_weather_label()
	temp_label.text = "热量盈余 %s" % sim.get_temperature_label()
	var cold := sim.temperature < -2.0
	temp_label.add_theme_color_override("font_color", Color(0.95, 0.45, 0.4) if cold else Color(0.75, 0.88, 1.0))


func _build_resource_bar() -> void:
	for child in resource_bar.get_children():
		child.queue_free()
	_resource_labels.clear()
	for def in DataLoader.resources:
		var id := str(def["id"])
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		var name_label := Label.new()
		name_label.text = str(def.get("name_zh", id))
		name_label.add_theme_color_override("font_color", Color(str(def.get("color", "#e8eef6"))))
		name_label.add_theme_font_size_override("font_size", 13)
		var value_label := Label.new()
		value_label.add_theme_font_size_override("font_size", 16)
		box.add_child(name_label)
		box.add_child(value_label)
		resource_bar.add_child(box)
		_resource_labels[id] = value_label


func _refresh_resources() -> void:
	var sim: CitySim = GameSession.sim
	if sim == null:
		return
	for id in _resource_labels:
		var amount := float(sim.resources.get(id, 0.0))
		var cap := sim.get_storage_cap(id)
		var rate := float(sim.resource_rates.get(id, 0.0))
		var rate_text := ""
		if absf(rate) >= 0.01:
			rate_text = "  %+0.1f/s" % rate
		(_resource_labels[id] as Label).text = "%s/%s%s" % [_format_amount(amount), _format_amount(cap), rate_text]



func _setup_attendance() -> void:
	_attendance_button = Button.new()
	_attendance_button.name = "AttendanceButton"
	_attendance_button.text = "签到"
	_attendance_button.custom_minimum_size = Vector2(90, 36)
	_attendance_button.tooltip_text = "每日签到领取奖励，连续登录奖励更好"
	_attendance_button.pressed.connect(func() -> void:
		GameSession.open_quests("attendance")
	)
	var clock_row := get_node_or_null("TopBar/TopMargin/TopColumn/ClockRow")
	if clock_row != null:
		clock_row.add_child(_attendance_button)
	else:
		add_child(_attendance_button)


func _setup_auto_assign() -> void:
	_auto_assign_button = Button.new()
	_auto_assign_button.name = "AutoAssignButton"
	_auto_assign_button.text = "一键派工"
	_auto_assign_button.custom_minimum_size = Vector2(110, 36)
	_auto_assign_button.tooltip_text = "把空闲幸存者派到缺人的生产建筑（优先燃料和食物）"
	_auto_assign_button.pressed.connect(func() -> void:
		if GameSession.sim == null:
			return
		GameSession.sim.auto_assign_workers()
		GameSession.save_game()
		_refresh_all()
	)
	var clock_row := get_node_or_null("TopBar/TopMargin/TopColumn/ClockRow")
	if clock_row != null:
		clock_row.add_child(_auto_assign_button)
	else:
		add_child(_auto_assign_button)

func _refresh_survivor_strip() -> void:
	var sim: CitySim = GameSession.sim
	if sim == null:
		return
	if _attendance_button != null and GameSession.attendance != null:
		var att = GameSession.attendance
		if att.claimed_today():
			_attendance_button.text = "已签"
		else:
			_attendance_button.text = "签到"
	survivor_label.text = "幸存者 %d/%d · 工作 %d · 空闲 %d · 生病 %d · %s（产量 ×%.0f%%）" % [
		sim.survivors.size(),
		sim.get_beds(),
		sim.count_survivors("working"),
		sim.count_survivors("idle"),
		sim.count_survivors("sick"),
		sim.get_morale_label(),
		sim.morale_production_mult() * 100.0,
	]


func _refresh_weather_visuals() -> void:
	var sim: CitySim = GameSession.sim
	if sim == null:
		return
	var night := sim.is_night()
	var blizzard := sim.blizzard_remaining > 0.0
	night_overlay.visible = night
	blizzard_overlay.visible = blizzard
	if night:
		sky.color = Color(0.08, 0.11, 0.22, 1)
	elif blizzard:
		sky.color = Color(0.30, 0.48, 0.64, 1)
	else:
		sky.color = Color(0.55, 0.68, 0.82, 1)
	if blizzard:
		if night:
			blizzard_overlay.color = Color(0.10, 0.38, 0.60, 0.22)
		else:
			blizzard_overlay.color = Color(0.12, 0.40, 0.64, 0.55)


func _on_building_selected(uid: String) -> void:
	_selected_uid = uid
	_detail_signature = ""
	var already_open := _detail_open and detail_panel.visible
	# Park the panel off-screen before showing it so the slide-in does not flash.
	if not already_open:
		detail_panel.modulate.a = 0.0
		detail_panel.offset_left = 24.0
		detail_panel.offset_right = 364.0
	detail_panel.visible = true
	_detail_open = true
	_sync_map_margins()
	if city_map.has_method("set_selected"):
		city_map.set_selected(uid)
	_populate_detail(uid)
	if not already_open:
		_animate_detail(true)


func _hide_detail() -> void:
	_selected_uid = ""
	_detail_open = false
	if city_map.has_method("set_selected"):
		city_map.set_selected("")
	_animate_detail(false)



func _animate_detail(opening: bool) -> void:
	if detail_panel == null:
		return
	if _detail_tween != null and _detail_tween.is_valid():
		_detail_tween.kill()
	var shown_left := -340.0
	var shown_right := 0.0
	var hidden_left := 24.0
	var hidden_right := 364.0
	_detail_tween = create_tween()
	_detail_tween.set_trans(Tween.TRANS_CUBIC)
	_detail_tween.set_ease(Tween.EASE_OUT if opening else Tween.EASE_IN)
	if opening:
		detail_panel.visible = true
		detail_panel.modulate.a = 0.0
		detail_panel.offset_left = hidden_left
		detail_panel.offset_right = hidden_right
		_detail_tween.set_parallel(true)
		_detail_tween.tween_property(detail_panel, "modulate:a", 1.0, 0.22)
		_detail_tween.tween_property(detail_panel, "offset_left", shown_left, 0.28)
		_detail_tween.tween_property(detail_panel, "offset_right", shown_right, 0.28)
	else:
		_detail_tween.set_parallel(true)
		_detail_tween.tween_property(detail_panel, "modulate:a", 0.0, 0.18)
		_detail_tween.tween_property(detail_panel, "offset_left", hidden_left, 0.22)
		_detail_tween.tween_property(detail_panel, "offset_right", hidden_right, 0.22)
		_detail_tween.set_parallel(false)
		_detail_tween.tween_callback(_finish_detail_close)


func _finish_detail_close() -> void:
	if _detail_open or detail_panel == null:
		return
	detail_panel.visible = false
	detail_panel.modulate.a = 1.0
	detail_panel.offset_left = -340.0
	detail_panel.offset_right = 0.0
	_sync_map_margins()


func _sync_map_margins() -> void:
	if city_map == null:
		return
	# Keep the town full-width unless the detail panel is open.
	city_map.offset_right = -360.0 if detail_panel.visible else -16.0


func _populate_detail(uid: String) -> void:
	var sim: CitySim = GameSession.sim
	if sim == null:
		return
	_detail_signature = _compute_detail_signature(uid)
	var b := sim.get_building(uid)
	var def := sim.get_building_def(str(b.get("id", uid)))
	var name_zh := str(def.get("name_zh", uid))
	var built := bool(b.get("built", false))
	var level := int(b.get("level", 1))
	detail_title.text = name_zh if not built else "%s  Lv%d" % [name_zh, level]
	var lines: PackedStringArray = []
	if not built:
		lines.append("尚未建造")
		lines.append("解锁要求：暖核 %d 级" % int(def.get("unlock_core_level", 1)))
	else:
		if uid == "hearth":
			lines.append("状态：%s" % ("开启" if sim.hearth_on else "关闭"))
			lines.append("供热 %.0f / 需求 %.0f" % [sim.heat_output(), sim.heat_demand()])
			lines.append("燃料消耗 %.2f/秒" % sim.fuel_burn_rate())
			var hearth_bonus := sim.hearth_production_bonus()
			if hearth_bonus > 0.0:
				lines.append("暖核加成：食物、木材产量 +%.0f%%" % (hearth_bonus * 100.0))
		var produces := str(def.get("produces", ""))
		if produces != "":
			lines.append("产出：%s" % str(DataLoader.get_resource(produces).get("name_zh", produces)))
			lines.append("工位 %d/%d" % [sim.count_assigned(uid), sim.get_worker_slots(b)])
		if uid == "bunkhouse":
			lines.append("床位 %d（已住 %d）" % [sim.get_beds(), sim.survivors.size()])
		if uid == "infirmary_hut":
			lines.append("病床 %d · 生病 %d" % [sim.get_clinic_beds(), sim.count_survivors("sick")])
		if uid == "kitchen":
			lines.append("改善食物效率，降低消耗")
			lines.append("也影响幸存者士气")
		if uid == "storehouse":
			lines.append("提升全部资源的仓储上限")
			lines.append("当前额外仓储约 %.0f" % (float(DataLoader.get_building("storehouse").get("storage_bonus_base", 0)) + float(DataLoader.get_building("storehouse").get("storage_bonus_per_level", 0)) * float(maxi(0, level - 1))))
			lines.append("士气会随温度、床位、炊房和存粮变化，影响产量")
		if uid == "study_hall":
			if GameSession.research != null:
				var lab: ResearchLab = GameSession.research
				lines.append("累计研究 %d 级" % lab.total_levels())
				if not lab.active.is_empty():
					lines.append("研究中：%s %d 级 · 剩余 %.0f 秒" % [lab.tech_name_zh(str(lab.active.get("tech_id", ""))), int(lab.active.get("to_level", 1)), float(lab.active.get("remaining", 0.0))])
			lines.append("研究发展、经济、战斗三类科技")
	if not built and uid == "study_hall":
		lines.append("研习所用于研究发展、经济、战斗三类科技。")
	if float(b.get("upgrade_remaining", 0.0)) > 0.0:
		lines.append("建造剩余 %.0f 秒" % sim.get_upgrade_remaining_seconds(uid))
		lines.append("建造队列 %d/%d" % [sim.active_build_count(), sim.max_build_queues()])
	else:
		var cost := sim.get_upgrade_cost(uid)
		if cost.is_empty():
			lines.append("已达最高等级")
		else:
			var parts: PackedStringArray = []
			for rid in ["food", "wood", "fuel", "metal"]:
				var amount := float(cost.get(rid, 0.0))
				if amount > 0.0:
					parts.append("%s %d" % [str(DataLoader.get_resource(rid).get("name_zh", rid)), int(amount)])
			lines.append("下一级：%s · %.0f 秒" % [" / ".join(parts), sim.get_effective_upgrade_seconds(uid)])
			lines.append("建造队列 %d/%d%s" % [sim.active_build_count(), sim.max_build_queues(), "" if sim.max_build_queues() > 1 else "（研究「并进营造」可解锁第二队列）"])
			var gate := sim.can_upgrade(uid)
			if not bool(gate.get("ok", false)):
				lines.append(str(gate.get("reason", "")))
	detail_body.text = "\n".join(lines)

	var is_hearth := uid == "hearth" and built
	hearth_on_button.visible = is_hearth
	hearth_power_button.visible = is_hearth
	if is_hearth:
		hearth_on_button.text = "关闭暖核" if sim.hearth_on else "开启暖核"
		hearth_power_button.text = "关闭最大功率" if sim.hearth_max_power else "开启最大功率"
		hearth_power_button.disabled = not sim.hearth_on

	var gate2 := sim.can_upgrade(uid)
	upgrade_button.visible = true
	upgrade_button.disabled = not bool(gate2.get("ok", false))
	upgrade_button.text = "建造" if not built else "升级"

	if _research_button != null:
		_research_button.visible = uid == "study_hall" and built

	_rebuild_assign_box(uid)


func _rebuild_assign_box(uid: String) -> void:
	for child in assign_box.get_children():
		child.queue_free()
	var sim: CitySim = GameSession.sim
	if sim == null:
		return
	var b := sim.get_building(uid)
	var slots := sim.get_worker_slots(b)
	if slots <= 0 or not bool(b.get("built", false)):
		recruit_button.visible = uid == "bunkhouse"
		return
	recruit_button.visible = false
	var heading := Label.new()
	heading.text = "分配幸存者"
	heading.add_theme_color_override("font_color", UiTheme.COLOR_TEXT_MUTED)
	assign_box.add_child(heading)
	for s in sim.survivors:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var label := Label.new()
		var state := str(s.get("state", ""))
		var assigned := str(s.get("assigned_building", ""))
		label.text = "%s（%s）" % [str(s.get("name", "")), _state_zh(state)]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		if state == "sick":
			var sick := Label.new()
			sick.text = "治疗中"
			row.add_child(sick)
		elif assigned == uid:
			var unassign := Button.new()
			unassign.text = "撤下"
			var suid := str(s.get("uid", ""))
			unassign.pressed.connect(func() -> void: sim.unassign_worker(suid))
			row.add_child(unassign)
		elif state != "sick":
			var assign := Button.new()
			assign.text = "派来"
			assign.disabled = sim.count_assigned(uid) >= slots
			var suid2 := str(s.get("uid", ""))
			assign.pressed.connect(func() -> void: sim.assign_worker(suid2, uid))
			row.add_child(assign)
		assign_box.add_child(row)


func _state_zh(state: String) -> String:
	match state:
		"working":
			return "工作"
		"sick":
			return "生病"
		_:
			return "空闲"


func _on_upgrade() -> void:
	if _selected_uid.is_empty() or GameSession.sim == null:
		return
	GameSession.sim.start_upgrade(_selected_uid)
	GameSession.save_game()


func _on_toggle_hearth() -> void:
	if GameSession.sim == null:
		return
	GameSession.sim.set_hearth_on(not GameSession.sim.hearth_on)


func _on_toggle_power() -> void:
	if GameSession.sim == null:
		return
	GameSession.sim.set_hearth_max_power(not GameSession.sim.hearth_max_power)


func _on_recruit() -> void:
	if GameSession.sim == null:
		return
	GameSession.sim.recruit_survivor()


func _on_save() -> void:
	var ok := GameSession.save_game()
	save_status.text = "已保存" if ok else "保存失败"


func _on_log(text: String) -> void:
	_fallback_log = text
	_refresh_log()


func _setup_event_log() -> void:
	log_label.visible = false
	survivor_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	save_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_event_log = GridContainer.new()
	_event_log.name = "EventLogGrid"
	_event_log.columns = 3
	_event_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_event_log.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_event_log.clip_contents = true
	_event_log.add_theme_constant_override("h_separation", 20)
	_event_log.add_theme_constant_override("v_separation", 4)
	var row := log_label.get_parent()
	row.add_child(_event_log)
	row.move_child(_event_log, log_label.get_index() + 1)
	for i in EVENT_LOG_VISIBLE:
		var entry := Label.new()
		entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.custom_minimum_size = Vector2(0, 30)
		entry.autowrap_mode = TextServer.AUTOWRAP_OFF
		entry.clip_text = true
		entry.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		entry.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		entry.add_theme_font_size_override("font_size", 18)
		_event_log.add_child(entry)
		_event_entries.append(entry)


func _refresh_log() -> void:
	var entries: PackedStringArray = []
	if GameSession.sim != null:
		entries = GameSession.sim.notices.duplicate()
	if entries.is_empty() and not _fallback_log.is_empty():
		entries.append(_fallback_log)
	var start := maxi(0, entries.size() - EVENT_LOG_VISIBLE)
	for i in EVENT_LOG_VISIBLE:
		var label := _event_entries[i]
		var index := start + i
		var value := str(entries[index]) if index < entries.size() else ""
		if label.text != value:
			label.text = value
			label.tooltip_text = value
		var latest := not value.is_empty() and index == entries.size() - 1
		label.add_theme_color_override("font_color", UiTheme.COLOR_ACCENT if latest else UiTheme.COLOR_TEXT)


static func _format_amount(value: float) -> String:
	if value >= 1000000.0:
		return "%.1fM" % (value / 1000000.0)
	if value >= 10000.0:
		return "%.1fK" % (value / 1000.0)
	return str(int(value))


func _setup_research_button() -> void:
	_research_button = Button.new()
	_research_button.name = "OpenResearchFromBuilding"
	_research_button.text = "打开研究"
	_research_button.custom_minimum_size = Vector2(0, 36)
	_research_button.visible = false
	_research_button.pressed.connect(func() -> void: GameSession.open_research())
	upgrade_button.get_parent().add_child(_research_button)
	upgrade_button.get_parent().move_child(_research_button, upgrade_button.get_index() + 1)


func _setup_quest_tracker() -> void:
	_quest_tracker = PanelContainer.new()
	_quest_tracker.name = "QuestTracker"
	_quest_tracker.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_quest_tracker.offset_left = 28
	_quest_tracker.offset_top = 166
	_quest_tracker.offset_right = 330
	_quest_tracker.offset_bottom = 300
	_quest_tracker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_quest_tracker)
	_quest_tracker_box = VBoxContainer.new()
	_quest_tracker_box.add_theme_constant_override("separation", 4)
	_quest_tracker.add_child(_quest_tracker_box)


func _refresh_quest_button() -> void:
	var b := get_node_or_null("TopBar/TopMargin/TopColumn/ActionRow/Open_quests") as Button
	if b == null or GameSession.quests == null:
		return
	var n := GameSession.quests.claimable_count()
	var text := "任务" if n <= 0 else "任务 · %d" % n
	if b.text != text:
		b.text = text


func _refresh_quest_tracker() -> void:
	if _quest_tracker_box == null or GameSession.quests == null:
		return
	var q: QuestBoard = GameSession.quests
	var ch := q.current_chapter()
	var lines := q.tracker_lines(3)
	var sig := str(q.chapter_index) + str(q.chapter_claimed.size()) + str(lines) + str(q.claimable_count())
	if sig == _tracker_signature:
		return
	_tracker_signature = sig
	for c in _quest_tracker_box.get_children():
		c.queue_free()
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", UiTheme.COLOR_ACCENT)
	title.text = str(ch.get("title_zh", "章节已全部完成")) if not ch.is_empty() else "章节已全部完成"
	_quest_tracker_box.add_child(title)
	if ch.is_empty():
		var done := Label.new()
		done.text = "继续每日任务和成长目标"
		done.add_theme_font_size_override("font_size", 16)
		_quest_tracker_box.add_child(done)
	elif lines.is_empty():
		var ready := Label.new()
		ready.text = "本章任务已完成，去任务页领取章节奖励"
		ready.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ready.add_theme_font_size_override("font_size", 16)
		_quest_tracker_box.add_child(ready)
	for line in lines:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 16)
		var mark := "✓ " if bool(line.get("done", false)) else "· "
		l.text = "%s%s  %d/%d" % [mark, str(line.get("title", "")), int(line.get("progress", 0)), int(line.get("target", 1))]
		if bool(line.get("done", false)):
			l.add_theme_color_override("font_color", Color(0.6, 0.9, 0.65))
		_quest_tracker_box.add_child(l)
	var open := Button.new()
	open.text = "查看任务"
	open.custom_minimum_size = Vector2(0, 32)
	open.pressed.connect(func() -> void: GameSession.open_quests("chapter"))
	_quest_tracker_box.add_child(open)


func _add_hero_buttons() -> void:
	var row := pause_button.get_parent()
	var entries := [
		["英雄", "heroes"],
		["招募", "recruit"],
		["探险", "exploration"],
		["部队", "troops"],
		["世界", "world"],
		["研习", "research"],
		["任务", "quests"],
	]
	var index := pause_button.get_index()
	for entry in entries:
		var b := Button.new()
		b.name = "Open_%s" % str(entry[1])
		b.text = str(entry[0])
		b.custom_minimum_size = Vector2(72, 36)
		var key := str(entry[1])
		if key == "troops":
			b.pressed.connect(func() -> void: GameSession.open_troops())
		elif key == "world":
			b.pressed.connect(func() -> void: GameSession.open_world_map())
		elif key == "research":
			b.pressed.connect(func() -> void: GameSession.open_research())
		elif key == "quests":
			b.name = "Open_quests"
			b.pressed.connect(func() -> void: GameSession.open_quests("chapter"))
		else:
			b.pressed.connect(func() -> void: GameSession.open_heroes(key))
		row.add_child(b)
		row.move_child(b, index)
		index += 1

