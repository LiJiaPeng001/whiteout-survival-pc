extends Control
## Phase 3 hero screen with three tabs: heroes (details and development),
## recruitment, and exploration (formation, auto battle, idle rewards).

const CITY_SCENE := "res://scenes/city.tscn"

var tab: String = "heroes"
var selected_hero: String = ""
var selected_slot: int = -1

var _title: Label
var _wallet: Label
var _tab_buttons: Dictionary = {}
var _pages: Dictionary = {}
var _status: Label

# Heroes tab
var _hero_list: VBoxContainer
var _detail_box: VBoxContainer
var _level_button: Button
var _star_button: Button

# Recruit tab
var _recruit_info: Label
var _recruit_button: Button
var _recruit_result: VBoxContainer
var _recruit_history: Label
var _history: PackedStringArray = []

# Exploration tab
var _slot_buttons: Array[Button] = []
var _pick_box: HBoxContainer
var _stage_label: Label
var _stage_info: Label
var _start_button: Button
var _battle_field: Control
var _battle_log: Label
var _result_label: Label
var _idle_label: Label
var _sweep_button: Button
var _claim_button: Button

var battle: ExplorationBattle = null
var _battle_stage: int = 0
var _battle_applied: bool = false
var _result_hold: float = 0.0


func _ready() -> void:
	theme = UiTheme.get_theme()
	tab = GameSession.hero_tab
	_build_ui()
	var heroes := GameSession.heroes
	if heroes != null:
		heroes.changed.connect(_refresh)
		heroes.log_message.connect(_on_log)
		if selected_hero.is_empty():
			var ids := heroes.owned_ids()
			if not ids.is_empty():
				selected_hero = str(ids[0])
	_show_tab(tab)
	_refresh()


func _process(delta: float) -> void:
	_refresh_wallet()
	if tab == "exploration":
		_refresh_idle()
	if battle != null and not battle.finished:
		var speed := float(GameSession.heroes.cfg.get("battle", {}).get("playback_speed", 2.0))
		battle.advance(delta * speed)
		_battle_field.queue_redraw()
		_refresh_battle_log()
	if battle != null and battle.finished and not _battle_applied:
		_on_battle_finished()
		_refresh_battle_log()


func _unhandled_input(event: InputEvent) -> void:
	if DesktopShell.is_settings_open():
		return
	if event.is_action_pressed("ui_cancel"):
		_back_to_city()


func _back_to_city() -> void:
	GameSession.save_game()
	get_tree().change_scene_to_file(CITY_SCENE)


# ---------------------------------------------------------------- building

func _panel() -> PanelContainer:
	return PanelContainer.new()


func _label(text: String, size: int = 20, color: Color = UiTheme.COLOR_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, min_size: Vector2 = Vector2(120, 40)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	return b


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color("0f1b2d")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 20
	root.offset_top = 16
	root.offset_right = -20
	root.offset_bottom = -16
	root.add_theme_constant_override("separation", 12)
	add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root.add_child(header)
	_title = _label("英雄", 30, UiTheme.COLOR_ACCENT)
	header.add_child(_title)
	for t in [["heroes", "英雄"], ["recruit", "招募"], ["exploration", "探险"]]:
		var b := _button(str(t[1]), Vector2(110, 42))
		var key := str(t[0])
		b.pressed.connect(func() -> void: _show_tab(key))
		header.add_child(b)
		_tab_buttons[key] = b
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_wallet = _label("", 20)
	_wallet.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_wallet)
	var back := _button("返回城市", Vector2(130, 42))
	back.pressed.connect(_back_to_city)
	header.add_child(back)

	var body := Control.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	_pages["heroes"] = _build_heroes_page()
	_pages["recruit"] = _build_recruit_page()
	_pages["exploration"] = _build_exploration_page()
	for key in _pages:
		var page: Control = _pages[key]
		body.add_child(page)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_status = _label("", 18, UiTheme.COLOR_TEXT_MUTED)
	root.add_child(_status)


func _build_heroes_page() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var left := _panel()
	left.custom_minimum_size = Vector2(520, 0)
	row.add_child(left)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_hero_list = VBoxContainer.new()
	_hero_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_hero_list)

	var right := _panel()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	_detail_box = VBoxContainer.new()
	_detail_box.add_theme_constant_override("separation", 10)
	right.add_child(_detail_box)
	return row


func _build_recruit_page() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var left := _panel()
	left.custom_minimum_size = Vector2(560, 0)
	row.add_child(left)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	left.add_child(col)
	col.add_child(_label("英雄招募", 28, UiTheme.COLOR_ACCENT))
	_recruit_info = _label("", 20)
	_recruit_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_recruit_info)
	_recruit_button = _button("招募一次", Vector2(220, 56))
	_recruit_button.pressed.connect(_on_recruit)
	col.add_child(_recruit_button)
	col.add_child(_label("招募记录", 20, UiTheme.COLOR_TEXT_MUTED))
	_recruit_history = _label("", 18)
	col.add_child(_recruit_history)

	var right := _panel()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	_recruit_result = VBoxContainer.new()
	_recruit_result.add_theme_constant_override("separation", 12)
	right.add_child(_recruit_result)
	_recruit_result.add_child(_label("招募结果会显示在这里", 22, UiTheme.COLOR_TEXT_MUTED))
	return row


func _build_exploration_page() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)

	var left := _panel()
	left.custom_minimum_size = Vector2(470, 0)
	row.add_child(left)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	left.add_child(col)
	col.add_child(_label("探险编队", 26, UiTheme.COLOR_ACCENT))
	col.add_child(_label("上方为前排（最多 2 人），下方为后排（最多 3 人）。先点位置，再点英雄。", 16, UiTheme.COLOR_TEXT_MUTED))
	col.add_child(_label("前排", 18))
	var front := HBoxContainer.new()
	front.add_theme_constant_override("separation", 10)
	front.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(front)
	col.add_child(_label("后排", 18))
	var back := HBoxContainer.new()
	back.add_theme_constant_override("separation", 10)
	back.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(back)
	for slot in HeroRoster.SLOT_COUNT:
		var b := _button("", Vector2(136, 84))
		b.pressed.connect(_on_slot_pressed.bind(slot))
		_slot_buttons.append(b)
		if HeroRoster.FRONT_SLOTS.has(slot):
			front.add_child(b)
		else:
			back.add_child(b)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 10)
	col.add_child(tools)
	var auto := _button("自动编队", Vector2(130, 40))
	auto.pressed.connect(func() -> void:
		GameSession.heroes.auto_formation()
		selected_slot = -1)
	tools.add_child(auto)
	var clear := _button("清空选中位置", Vector2(160, 40))
	clear.pressed.connect(func() -> void:
		if selected_slot >= 0:
			GameSession.heroes.clear_slot(selected_slot))
	tools.add_child(clear)
	col.add_child(_label("可选英雄", 18))
	var pick_scroll := ScrollContainer.new()
	pick_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pick_scroll.custom_minimum_size = Vector2(0, 80)
	col.add_child(pick_scroll)
	_pick_box = HBoxContainer.new()
	_pick_box.add_theme_constant_override("separation", 8)
	pick_scroll.add_child(_pick_box)

	var idle_panel := VBoxContainer.new()
	idle_panel.add_theme_constant_override("separation", 6)
	col.add_child(idle_panel)
	idle_panel.add_child(_label("挂机奖励", 22, UiTheme.COLOR_ACCENT))
	_idle_label = _label("", 17)
	idle_panel.add_child(_idle_label)
	_claim_button = _button("领取挂机奖励", Vector2(180, 44))
	_claim_button.pressed.connect(_on_claim_idle)
	idle_panel.add_child(_claim_button)

	var right := _panel()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var rcol := VBoxContainer.new()
	rcol.add_theme_constant_override("separation", 8)
	right.add_child(rcol)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	rcol.add_child(top)
	_stage_label = _label("", 26, UiTheme.COLOR_ACCENT)
	top.add_child(_stage_label)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	_start_button = _button("开始战斗", Vector2(150, 44))
	_start_button.pressed.connect(_on_start_battle)
	top.add_child(_start_button)
	_sweep_button = _button("扫荡", Vector2(110, 44))
	_sweep_button.tooltip_text = "扫荡已通关最高关，获得部分奖励，每日有次数上限"
	_sweep_button.pressed.connect(_on_sweep)
	top.add_child(_sweep_button)
	_stage_info = _label("", 17, UiTheme.COLOR_TEXT_MUTED)
	rcol.add_child(_stage_info)
	_battle_field = Control.new()
	_battle_field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_battle_field.custom_minimum_size = Vector2(0, 380)
	_battle_field.draw.connect(_draw_battle)
	rcol.add_child(_battle_field)
	_result_label = _label("", 22)
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rcol.add_child(_result_label)
	_battle_log = _label("", 16, UiTheme.COLOR_TEXT_MUTED)
	_battle_log.custom_minimum_size = Vector2(0, 110)
	rcol.add_child(_battle_log)
	return row


# ---------------------------------------------------------------- tabs

func _show_tab(key: String) -> void:
	tab = key
	GameSession.hero_tab = key
	for k in _pages:
		(_pages[k] as Control).visible = k == key
		var b: Button = _tab_buttons[k]
		b.modulate = Color(1, 1, 1) if k == key else Color(0.7, 0.75, 0.82)
	_title.text = {"heroes": "英雄", "recruit": "招募", "exploration": "探险"}.get(key, "英雄")
	_refresh()


func _on_log(text: String) -> void:
	_status.text = text


# ---------------------------------------------------------------- refresh

func _refresh() -> void:
	var heroes := GameSession.heroes
	if heroes == null:
		return
	_refresh_wallet()
	_refresh_hero_list()
	_refresh_detail()
	_refresh_recruit()
	_refresh_formation()
	_refresh_stage()
	_refresh_idle()
	_battle_field.queue_redraw()


func _refresh_wallet() -> void:
	var heroes := GameSession.heroes
	if heroes == null:
		return
	_wallet.text = "招募券 %d    英雄经验 %d    已通过 %d/%d 关" % [heroes.tickets, int(heroes.hero_xp), heroes.highest_cleared, heroes.stage_count()]


func _stars_text(stars: int, max_stars: int) -> String:
	return "★".repeat(stars) + "☆".repeat(maxi(0, max_stars - stars))


func _refresh_hero_list() -> void:
	var heroes := GameSession.heroes
	for c in _hero_list.get_children():
		c.queue_free()
	_hero_list.add_child(_label("已拥有 %d / %d" % [heroes.owned.size(), heroes.defs.size()], 18, UiTheme.COLOR_TEXT_MUTED))
	for def in heroes.defs:
		var hid := str(def.get("id", ""))
		var owned := heroes.is_owned(hid)
		var b := _button("", Vector2(0, 64))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var cls := heroes.class_name_zh(str(def.get("troop_class", "")))
		var rar := heroes.rarity_name_zh(str(def.get("rarity", "")))
		if owned:
			b.text = "  %s · %s    %s / %s    等级 %d    %s    战力 %d" % [def.get("title_zh", ""), def.get("name_zh", ""), cls, rar, heroes.get_level(hid), _stars_text(heroes.get_stars(hid), heroes.max_stars()), heroes.power_of(hid)]
		else:
			b.text = "  %s · %s    %s / %s    未拥有    碎片 %d" % [def.get("title_zh", ""), def.get("name_zh", ""), cls, rar, heroes.get_shards(hid)]
			b.modulate = Color(0.62, 0.66, 0.72)
		if hid == selected_hero:
			b.modulate = Color(1.0, 0.9, 0.65) if owned else Color(0.85, 0.78, 0.6)
		b.pressed.connect(func() -> void:
			selected_hero = hid
			_refresh())
		_hero_list.add_child(b)


func _refresh_detail() -> void:
	var heroes := GameSession.heroes
	for c in _detail_box.get_children():
		c.queue_free()
	if selected_hero.is_empty() or not heroes.has_def(selected_hero):
		_detail_box.add_child(_label("选择一名英雄查看详情", 22, UiTheme.COLOR_TEXT_MUTED))
		return
	var def := heroes.get_def(selected_hero)
	var owned := heroes.is_owned(selected_hero)
	var rarity := str(def.get("rarity", ""))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	_detail_box.add_child(head)
	var portrait := _Portrait.new()
	portrait.custom_minimum_size = Vector2(150, 180)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	portrait.letter = str(def.get("name_zh", "?")).substr(0, 1)
	portrait.fill = heroes.class_color(str(def.get("troop_class", "")))
	portrait.border = heroes.rarity_color(rarity)
	head.add_child(portrait)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 6)
	head.add_child(info)
	info.add_child(_label("%s · %s" % [def.get("title_zh", ""), def.get("name_zh", "")], 32, heroes.rarity_color(rarity)))
	info.add_child(_label("兵种：%s    稀有度：%s" % [heroes.class_name_zh(str(def.get("troop_class", ""))), heroes.rarity_name_zh(rarity)], 20))
	info.add_child(_label("擅长站位：%s" % ("前排" if str(def.get("preferred_row", "")) == "front" else "后排"), 20))
	var level := heroes.get_level(selected_hero) if owned else 1
	var stars := heroes.get_stars(selected_hero) if owned else 1
	if owned:
		info.add_child(_label("等级 %d / %d（当前星级上限 %d）" % [level, heroes.max_level(), heroes.level_cap_for_stars(stars)], 20))
		info.add_child(_label("星级 %s" % _stars_text(stars, heroes.max_stars()), 22, UiTheme.COLOR_ACCENT))
		info.add_child(_label("战力 %d" % heroes.power_of(selected_hero), 20))
	else:
		info.add_child(_label("尚未拥有，可通过招募获得", 20, UiTheme.COLOR_TEXT_MUTED))

	var stats := heroes.stats_for(selected_hero, level, stars)
	_detail_box.add_child(_label("属性", 22, UiTheme.COLOR_ACCENT))
	_detail_box.add_child(_label("生命 %d      攻击 %d      防御 %d" % [int(round(stats.hp)), int(round(stats.attack)), int(round(stats.defense))], 20))

	_detail_box.add_child(_label("探险技能", 22, UiTheme.COLOR_ACCENT))
	var smult := heroes.skill_multiplier(selected_hero) if owned else 1.0
	for sk in def.get("skills", []):
		_detail_box.add_child(_label("「%s」  %s（当前 %d%%）  冷却 %.0f 秒" % [sk.get("name_zh", ""), sk.get("desc_zh", ""), int(round(float(sk.get("power", 1.0)) * smult * 100.0)), float(sk.get("cooldown", 0.0))], 19))

	_detail_box.add_child(_label("碎片 %d" % heroes.get_shards(selected_hero), 20))
	if not owned:
		return
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 14)
	_detail_box.add_child(actions)
	_level_button = _button("升级（英雄经验 %d）" % heroes.level_up_cost(selected_hero), Vector2(260, 48))
	var lg := heroes.can_level_up(selected_hero)
	_level_button.disabled = not bool(lg.ok)
	_level_button.pressed.connect(func() -> void:
		GameSession.heroes.level_up(selected_hero)
		GameSession.save_game())
	actions.add_child(_level_button)
	var sc := heroes.star_up_cost(selected_hero)
	_star_button = _button("升星（碎片 %d）" % sc if sc >= 0 else "已满星", Vector2(220, 48))
	var sg := heroes.can_star_up(selected_hero)
	_star_button.disabled = not bool(sg.ok)
	_star_button.pressed.connect(func() -> void:
		GameSession.heroes.star_up(selected_hero)
		GameSession.save_game())
	actions.add_child(_star_button)
	var hints: PackedStringArray = []
	if not bool(lg.ok):
		hints.append("升级：" + str(lg.reason))
	if not bool(sg.ok):
		hints.append("升星：" + str(sg.reason))
	if not hints.is_empty():
		_detail_box.add_child(_label("    ".join(hints), 17, UiTheme.COLOR_TEXT_MUTED))
	_detail_box.add_child(_label("装备", 22, UiTheme.COLOR_ACCENT))
	var gear_box := VBoxContainer.new()
	gear_box.add_theme_constant_override("separation", 6)
	_detail_box.add_child(gear_box)
	var gear_cfg: Dictionary = heroes.cfg.get("gear", {}) if typeof(heroes.cfg.get("gear", {})) == TYPE_DICTIONARY else {}
	for slot in gear_cfg.get("slots", []):
		if typeof(slot) != TYPE_DICTIONARY:
			continue
		var sid := str(slot.get("id", ""))
		var lv := heroes.get_gear_level(selected_hero, sid)
		var max_lv := int(gear_cfg.get("max_level", 10))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		gear_box.add_child(row)
		var lab := _label("%s Lv%d/%d（%s +%.0f%%/级）" % [str(slot.get("name_zh", sid)), lv, max_lv, {"attack": "攻击", "defense": "防御", "hp": "生命"}.get(str(slot.get("stat", "")), str(slot.get("stat", ""))), float(slot.get("bonus_per_level", 0.04)) * 100.0], 18)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		var cost := heroes.gear_upgrade_cost(selected_hero, sid)
		var cost_parts: PackedStringArray = []
		for rid in ["food", "wood", "metal"]:
			var amt := float(cost.get(rid, 0))
			if amt > 0.0:
				cost_parts.append("%s %.0f" % [str(DataLoader.get_resource(rid).get("name_zh", rid)), amt])
		var gb := _button("强化" if lv < max_lv else "满级", Vector2(120, 40))
		var gate := heroes.can_upgrade_gear(selected_hero, sid, GameSession.resources)
		gb.disabled = lv >= max_lv or not bool(gate.get("ok", false))
		gb.tooltip_text = " / ".join(cost_parts) if not cost_parts.is_empty() else str(gate.get("reason", ""))
		var slot_capture := sid
		gb.pressed.connect(func() -> void:
			if GameSession.heroes.upgrade_gear(selected_hero, slot_capture, GameSession.resources):
				if GameSession.sim != null:
					GameSession.sim.changed.emit()
				GameSession.save_game()
				_refresh()
		)
		row.add_child(gb)
	_detail_box.add_child(_label("英雄经验来自探险通关和挂机奖励；碎片来自重复招募；装备消耗资源强化。", 16, UiTheme.COLOR_TEXT_MUTED))


func _refresh_recruit() -> void:
	var heroes := GameSession.heroes
	var rec: Dictionary = heroes.cfg.get("recruitment", {})
	var weights: Dictionary = rec.get("weights", {})
	var total := 0.0
	for r in weights:
		total += float(weights[r])
	var lines: PackedStringArray = []
	lines.append("每次招募消耗 %d 张招募券，随机获得一名英雄。" % heroes.recruit_cost())
	lines.append("已拥有的英雄会转化为该英雄的碎片，用于升星。")
	lines.append("")
	lines.append("出现概率：")
	for r in ["rare", "epic", "legendary"]:
		if weights.has(r):
			lines.append("  %s  %.0f%%" % [heroes.rarity_name_zh(r), float(weights[r]) / maxf(1.0, total) * 100.0])
	lines.append("")
	lines.append("当前招募券：%d" % heroes.tickets)
	lines.append("招募券可从探险通关和挂机奖励中获得。")
	_recruit_info.text = "\n".join(lines)
	_recruit_button.disabled = not heroes.can_recruit()
	_recruit_history.text = "\n".join(_history)


func _on_recruit() -> void:
	var heroes := GameSession.heroes
	var result := heroes.recruit()
	if not bool(result.get("ok", false)):
		return
	var hid := str(result.hero_id)
	var def := heroes.get_def(hid)
	for c in _recruit_result.get_children():
		c.queue_free()
	var portrait := _Portrait.new()
	portrait.custom_minimum_size = Vector2(200, 240)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	portrait.letter = str(def.get("name_zh", "?")).substr(0, 1)
	portrait.fill = heroes.class_color(str(def.get("troop_class", "")))
	portrait.border = heroes.rarity_color(str(result.rarity))
	_recruit_result.add_child(portrait)
	var is_new := bool(result.is_new)
	_recruit_result.add_child(_label("新英雄！" if is_new else "重复英雄", 24, UiTheme.COLOR_ACCENT if is_new else UiTheme.COLOR_TEXT_MUTED))
	_recruit_result.add_child(_label("%s · %s" % [def.get("title_zh", ""), def.get("name_zh", "")], 32, heroes.rarity_color(str(result.rarity))))
	_recruit_result.add_child(_label("%s / %s" % [heroes.class_name_zh(str(def.get("troop_class", ""))), heroes.rarity_name_zh(str(result.rarity))], 20))
	if not is_new:
		_recruit_result.add_child(_label("转化为碎片 ×%d（当前 %d）" % [int(result.shards), heroes.get_shards(hid)], 20))
	var line := "%s · %s%s" % [def.get("name_zh", ""), heroes.rarity_name_zh(str(result.rarity)), "" if is_new else "（碎片 ×%d）" % int(result.shards)]
	_history.insert(0, line)
	if _history.size() > 6:
		_history.remove_at(_history.size() - 1)
	selected_hero = hid
	GameSession.save_game()
	_refresh()


# ---------------------------------------------------------------- exploration

func _refresh_formation() -> void:
	var heroes := GameSession.heroes
	var world: MarchSystem = GameSession.world
	for slot in HeroRoster.SLOT_COUNT:
		var hid := str(heroes.formation[slot])
		var b := _slot_buttons[slot]
		if hid == "":
			b.text = "空位"
		else:
			var occ := world != null and world.is_hero_occupied(hid)
			var suffix := " · 出征中" if occ else ""
			b.text = "%s\n%s Lv%d%s" % [heroes.hero_name(hid), heroes.class_name_zh(str(heroes.get_def(hid).get("troop_class", ""))), heroes.get_level(hid), suffix]
		b.modulate = Color(1.0, 0.88, 0.55) if slot == selected_slot else Color.WHITE
	for c in _pick_box.get_children():
		c.queue_free()
	for hid_v in heroes.owned_ids():
		var hid := str(hid_v)
		var b := _button("", Vector2(110, 64))
		var placed := heroes.slot_of(hid) >= 0
		var occupied := world != null and world.is_hero_occupied(hid)
		var mark := "出征中" if occupied else ("已上阵" if placed else "未上阵")
		b.text = "%s\n%s" % [heroes.hero_name(hid), mark]
		if occupied:
			b.modulate = Color(0.55, 0.55, 0.6)
			b.disabled = true
		else:
			b.modulate = Color(0.75, 0.85, 1.0) if placed else Color.WHITE
			b.disabled = false
			b.pressed.connect(_on_pick_hero.bind(hid))
		_pick_box.add_child(b)


func _on_slot_pressed(slot: int) -> void:
	selected_slot = -1 if selected_slot == slot else slot
	_refresh_formation()


func _on_pick_hero(hero_id: String) -> void:
	var heroes := GameSession.heroes
	if selected_slot < 0:
		_status.text = "请先点击一个编队位置"
		return
	heroes.set_slot(selected_slot, hero_id)
	selected_slot = -1
	GameSession.save_game()


func _refresh_stage() -> void:
	var heroes := GameSession.heroes
	if heroes.all_stages_cleared():
		_stage_label.text = "探险已全部通关"
	else:
		_stage_label.text = "探险 第 %d 关" % heroes.next_stage()
	var stage := heroes.next_stage()
	var reward := heroes.stage_reward(stage)
	var parts: PackedStringArray = ["英雄经验 %d" % int(reward.hero_xp), "食物 %d" % int(reward.food)]
	if int(reward.tickets) > 0:
		parts.append("招募券 %d" % int(reward.tickets))
	_stage_info.text = "已通过 %d 关    敌方战力约 %d    我方编队战力 %d    通关奖励：%s" % [heroes.highest_cleared, heroes.stage_enemy_power(stage), heroes.formation_power(), " / ".join(parts)]
	var busy := battle != null and not battle.finished
	_start_button.disabled = busy or heroes.all_stages_cleared() or heroes.formation_count() == 0
	var sweep_gate := heroes.can_sweep()
	if _sweep_button != null:
		_sweep_button.disabled = busy or not bool(sweep_gate.get("ok", false))
		_sweep_button.text = "扫荡(%d)" % heroes.sweep_remaining()
	for b in _slot_buttons:
		b.disabled = busy


func _on_start_battle() -> void:
	var heroes := GameSession.heroes
	if battle != null and not battle.finished:
		return
	var b := heroes.create_battle()
	if b == null:
		_status.text = "无法开始战斗：请先编队"
		return
	battle = b
	_battle_stage = b.stage
	_battle_applied = false
	_result_label.text = ""
	_refresh_stage()
	_battle_field.queue_redraw()


func _on_battle_finished() -> void:
	if _battle_applied:
		return
	_battle_applied = true
	var heroes := GameSession.heroes
	if battle.victory:
		var reward := heroes.apply_battle_result(_battle_stage, true)
		if not reward.is_empty():
			GameSession.grant_city_reward(reward)
		var parts: PackedStringArray = ["英雄经验 %d" % int(reward.get("hero_xp", 0)), "食物 %d" % int(reward.get("food", 0))]
		if int(reward.get("tickets", 0)) > 0:
			parts.append("招募券 %d" % int(reward.get("tickets", 0)))
		_result_label.text = "第 %d 关胜利！获得 %s" % [_battle_stage, " / ".join(parts)]
		_result_label.add_theme_color_override("font_color", Color(0.6, 0.95, 0.6))
	else:
		_result_label.text = "第 %d 关失败，提升英雄等级或调整站位后再试" % _battle_stage
		_result_label.add_theme_color_override("font_color", Color(0.95, 0.5, 0.45))
	GameSession.save_game()
	_refresh()


func _refresh_battle_log() -> void:
	if battle == null:
		return
	var lines: PackedStringArray = []
	var start := maxi(0, battle.events.size() - 5)
	for i in range(start, battle.events.size()):
		lines.append(str(battle.events[i].text))
	_battle_log.text = "\n".join(lines)


func _draw_battle() -> void:
	var size := _battle_field.size
	_battle_field.draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.18, 0.28, 1.0))
	var font := get_theme_default_font()
	# Ground lanes.
	_battle_field.draw_line(Vector2(size.x * 0.5, 10), Vector2(size.x * 0.5, size.y - 10), Color(1, 1, 1, 0.08), 2.0)
	_battle_field.draw_string(font, Vector2(16, 26), "我方", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.7, 0.85, 1.0))
	_battle_field.draw_string(font, Vector2(size.x - 60, 26), "敌方", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.7, 0.65))
	var heroes := GameSession.heroes
	if battle == null:
		# Preview formation and next-stage enemies.
		if heroes == null:
			return
		_draw_preview(font, size)
		return
	_battle_field.draw_string(font, Vector2(size.x * 0.5 - 50, 26), "%.1f 秒" % battle.time, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UiTheme.COLOR_TEXT_MUTED)
	for side in ["ally", "enemy"]:
		for row in ["back", "front"]:
			var list := battle.units_on(side, row)
			for i in list.size():
				_draw_unit(font, size, list[i], i, list.size())


func _draw_preview(font: Font, size: Vector2) -> void:
	var heroes := GameSession.heroes
	for slot in HeroRoster.SLOT_COUNT:
		var hid := str(heroes.formation[slot])
		if hid == "":
			continue
		var def := heroes.get_def(hid)
		var row := HeroRoster.slot_row(slot)
		var idx := slot if row == "front" else slot - 2
		var count := 2 if row == "front" else 3
		var fake := {"side": "ally", "row": row, "name": heroes.hero_name(hid), "troop_class": str(def.get("troop_class", "")), "hp": 1.0, "max_hp": 1.0, "alive": true, "shield": 0.0, "flash": 0.0}
		_draw_unit(font, size, fake, idx, count, true)
	if not heroes.all_stages_cleared():
		var enemies := heroes.stage_enemies(heroes.next_stage())
		var fronts: Array = enemies.filter(func(e: Dictionary) -> bool: return str(e.row) == "front")
		var backs: Array = enemies.filter(func(e: Dictionary) -> bool: return str(e.row) == "back")
		for i in fronts.size():
			var e: Dictionary = fronts[i]
			e["side"] = "enemy"
			e["alive"] = true
			e["max_hp"] = e.hp
			_draw_unit(font, size, e, i, fronts.size(), true)
		for i in backs.size():
			var e: Dictionary = backs[i]
			e["side"] = "enemy"
			e["alive"] = true
			e["max_hp"] = e.hp
			_draw_unit(font, size, e, i, backs.size(), true)
	_battle_field.draw_string(font, Vector2(size.x * 0.5 - 70, size.y - 16), "点击「开始战斗」自动战斗", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiTheme.COLOR_TEXT_MUTED)


func _draw_unit(font: Font, size: Vector2, u: Dictionary, index: int, count: int, preview: bool = false) -> void:
	var heroes := GameSession.heroes
	var w := 92.0
	var h := 76.0
	var ally := str(u.side) == "ally"
	var front := str(u.row) == "front"
	# Ally front row is closer to the center line; enemy front row too.
	var x: float
	if ally:
		x = size.x * (0.36 if front else 0.18)
	else:
		x = size.x * (0.64 if front else 0.82)
	x -= w * 0.5
	var spacing := h + 26.0
	var total := spacing * float(count)
	var y := (size.y - total) * 0.5 + spacing * float(index) + 10.0
	var rect := Rect2(Vector2(x, y), Vector2(w, h))
	var alive := bool(u.get("alive", true))
	var fill := heroes.class_color(str(u.get("troop_class", ""))) if heroes != null else Color.GRAY
	if not ally:
		fill = fill.darkened(0.25).lerp(Color(0.6, 0.2, 0.2), 0.35)
	if not alive:
		fill = Color(0.25, 0.27, 0.3)
	if float(u.get("flash", 0.0)) > 0.0:
		fill = fill.lerp(Color.WHITE, 0.5)
	_battle_field.draw_rect(rect, fill)
	_battle_field.draw_rect(rect, Color(0.05, 0.08, 0.12), false, 2.0)
	var name := str(u.get("name", ""))
	_battle_field.draw_string(font, Vector2(x, y + 30), name, HORIZONTAL_ALIGNMENT_CENTER, w, 17, Color.WHITE if alive else Color(0.6, 0.6, 0.6))
	_battle_field.draw_string(font, Vector2(x, y + 52), "前排" if front else "后排", HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color(1, 1, 1, 0.75))
	if preview:
		return
	var bar := Rect2(Vector2(x, y + h + 4), Vector2(w, 8))
	_battle_field.draw_rect(bar, Color(0.1, 0.1, 0.12))
	var ratio := clampf(float(u.hp) / maxf(1.0, float(u.max_hp)), 0.0, 1.0)
	_battle_field.draw_rect(Rect2(bar.position, Vector2(w * ratio, 8)), Color(0.4, 0.85, 0.45) if ally else Color(0.9, 0.4, 0.35))
	if float(u.get("shield", 0.0)) > 0.0:
		_battle_field.draw_rect(Rect2(bar.position + Vector2(0, -3), Vector2(w * clampf(float(u.shield) / maxf(1.0, float(u.max_hp)), 0.0, 1.0), 3)), Color(0.6, 0.85, 1.0))


func _refresh_idle() -> void:
	var heroes := GameSession.heroes
	if heroes == null or _idle_label == null:
		return
	if heroes.highest_cleared <= 0:
		_idle_label.text = "通过第 1 关后开始累积挂机奖励。"
		_claim_button.disabled = true
		return
	var p := heroes.idle_pending()
	var secs := int(heroes.idle_seconds)
	var cap := int(heroes.idle_cap())
	_idle_label.text = "已累积 %d 小时 %02d 分（上限 %d 小时）%s\n英雄经验 %d · 食物 %d · 木材 %d · 招募券 %d" % [
		secs / 3600, (secs % 3600) / 60, cap / 3600, "（已满）" if secs >= cap else "",
		int(p.hero_xp), int(p.food), int(p.wood), int(p.tickets)]
	_claim_button.disabled = not heroes.can_claim_idle() or (battle != null and not battle.finished)



func _on_sweep() -> void:
	if battle != null and not battle.finished:
		return
	var reward := GameSession.claim_sweep_rewards()
	if reward.is_empty():
		var gate := GameSession.heroes.can_sweep()
		_status.text = str(gate.get("reason", "无法扫荡"))
		return
	var parts: PackedStringArray = ["英雄经验 %d" % int(reward.get("hero_xp", 0)), "食物 %d" % int(reward.get("food", 0))]
	if int(reward.get("tickets", 0)) > 0:
		parts.append("招募券 %d" % int(reward.get("tickets", 0)))
	_status.text = "扫荡第 %d 关：%s" % [int(reward.get("stage", 0)), " / ".join(parts)]
	_result_label.text = _status.text
	_result_label.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0))
	_refresh()

func _on_claim_idle() -> void:
	var reward := GameSession.claim_idle_rewards()
	if reward.is_empty():
		_status.text = "暂时没有可领取的挂机奖励（至少累积 1 分钟）"
		return
	_status.text = "领取挂机奖励：英雄经验 %d · 食物 %d · 木材 %d · 招募券 %d" % [int(reward.hero_xp), int(reward.food), int(reward.wood), int(reward.tickets)]
	_refresh()


class _Portrait extends Control:
	var letter: String = "?"
	var fill: Color = Color.GRAY
	var border: Color = Color.WHITE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), fill.darkened(0.35))
		draw_rect(Rect2(Vector2.ZERO, size), border, false, 5.0)
		var font := get_theme_default_font()
		var fs := int(size.y * 0.5)
		draw_string(font, Vector2(0, size.y * 0.5 + fs * 0.36), letter, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color.WHITE)
