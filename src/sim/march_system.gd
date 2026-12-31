class_name MarchSystem
extends RefCounted
## Solo world-map marches: gather resources and fight beasts. No PvP or rallies.

signal changed
signal log_message(text: String)
signal battle_resolved(report: Dictionary)
## Phase 5 quest hook. kind is resource or beast.
signal march_finished(kind: String, victory: bool)

const MAP_PATH := "res://data/world_map.json"
const TROOPS_PATH := "res://data/troops.json"

var map_cfg: Dictionary = {}
var troop_cfg: Dictionary = {}
## Active marches.
var marches: Array = []
## Up to 3 hero ids preferred for expeditions.
var formation: Array = ["", "", ""]
var last_report: Dictionary = {}
var report_log: Array = []
const REPORT_LOG_MAX := 10
var _next_march_id: int = 1
## Runtime stock / respawn state keyed by node id. Persisted in the save.
var node_runtime: Dictionary = {}


func setup_new_game() -> void:
	_load()
	marches.clear()
	formation = ["", "", ""]
	last_report = {}
	report_log.clear()
	_next_march_id = 1
	node_runtime.clear()
	_ensure_all_node_runtime()
	changed.emit()


func from_dict(data: Dictionary) -> void:
	_load()
	marches.clear()
	formation = ["", "", ""]
	last_report = {}
	report_log.clear()
	_next_march_id = int(data.get("next_march_id", 1))
	var saved_formation: Variant = data.get("formation", [])
	if typeof(saved_formation) == TYPE_ARRAY:
		for i in mini(3, saved_formation.size()):
			formation[i] = str(saved_formation[i])
	var saved_marches: Variant = data.get("marches", [])
	if typeof(saved_marches) == TYPE_ARRAY:
		for item in saved_marches:
			if typeof(item) == TYPE_DICTIONARY:
				marches.append((item as Dictionary).duplicate(true))
	var report: Variant = data.get("last_report", {})
	if typeof(report) == TYPE_DICTIONARY:
		last_report = (report as Dictionary).duplicate(true)
	report_log.clear()
	var logs: Variant = data.get("report_log", [])
	if typeof(logs) == TYPE_ARRAY:
		for item in logs:
			if typeof(item) == TYPE_DICTIONARY:
				report_log.append((item as Dictionary).duplicate(true))
	node_runtime.clear()
	var saved_runtime: Variant = data.get("node_runtime", {})
	if typeof(saved_runtime) == TYPE_DICTIONARY:
		for key in saved_runtime:
			var item: Variant = saved_runtime[key]
			if typeof(item) == TYPE_DICTIONARY:
				node_runtime[str(key)] = (item as Dictionary).duplicate(true)
	_ensure_all_node_runtime()
	changed.emit()


func to_dict() -> Dictionary:
	return {
		"marches": marches.duplicate(true),
		"formation": formation.duplicate(),
		"last_report": last_report.duplicate(true),
		"report_log": report_log.duplicate(true),
		"next_march_id": _next_march_id,
		"node_runtime": node_runtime.duplicate(true),
	}


func get_nodes() -> Array:
	var nodes: Variant = map_cfg.get("nodes", [])
	return nodes if typeof(nodes) == TYPE_ARRAY else []


func get_node(node_id: String) -> Dictionary:
	for item in get_nodes():
		if typeof(item) == TYPE_DICTIONARY and str(item.get("id", "")) == node_id:
			return item
	return {}


func _ensure_all_node_runtime() -> void:
	for item in get_nodes():
		if typeof(item) != TYPE_DICTIONARY:
			continue
		_ensure_node_runtime(str(item.get("id", "")), item)


func _ensure_node_runtime(node_id: String, node: Dictionary = {}) -> Dictionary:
	if node_id.is_empty():
		return {}
	if node_runtime.has(node_id):
		return node_runtime[node_id]
	if node.is_empty():
		node = get_node(node_id)
	var kind := str(node.get("kind", "resource"))
	var state := {
		"kind": kind,
		"remaining": int(node.get("load", 0)) if kind == "resource" else 0,
		"respawn_remaining": 0.0,
		"available": true,
	}
	node_runtime[node_id] = state
	return state


func get_node_state(node_id: String) -> Dictionary:
	return _ensure_node_runtime(node_id)


func get_node_remaining(node_id: String) -> int:
	var node := get_node(node_id)
	if node.is_empty():
		return 0
	if str(node.get("kind", "")) != "resource":
		return 0
	return int(_ensure_node_runtime(node_id, node).get("remaining", 0))


func is_node_targetable(node_id: String) -> bool:
	var node := get_node(node_id)
	if node.is_empty():
		return false
	var state := _ensure_node_runtime(node_id, node)
	if float(state.get("respawn_remaining", 0.0)) > 0.0:
		return false
	if str(node.get("kind", "")) == "beast":
		return bool(state.get("available", true))
	return int(state.get("remaining", 0)) > 0


func node_status_text(node_id: String) -> String:
	var node := get_node(node_id)
	if node.is_empty():
		return "未知"
	var state := _ensure_node_runtime(node_id, node)
	var respawn := float(state.get("respawn_remaining", 0.0))
	if respawn > 0.0:
		return "恢复中（约 %.0f 秒）" % ceil(respawn)
	if str(node.get("kind", "")) == "beast":
		return "可挑战" if bool(state.get("available", true)) else "已消失"
	var remaining := int(state.get("remaining", 0))
	if remaining <= 0:
		return "已采空"
	return "剩余 %d" % remaining


func occupied_hero_ids() -> Dictionary:
	var out := {}
	for item in marches:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var heroes_list: Variant = item.get("heroes", [])
		if typeof(heroes_list) != TYPE_ARRAY:
			continue
		for hid in heroes_list:
			var id := str(hid)
			if not id.is_empty():
				out[id] = true
	return out


func is_hero_occupied(hero_id: String) -> bool:
	if hero_id.is_empty():
		return false
	return occupied_hero_ids().has(hero_id)


func _tick_node_respawns(delta: float) -> void:
	if delta <= 0.0 or node_runtime.is_empty():
		return
	var changed_any := false
	for node_id in node_runtime.keys():
		var state: Dictionary = node_runtime[node_id]
		var left := float(state.get("respawn_remaining", 0.0))
		if left <= 0.0:
			continue
		left = maxf(0.0, left - delta)
		state["respawn_remaining"] = left
		if left <= 0.0:
			var node := get_node(str(node_id))
			var kind := str(state.get("kind", node.get("kind", "resource")))
			if kind == "beast":
				state["available"] = true
			else:
				state["remaining"] = int(node.get("load", 0))
			_push_log("%s 已恢复" % str(node.get("name_zh", "资源点")))
		node_runtime[node_id] = state
		changed_any = true
	if changed_any:
		changed.emit()


func _begin_respawn(node_id: String, kind: String) -> void:
	var state := _ensure_node_runtime(node_id)
	var march_cfg: Dictionary = map_cfg.get("march", {})
	var seconds := float(march_cfg.get("beast_respawn_seconds", 900)) if kind == "beast" else float(march_cfg.get("resource_respawn_seconds", 600))
	state["respawn_remaining"] = maxf(1.0, seconds)
	if kind == "beast":
		state["available"] = false
		state["remaining"] = 0
	else:
		state["remaining"] = 0
	node_runtime[node_id] = state


func march_slots(march_hall_level: int) -> int:
	var extra := 0
	if GameSession.research != null:
		extra = int(round(GameSession.research.bonus("march_slots")))
	return maxi(1, march_hall_level) + extra


func active_march_count() -> int:
	return marches.size()


func set_formation_slot(index: int, hero_id: String) -> void:
	if index < 0 or index >= formation.size():
		return
	if not hero_id.is_empty() and is_hero_occupied(hero_id):
		_push_log("该英雄正在出征，无法编入")
		return
	# Ensure uniqueness.
	for i in formation.size():
		if i != index and str(formation[i]) == hero_id and not hero_id.is_empty():
			formation[i] = ""
	formation[index] = hero_id
	changed.emit()


func clear_formation() -> void:
	formation = ["", "", ""]
	changed.emit()


func auto_formation(heroes: HeroRoster) -> void:
	if heroes == null:
		return
	clear_formation()
	var preferred := ["infantry", "lancer", "marksman"]
	var used: Dictionary = {}
	for i in preferred.size():
		var pick := ""
		for hid in heroes.owned_ids():
			var id := str(hid)
			if used.has(id) or is_hero_occupied(id):
				continue
			var def := heroes.get_def(id)
			if str(def.get("troop_class", "")) == preferred[i]:
				pick = id
				break
		if pick.is_empty():
			for hid in heroes.owned_ids():
				var id := str(hid)
				if used.has(id) or is_hero_occupied(id):
					continue
				pick = id
				break
		if not pick.is_empty():
			formation[i] = pick
			used[pick] = true
	changed.emit()


func hero_bonuses(heroes: HeroRoster, hero_ids: Array = []) -> Dictionary:
	var bonuses := {
		"attack_mult": 0.0,
		"defense_mult": 0.0,
		"lethality_mult": 0.0,
		"gather_speed": 0.0,
		"wound_reduce": 0.0,
	}
	if heroes == null:
		return bonuses
	var source: Array = hero_ids if not hero_ids.is_empty() else formation
	for hid in source:
		var id := str(hid)
		if id.is_empty() or not heroes.is_owned(id):
			continue
		var def := heroes.get_def(id)
		var level := heroes.get_level(id)
		var stars := heroes.get_stars(id)
		var skills: Array = def.get("expedition_skills", [])
		for sk in skills:
			if typeof(sk) != TYPE_DICTIONARY:
				continue
			var power := float(sk.get("power", 0.05))
			power *= 1.0 + 0.02 * float(level - 1) + 0.05 * float(stars - 1)
			match str(sk.get("kind", "")):
				"troop_attack":
					bonuses.attack_mult += power
				"troop_defense":
					bonuses.defense_mult += power
				"troop_lethality":
					bonuses.lethality_mult += power
				"gather_speed":
					bonuses.gather_speed += power
				"wound_reduce":
					bonuses.wound_reduce += power
	# Hero gear slightly boosts expedition troops.
	for hid in source:
		var gid := str(hid)
		if gid.is_empty() or heroes == null or not heroes.is_owned(gid):
			continue
		var gcfg: Dictionary = heroes.cfg.get("gear", {}) if typeof(heroes.cfg.get("gear", {})) == TYPE_DICTIONARY else {}
		var levels := heroes.total_gear_levels(gid)
		bonuses.attack_mult += float(gcfg.get("expedition_attack_per_level", 0.005)) * float(levels)
		bonuses.defense_mult += float(gcfg.get("expedition_defense_per_level", 0.005)) * float(levels)
	if GameSession.research != null:
		bonuses.attack_mult += GameSession.research.bonus("troop_attack")
		bonuses.defense_mult += GameSession.research.bonus("troop_defense")
		bonuses.gather_speed += GameSession.research.bonus("gather_speed")
		bonuses["hp_mult"] = GameSession.research.bonus("troop_hp")
	return bonuses


func can_start_march(node_id: String, composition: Dictionary, march_hall_level: int, troops: TroopForce) -> Dictionary:
	var result := {"ok": false, "reason": ""}
	var node := get_node(node_id)
	if node.is_empty():
		result.reason = "找不到目标"
		return result
	if not is_node_targetable(node_id):
		result.reason = "目标正在恢复或已采空"
		return result
	if march_hall_level < 1:
		result.reason = "行军厅未建造"
		return result
	if active_march_count() >= march_slots(march_hall_level):
		result.reason = "行军队列已满"
		return result
	if composition.is_empty():
		result.reason = "未分配部队"
		return result
	if troops == null or not _counts_ok(composition, troops):
		result.reason = "部队不足"
		return result
	for hid in formation:
		var id := str(hid)
		if not id.is_empty() and is_hero_occupied(id):
			result.reason = "编队英雄正在出征"
			return result
	result.ok = true
	return result


func _counts_ok(composition: Dictionary, troops: TroopForce) -> bool:
	for key in composition:
		var need := int(composition[key])
		if need <= 0:
			continue
		var idx := str(key).rfind("_t")
		if idx <= 0:
			return false
		var tc := str(key).substr(0, idx)
		var tier := str(key).substr(idx + 1)
		if troops.get_ready(tc, tier) < need:
			return false
	return true


func start_march(node_id: String, composition: Dictionary, heroes: HeroRoster, troops: TroopForce, march_hall_level: int) -> bool:
	var gate := can_start_march(node_id, composition, march_hall_level, troops)
	if not bool(gate.get("ok", false)):
		_push_log(str(gate.get("reason", "无法出征")))
		return false
	var node := get_node(node_id)
	var taken := troops.take_for_march(composition)
	if taken.is_empty():
		_push_log("部队不足")
		return false
	var city: Dictionary = map_cfg.get("city", {"x": 0, "y": 0})
	var dist := Vector2(float(node.get("x", 0)), float(node.get("y", 0))).distance_to(
		Vector2(float(city.get("x", 0)), float(city.get("y", 0)))
	)
	var march_cfg: Dictionary = map_cfg.get("march", {})
	var speed := float(march_cfg.get("base_speed_tiles_per_second", 0.55))
	var travel := maxf(4.0, dist / maxf(0.1, speed))
	var kind := str(node.get("kind", "resource"))
	var heroes_snap: Array = []
	for hid in formation:
		var id := str(hid)
		if id.is_empty():
			continue
		if is_hero_occupied(id):
			_push_log("编队英雄正在出征")
			troops.return_troops(taken, {}, 0)
			return false
		heroes_snap.append(id)
	var bonuses_snap := hero_bonuses(heroes, heroes_snap)
	var march := {
		"id": "m%d" % _next_march_id,
		"node_id": node_id,
		"kind": kind,
		"phase": "outbound",
		"travel_total": travel,
		"travel_remaining": travel,
		"gather_remaining": 0.0,
		"troops": taken,
		"heroes": heroes_snap,
		"bonuses": bonuses_snap,
		"resource": str(node.get("resource", "")),
		"load": int(node.get("load", get_node_remaining(node_id))),
		"gathered": 0,
		"report_id": "",
	}
	_next_march_id += 1
	marches.append(march)
	_push_log("出征：前往%s" % str(node.get("name_zh", "未知目标")))
	changed.emit()
	return true


func tick(delta: float, troops: TroopForce, heroes: HeroRoster, city: CitySim) -> void:
	if delta <= 0.0:
		return
	_tick_node_respawns(delta)
	if marches.is_empty():
		return
	var rest_level := _building_level(city, "rest_ward")
	var i := 0
	while i < marches.size():
		var m: Dictionary = marches[i]
		var bonuses: Dictionary = m.get("bonuses", {}) if typeof(m.get("bonuses", {})) == TYPE_DICTIONARY else {}
		if bonuses.is_empty():
			bonuses = hero_bonuses(heroes, m.get("heroes", []) if typeof(m.get("heroes", [])) == TYPE_ARRAY else [])
			m["bonuses"] = bonuses
		var phase := str(m.get("phase", "outbound"))
		match phase:
			"outbound":
				m["travel_remaining"] = float(m.get("travel_remaining", 0.0)) - delta
				if float(m.travel_remaining) <= 0.0:
					m["travel_remaining"] = 0.0
					_on_arrive(m, troops, heroes, city, bonuses, rest_level)
			"gathering":
				m["gather_remaining"] = float(m.get("gather_remaining", 0.0)) - delta
				if float(m.gather_remaining) <= 0.0:
					_finish_gather(m, city, bonuses)
			"returning":
				m["travel_remaining"] = float(m.get("travel_remaining", 0.0)) - delta
				if float(m.travel_remaining) <= 0.0:
					_finish_return(m, troops, city, rest_level)
					marches.remove_at(i)
					changed.emit()
					continue
		marches[i] = m
		i += 1
	changed.emit()


func _on_arrive(m: Dictionary, troops: TroopForce, heroes: HeroRoster, city: CitySim, bonuses: Dictionary, rest_level: int) -> void:
	var node_id := str(m.get("node_id", ""))
	var node := get_node(node_id)
	var kind := str(m.get("kind", "resource"))
	if kind == "beast":
		if not is_node_targetable(node_id):
			m["pending_rewards"] = {}
			_push_log("%s 已消失，部队折返" % str(node.get("name_zh", "目标")))
			_start_return(m)
			return
		var enemy: Dictionary = node.get("troops", {}) if typeof(node.get("troops", {})) == TYPE_DICTIONARY else {}
		var report := ExpeditionBattle.resolve(
			m.get("troops", {}) if typeof(m.get("troops", {})) == TYPE_DICTIONARY else {},
			enemy.duplicate(true),
			bonuses,
			troop_cfg
		)
		report["node_id"] = str(node.get("id", ""))
		report["node_name"] = str(node.get("name_zh", ""))
		report["heroes"] = (m.get("heroes", []) as Array).duplicate()
		last_report = report
		var round_count := 0
		var rounds_raw: Variant = report.get("rounds", [])
		if typeof(rounds_raw) == TYPE_ARRAY:
			round_count = (rounds_raw as Array).size()
		elif typeof(rounds_raw) == TYPE_FLOAT or typeof(rounds_raw) == TYPE_INT:
			round_count = int(rounds_raw)
		report_log.insert(0, {
			"node_name": str(report.get("node_name", "")),
			"victory": bool(report.get("victory", false)),
			"rounds": round_count,
			"summary": str(report.get("summary", "")),
		})
		while report_log.size() > REPORT_LOG_MAX:
			report_log.remove_at(report_log.size() - 1)
		battle_resolved.emit(report)
		if bool(report.get("victory", false)):
			var rewards: Dictionary = node.get("rewards", {}) if typeof(node.get("rewards", {})) == TYPE_DICTIONARY else {}
			m["pending_rewards"] = rewards.duplicate(true)
			m["troops"] = report.get("attacker_surviving", {}).duplicate(true) if typeof(report.get("attacker_surviving", {})) == TYPE_DICTIONARY else {}
			m["pending_wounded"] = report.get("attacker_wounded", {}).duplicate(true) if typeof(report.get("attacker_wounded", {})) == TYPE_DICTIONARY else {}
			_begin_respawn(node_id, "beast")
			_push_log("战胜%s" % str(node.get("name_zh", "")))
		else:
			m["pending_rewards"] = {}
			m["troops"] = report.get("attacker_surviving", {}).duplicate(true) if typeof(report.get("attacker_surviving", {})) == TYPE_DICTIONARY else {}
			m["pending_wounded"] = report.get("attacker_wounded", {}).duplicate(true) if typeof(report.get("attacker_wounded", {})) == TYPE_DICTIONARY else {}
			_push_log("挑战%s失败" % str(node.get("name_zh", "")))
		_start_return(m)
	else:
		var state := _ensure_node_runtime(node_id, node)
		var stock := int(state.get("remaining", 0))
		var want := int(m.get("load", node.get("load", 100)))
		var claimed := mini(want, stock)
		if claimed <= 0:
			m["load"] = 0
			m["gathered"] = 0
			m["pending_rewards"] = {}
			_push_log("%s 已采空，部队折返" % str(node.get("name_zh", "资源点")))
			_start_return(m)
			return
		state["remaining"] = stock - claimed
		if int(state["remaining"]) <= 0:
			_begin_respawn(node_id, "resource")
		else:
			node_runtime[node_id] = state
		m["load"] = claimed
		var march_cfg: Dictionary = map_cfg.get("march", {})
		var gather := float(march_cfg.get("gather_seconds_base", 12)) + float(claimed) * float(march_cfg.get("gather_seconds_per_load", 0.08))
		gather /= 1.0 + float(bonuses.get("gather_speed", 0.0))
		m["gather_remaining"] = maxf(5.0, gather)
		m["phase"] = "gathering"
		_push_log("抵达%s，开始采集（%d）" % [str(node.get("name_zh", "")), claimed])


func _finish_gather(m: Dictionary, city: CitySim, bonuses: Dictionary) -> void:
	var node := get_node(str(m.get("node_id", "")))
	var resource := str(m.get("resource", node.get("resource", "wood")))
	var load := int(m.get("load", node.get("load", 100)))
	# Slight bonus from gather_speed already shortened time; flat load as reward.
	m["pending_rewards"] = {resource: load}
	m["gathered"] = load
	_push_log("采集完成：%s ×%d" % [str(DataLoader.get_resource(resource).get("name_zh", "未知资源")), load])
	_start_return(m)


func _start_return(m: Dictionary) -> void:
	var march_cfg: Dictionary = map_cfg.get("march", {})
	var travel := float(m.get("travel_total", 8.0)) / float(march_cfg.get("return_speed_mult", 1.15))
	m["phase"] = "returning"
	m["travel_remaining"] = maxf(3.0, travel)
	m["gather_remaining"] = 0.0


func _finish_return(m: Dictionary, troops: TroopForce, city: CitySim, rest_level: int) -> void:
	var surviving: Dictionary = m.get("troops", {}) if typeof(m.get("troops", {})) == TYPE_DICTIONARY else {}
	var wounded: Dictionary = m.get("pending_wounded", {}) if typeof(m.get("pending_wounded", {})) == TYPE_DICTIONARY else {}
	troops.return_troops(surviving, wounded, rest_level)
	var rewards: Dictionary = m.get("pending_rewards", {}) if typeof(m.get("pending_rewards", {})) == TYPE_DICTIONARY else {}
	if city != null and not rewards.is_empty():
		for rid in ["food", "wood", "fuel", "metal"]:
			var amount := float(rewards.get(rid, 0))
			if amount > 0.0:
				city.resources[rid] = float(city.resources.get(rid, 0.0)) + amount
		var xp := float(rewards.get("hero_xp", 0))
		if xp > 0.0 and GameSession.heroes != null:
			GameSession.heroes.hero_xp += xp
		city.changed.emit()
	_push_log("部队返回营地")
	var kind := str(m.get("kind", "resource"))
	# Empty-handed returns, including a depleted resource node, are not a completed gather or win.
	var victory := not rewards.is_empty()
	march_finished.emit(kind, victory)


func _building_level(city: CitySim, building_id: String) -> int:
	if city == null:
		return 0
	var b := city.get_building(building_id)
	if b.is_empty() or not bool(b.get("built", false)):
		return 0
	return int(b.get("level", 1))


func _load() -> void:
	map_cfg = _read_json(MAP_PATH)
	troop_cfg = _read_json(TROOPS_PATH)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Missing data: %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _push_log(text: String) -> void:
	log_message.emit(text)
