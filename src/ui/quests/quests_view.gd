extends Control
## Quest screen: chapter, daily, growth goals and frost-beacon intel.

var _tab: String = "chapter"
var _tab_buttons: Dictionary = {}
var _header: Label
var _summary: Label
var _list: VBoxContainer
var _footer: HBoxContainer
var _signature := ""


func _ready() -> void:
	theme = UiTheme.get_theme()
	var requested := GameSession.quest_tab
	if requested in ["chapter", "daily", "growth", "intel", "attendance"]:
		_tab = requested
	_build_ui()
	_refresh()


func _process(_delta: float) -> void:
	var sig := _compute_signature()
	if sig != _signature:
		_refresh()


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
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	var title := _label("任务", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var back := Button.new()
	back.text = "返回城市"
	back.custom_minimum_size = Vector2(120, 40)
	back.pressed.connect(func() -> void: GameSession.return_to_city())
	top.add_child(back)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	root.add_child(tabs)
	for entry in [["chapter", "章节任务"], ["daily", "每日任务"], ["growth", "成长目标"], ["intel", "霜灯情报"], ["attendance", "每日签到"]]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(150, 40)
		var key := str(entry[0])
		b.pressed.connect(func() -> void:
			_tab = key
			_refresh())
		tabs.add_child(b)
		_tab_buttons[key] = b
		b.set_meta("label", str(entry[1]))

	_header = _label("", 24, UiTheme.COLOR_ACCENT)
	root.add_child(_header)
	_summary = _label("", 19, UiTheme.COLOR_TEXT_MUTED)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_summary)

	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)

	_footer = HBoxContainer.new()
	_footer.add_theme_constant_override("separation", 12)
	root.add_child(_footer)


func _compute_signature() -> String:
	var q: QuestBoard = GameSession.quests
	if q == null:
		return ""
	var parts: PackedStringArray = [_tab, str(q.chapter_index), str(q.daily_day), str(GameClock.get_day())]
	var ch := q.current_chapter()
	for item in ch.get("quests", []):
		parts.append(str(q.progress_of(item)))
	for item in q.daily_quests():
		parts.append(str(q.progress_of(item, true)))
	for item in q.growth_goals():
		parts.append(str(q.progress_of(item)))
	parts.append(str(q.chapter_claimed.size()))
	parts.append(str(q.daily_claimed.size()))
	parts.append(str(q.growth_claimed.size()))
	parts.append(str(q.daily_all_claimed))
	var beacon = GameSession.beacon
	if beacon != null:
		parts.append(str(beacon.day))
		parts.append(str(beacon.counters))
		parts.append(str(beacon.claimed))
		for m in beacon.active:
			parts.append(str(m.get("id", "")))
	var attendance = GameSession.attendance
	if attendance != null:
		parts.append(attendance.last_claim_date)
		parts.append(str(attendance.streak_day))
		parts.append(attendance.today_key())
	return "|".join(parts)


func _refresh() -> void:
	_signature = _compute_signature()
	var q: QuestBoard = GameSession.quests
	if q == null:
		return
	for key in _tab_buttons:
		var b: Button = _tab_buttons[key]
		b.text = str(b.get_meta("label"))
		b.modulate = Color(1.2, 1.1, 0.8) if key == _tab else Color.WHITE
	for c in _list.get_children():
		c.queue_free()
	for c in _footer.get_children():
		c.queue_free()
	match _tab:
		"daily":
			_fill_daily(q)
		"growth":
			_fill_growth(q)
		"intel":
			_fill_intel()
		"attendance":
			_fill_attendance()
		_:
			_fill_chapter(q)


func _quest_row(title: String, desc: String, progress: int, target: int, reward: String, state: String, on_claim: Callable) -> void:
	var row := PanelContainer.new()
	_list.add_child(row)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	row.add_child(h)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	h.add_child(col)
	col.add_child(_label("%s   %d/%d" % [title, mini(progress, target), target], 21))
	var d := _label(desc, 18, UiTheme.COLOR_TEXT_MUTED)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(d)
	col.add_child(_label("奖励：%s" % reward, 18, UiTheme.COLOR_ACCENT))
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(120, 44)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	match state:
		"claimed":
			btn.text = "已领取"
			btn.disabled = true
		"claim":
			btn.text = "领取"
			btn.pressed.connect(on_claim)
		_:
			btn.text = "进行中"
			btn.disabled = true
	h.add_child(btn)


func _after_claim() -> void:
	GameSession.save_game()
	_refresh()


func _fill_chapter(q: QuestBoard) -> void:
	var chapters := q.chapters()
	if q.all_chapters_done():
		_header.text = "全部章节已完成"
		_summary.text = "章节任务都完成了。继续完成每日任务和成长目标，发展营地。"
		return
	var ch := q.current_chapter()
	_header.text = "%s（%d/%d）" % [str(ch.get("title_zh", "")), q.chapter_index + 1, chapters.size()]
	_summary.text = "%s 短期目标看本章任务，中期目标看成长目标。" % str(ch.get("summary_zh", ""))
	for item in ch.get("quests", []):
		var id := str(item.get("id", ""))
		var state := "progress"
		if q.chapter_quest_claimed(id):
			state = "claimed"
		elif q.is_complete(item):
			state = "claim"
		_quest_row(
			str(item.get("title_zh", "")),
			str(item.get("desc_zh", "")),
			q.progress_of(item),
			int(item.get("target", 1)),
			q.reward_text(item.get("reward", {})),
			state,
			func() -> void:
				q.claim_chapter_quest(id)
				_after_claim()
		)
	var claim := Button.new()
	claim.custom_minimum_size = Vector2(220, 44)
	claim.text = "领取章节奖励"
	claim.disabled = not q.chapter_all_claimed()
	claim.pressed.connect(func() -> void:
		q.claim_chapter_reward()
		_after_claim())
	_footer.add_child(claim)
	_footer.add_child(_label("章节奖励：%s%s" % [q.reward_text(ch.get("reward", {})), "" if q.chapter_all_claimed() else "（领取本章全部任务奖励后解锁）"], 19, UiTheme.COLOR_TEXT_MUTED))


func _fill_daily(q: QuestBoard) -> void:
	_header.text = "每日任务 · 第 %d 天" % GameClock.get_day()
	_summary.text = "每个游戏日刷新一次（一天约 8 分钟）。已领取 %d/%d。" % [q.daily_all_claimed_count(), q.daily_quests().size()]
	for item in q.daily_quests():
		var id := str(item.get("id", ""))
		var state := "progress"
		if bool(q.daily_claimed.get(id, false)):
			state = "claimed"
		elif q.is_complete(item, true):
			state = "claim"
		_quest_row(
			str(item.get("title_zh", "")),
			str(item.get("desc_zh", "")),
			q.progress_of(item, true),
			int(item.get("target", 1)),
			q.reward_text(item.get("reward", {})),
			state,
			func() -> void:
				q.claim_daily(id)
				_after_claim()
		)
	var claim := Button.new()
	claim.custom_minimum_size = Vector2(220, 44)
	claim.text = "已领取全部完成奖励" if q.daily_all_claimed else "领取全部完成奖励"
	claim.disabled = not q.can_claim_daily_all()
	claim.pressed.connect(func() -> void:
		q.claim_daily_all()
		_after_claim())
	_footer.add_child(claim)
	_footer.add_child(_label("全部完成奖励：%s" % q.reward_text(q.cfg.get("daily_all_reward", {})), 19, UiTheme.COLOR_TEXT_MUTED))


func _fill_growth(q: QuestBoard) -> void:
	_header.text = "成长目标"
	var done := 0
	for item in q.growth_goals():
		if bool(q.growth_claimed.get(str(item.get("id", "")), false)):
			done += 1
	_summary.text = "长期目标，完成后可领取奖励。已领取 %d/%d。" % [done, q.growth_goals().size()]
	for item in q.growth_goals():
		var id := str(item.get("id", ""))
		var state := "progress"
		if bool(q.growth_claimed.get(id, false)):
			state = "claimed"
		elif q.is_complete(item):
			state = "claim"
		_quest_row(
			str(item.get("title_zh", "")),
			str(item.get("desc_zh", "")),
			q.progress_of(item),
			int(item.get("target", 1)),
			q.reward_text(item.get("reward", {})),
			state,
			func() -> void:
				q.claim_growth(id)
				_after_claim()
		)

func _reward_text(reward: Variant) -> String:
	if typeof(reward) != TYPE_DICTIONARY:
		return ""
	var parts: PackedStringArray = []
	var names := {"food": "食物", "wood": "木材", "fuel": "燃料", "metal": "金属", "hero_xp": "英雄经验", "tickets": "招募券"}
	for rid in ["food", "wood", "fuel", "metal", "hero_xp", "tickets"]:
		var amount := int(reward.get(rid, 0))
		if amount > 0:
			parts.append("%s %d" % [names.get(rid, rid), amount])
	return "、".join(parts)


func _fill_intel() -> void:
	var beacon = GameSession.beacon
	var sim = GameSession.sim
	if beacon == null or sim == null:
		_header.text = "霜灯情报"
		_summary.text = "情报系统未就绪"
		return
	var hearth := sim.get_hearth_level()
	if not beacon.is_unlocked(hearth):
		_header.text = "霜灯情报（未解锁）"
		_summary.text = "暖核达到 %d 级后，每日会刷新 3 条单人情报任务。" % int(beacon.cfg.get("unlock_hearth_level", 2))
		return
	_header.text = "霜灯情报 · 第 %d 天" % GameClock.get_day()
	var claimed_n := 0
	for m in beacon.active:
		if beacon.is_claimed(str(m.get("id", ""))):
			claimed_n += 1
	_summary.text = "每日刷新的单人情报。已领取 %d/%d。完成采集、打怪、探险、训练等行动会推进进度。" % [claimed_n, beacon.active.size()]
	for m in beacon.active:
		var id := str(m.get("id", ""))
		var state := "progress"
		if beacon.is_claimed(id):
			state = "claimed"
		elif beacon.is_complete(m):
			state = "claim"
		_quest_row(
			str(m.get("name_zh", "")),
			str(m.get("desc_zh", "")),
			beacon.progress_of(m),
			int(m.get("target", 1)),
			_reward_text(m.get("reward", {})),
			state,
			func() -> void:
				beacon.claim(id)
				_after_claim()
		)

func _fill_attendance() -> void:
	var att = GameSession.attendance
	if att == null:
		_header.text = "每日签到"
		_summary.text = "签到系统未就绪"
		return
	var day := att.next_streak_day()
	_header.text = "每日签到"
	if att.claimed_today():
		_summary.text = "今日已领取第 %d 天奖励。明天再来可继续连签。" % att.streak_day
	else:
		_summary.text = "今日可领取第 %d 天奖励。中断连签会从第 1 天重新开始。" % day
	for item in att.cfg.get("rewards", []):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d := int(item.get("day", 0))
		var state := "progress"
		if att.claimed_today() and d == att.streak_day:
			state = "claimed"
		elif (not att.claimed_today()) and d == day:
			state = "claim"
		elif d < day or (att.claimed_today() and d < att.streak_day):
			state = "claimed"
		_quest_row(
			"第 %d 天" % d,
			"连续签到第 %d 天可领" % d,
			1 if state == "claimed" or state == "claim" else 0,
			1,
			_reward_text(item),
			state,
			func() -> void:
				GameSession.claim_attendance()
				_after_claim()
		)

