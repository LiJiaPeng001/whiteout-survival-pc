class_name CitySim
extends RefCounted
## Core city simulation for phase 2: resources, buildings, survivors,
## hearth heat, day/night, blizzards, sickness and upgrades.
## Driven by GameClock.time_advanced; UI never advances sim time itself.

signal changed
signal log_message(text: String)
## Phase 5 quest hooks.
signal building_finished(building_id: String, level: int, was_built: bool)
signal survivor_recruited

const SURVIVOR_PATH := "res://data/survivors.json"
const WEATHER_PATH := "res://data/weather.json"

var resources: Dictionary = {}
var resource_rates: Dictionary = {}
var buildings: Array = []
var survivors: Array = []
var hearth_on: bool = true
var hearth_max_power: bool = false
var temperature: float = 5.0
var weather_id: String = "clear"
var blizzard_remaining: float = 0.0
var next_blizzard_at: float = 0.0
var build_queue_uid: String = ""
var build_queue: Array = []
var notices: PackedStringArray = []
var morale: float = 70.0

var _survivor_cfg: Dictionary = {}
var _weather_cfg: Dictionary = {}
var _next_survivor_serial: int = 1
var _name_index: int = 0
var _accum_log_cooldown: float = 0.0


func setup_new_game() -> void:
	_load_configs()
	resources = DataLoader.get_starting_resources()
	resource_rates = _zero_rates()
	buildings.clear()
	survivors.clear()
	hearth_on = true
	hearth_max_power = false
	temperature = float(_weather_cfg.get("comfortable_temperature", 5.0))
	weather_id = "clear"
	blizzard_remaining = 0.0
	var first_day := float(_weather_cfg.get("blizzard_first_day", 1.2))
	next_blizzard_at = first_day * GameClock.SECONDS_PER_DAY
	build_queue_uid = ""
	build_queue.clear()
	notices.clear()
	_next_survivor_serial = 1
	_name_index = 0
	for def in DataLoader.buildings:
		var built := bool(def.get("starts_built", false))
		buildings.append(_make_building(str(def["id"]), int(def.get("start_level", 1)), built))
	var start_count := 4
	for i in start_count:
		survivors.append(_make_survivor())
	_auto_assign_starters()
	_recompute_storage_and_rates(0.0)
	_push_log("营地升起了第一缕暖核之火。")
	changed.emit()


func from_dict(data: Dictionary) -> void:
	_load_configs()
	resources = DataLoader.get_starting_resources()
	var saved_resources: Variant = data.get("resources", {})
	if typeof(saved_resources) == TYPE_DICTIONARY:
		for id in saved_resources:
			if DataLoader.has_resource(str(id)):
				resources[str(id)] = float(saved_resources[id])
	buildings.clear()
	var saved_buildings: Variant = data.get("buildings", [])
	if typeof(saved_buildings) == TYPE_ARRAY and not saved_buildings.is_empty():
		for item in saved_buildings:
			if typeof(item) == TYPE_DICTIONARY:
				buildings.append(_normalize_building(item))
	else:
		for def in DataLoader.buildings:
			buildings.append(_make_building(str(def["id"]), int(def.get("start_level", 1)), bool(def.get("starts_built", false))))
	_ensure_defined_buildings()
	survivors.clear()
	var saved_survivors: Variant = data.get("survivors", [])
	if typeof(saved_survivors) == TYPE_ARRAY and not saved_survivors.is_empty():
		for item in saved_survivors:
			if typeof(item) == TYPE_DICTIONARY:
				survivors.append(_normalize_survivor(item))
	else:
		for i in 5:
			survivors.append(_make_survivor())
		_auto_assign_starters()
	hearth_on = bool(data.get("hearth_on", true))
	hearth_max_power = bool(data.get("hearth_max_power", false))
	temperature = float(data.get("temperature", _weather_cfg.get("comfortable_temperature", 5.0)))
	morale = float(data.get("morale", 70.0))
	weather_id = str(data.get("weather_id", "clear"))
	blizzard_remaining = maxf(0.0, float(data.get("blizzard_remaining", 0.0)))
	next_blizzard_at = float(data.get("next_blizzard_at", GameClock.SECONDS_PER_DAY * 1.2))
	build_queue.clear()
	var saved_queue: Variant = data.get("build_queue", [])
	if typeof(saved_queue) == TYPE_ARRAY and not (saved_queue as Array).is_empty():
		for item in saved_queue:
			var uid := str(item)
			if not uid.is_empty() and not build_queue.has(uid):
				build_queue.append(uid)
	elif not str(data.get("build_queue_uid", "")).is_empty():
		build_queue.append(str(data.get("build_queue_uid", "")))
	_sync_build_queue_uid()
	_next_survivor_serial = int(data.get("next_survivor_serial", survivors.size() + 1))
	_name_index = int(data.get("name_index", survivors.size()))
	resource_rates = _zero_rates()
	_recompute_storage_and_rates(0.0)
	changed.emit()


func to_dict() -> Dictionary:
	return {
		"resources": resources.duplicate(true),
		"buildings": buildings.duplicate(true),
		"survivors": survivors.duplicate(true),
		"hearth_on": hearth_on,
		"hearth_max_power": hearth_max_power,
		"temperature": temperature,
		"morale": morale,
		"weather_id": weather_id,
		"blizzard_remaining": blizzard_remaining,
		"next_blizzard_at": next_blizzard_at,
		"build_queue_uid": build_queue_uid,
		"build_queue": build_queue.duplicate(),
		"next_survivor_serial": _next_survivor_serial,
		"name_index": _name_index,
	}


func tick(delta_sim: float) -> void:
	if delta_sim <= 0.0:
		return
	_accum_log_cooldown = maxf(0.0, _accum_log_cooldown - delta_sim)
	_tick_weather(delta_sim)
	_tick_upgrades(delta_sim)
	_tick_hearth_and_temperature(delta_sim)
	_tick_survivors(delta_sim)
	_recompute_morale()
	_tick_production(delta_sim)
	_recompute_storage_and_rates(delta_sim)
	changed.emit()


func get_hearth_level() -> int:
	var b := get_building("hearth")
	if b.is_empty() or not bool(b.get("built", false)):
		return 1
	return int(b.get("level", 1))


func get_building(uid: String) -> Dictionary:
	for b in buildings:
		if str(b.get("uid", "")) == uid:
			return b
	return {}


func get_building_def(building_id: String) -> Dictionary:
	return DataLoader.get_building(building_id)


func get_storage_cap(resource_id: String) -> float:
	var def := DataLoader.get_resource(resource_id)
	var cap := float(def.get("base_storage", 500.0))
	for b in buildings:
		if not bool(b.get("built", false)):
			continue
		var bdef := DataLoader.get_building(str(b.get("id", "")))
		if bdef.is_empty():
			continue
		var level := int(b.get("level", 1))
		cap += float(bdef.get("storage_bonus_base", 0)) + float(bdef.get("storage_bonus_per_level", 0)) * float(level - 1)
	return cap


func get_worker_slots(building: Dictionary) -> int:
	if not bool(building.get("built", false)):
		return 0
	var def := DataLoader.get_building(str(building.get("id", "")))
	if def.is_empty():
		return 0
	var level := int(building.get("level", 1))
	return int(def.get("worker_slots_base", 0)) + int(def.get("worker_slots_per_level", 0)) * (level - 1)


func get_beds() -> int:
	var bunk := get_building("bunkhouse")
	if bunk.is_empty() or not bool(bunk.get("built", false)):
		return 0
	var def := DataLoader.get_building("bunkhouse")
	var level := int(bunk.get("level", 1))
	return int(def.get("beds_base", 0)) + int(def.get("beds_per_level", 0)) * (level - 1)


func get_clinic_beds() -> int:
	var hut := get_building("infirmary_hut")
	if hut.is_empty() or not bool(hut.get("built", false)):
		return 0
	var def := DataLoader.get_building("infirmary_hut")
	var level := int(hut.get("level", 1))
	return int(def.get("beds_base", 0)) + int(def.get("beds_per_level", 0)) * (level - 1)


func count_survivors(state: String = "") -> int:
	if state.is_empty():
		return survivors.size()
	var n := 0
	for s in survivors:
		if str(s.get("state", "")) == state:
			n += 1
	return n


func count_assigned(building_uid: String) -> int:
	var n := 0
	for s in survivors:
		if str(s.get("assigned_building", "")) == building_uid and str(s.get("state", "")) != "sick":
			n += 1
	return n


func is_night() -> bool:
	var hour := GameClock.get_hour()
	var start := int(_weather_cfg.get("night_start_hour", 20))
	var end := int(_weather_cfg.get("night_end_hour", 6))
	if start > end:
		return hour >= start or hour < end
	return hour >= start and hour < end


func get_weather_label() -> String:
	if blizzard_remaining > 0.0:
		return "暴风雪"
	if is_night():
		return "夜晚"
	return "晴朗"


func get_temperature_label() -> String:
	# temperature is heat surplus (output - demand), not air degrees.
	return "%+.0f" % temperature


func get_upgrade_cost(building_uid: String) -> Dictionary:
	var b := get_building(building_uid)
	if b.is_empty():
		return {}
	var def := DataLoader.get_building(str(b.get("id", "")))
	if def.is_empty():
		return {}
	var next_level := 1 if not bool(b.get("built", false)) else int(b.get("level", 1)) + 1
	if next_level > int(def.get("max_level", 30)):
		return {}
	return _cost_for_level(def, next_level)


func get_upgrade_seconds(building_uid: String) -> float:
	var b := get_building(building_uid)
	if b.is_empty():
		return 0.0
	var def := DataLoader.get_building(str(b.get("id", "")))
	var next_level := 1 if not bool(b.get("built", false)) else int(b.get("level", 1)) + 1
	return float(def.get("upgrade_base_seconds", 20)) + float(def.get("upgrade_seconds_per_level", 15)) * float(maxi(0, next_level - 1))


func max_build_queues() -> int:
	return 1 + int(round(research_bonus("build_queues")))


func active_build_count() -> int:
	return build_queue.size()


func _sync_build_queue_uid() -> void:
	if build_queue.is_empty():
		build_queue_uid = ""
	else:
		build_queue_uid = str(build_queue[0])


func is_building_upgrading(building_uid: String) -> bool:
	return build_queue.has(building_uid)


func can_upgrade(building_uid: String) -> Dictionary:
	var result := {"ok": false, "reason": ""}
	var b := get_building(building_uid)
	if b.is_empty():
		result.reason = "找不到建筑"
		return result
	if build_queue.has(building_uid):
		result.reason = "该建筑已在建造中"
		return result
	if build_queue.size() >= max_build_queues():
		if max_build_queues() <= 1:
			result.reason = "已有建造进行中"
		else:
			result.reason = "建造队列已满（%d/%d）" % [build_queue.size(), max_build_queues()]
		return result
	var def := DataLoader.get_building(str(b.get("id", "")))
	var built := bool(b.get("built", false))
	var next_level := 1 if not built else int(b.get("level", 1)) + 1
	if next_level > int(def.get("max_level", 30)):
		result.reason = "已达最高等级"
		return result
	var unlock := int(def.get("unlock_core_level", 1))
	var hearth_level := get_hearth_level()
	if not built and hearth_level < unlock:
		result.reason = "需要暖核 %d 级" % unlock
		return result
	if built and str(b.get("id", "")) != "hearth" and next_level > hearth_level:
		result.reason = "不能超过暖核等级"
		return result
	var cost := _cost_for_level(def, next_level)
	for rid in cost:
		if float(resources.get(rid, 0.0)) + 0.001 < float(cost[rid]):
			result.reason = "资源不足"
			return result
	result.ok = true
	return result


func start_upgrade(building_uid: String) -> bool:
	var gate := can_upgrade(building_uid)
	if not bool(gate.get("ok", false)):
		_push_log(str(gate.get("reason", "无法升级")))
		return false
	var b := get_building(building_uid)
	var def := DataLoader.get_building(str(b.get("id", "")))
	var built := bool(b.get("built", false))
	var next_level := 1 if not built else int(b.get("level", 1)) + 1
	var cost := _cost_for_level(def, next_level)
	for rid in cost:
		resources[rid] = float(resources.get(rid, 0.0)) - float(cost[rid])
	b["upgrade_remaining"] = get_upgrade_seconds(building_uid)
	b["upgrading_to"] = next_level
	if not build_queue.has(building_uid):
		build_queue.append(building_uid)
	_sync_build_queue_uid()
	_replace_building(b)
	_push_log("%s 开始%s" % [str(def.get("name_zh", building_uid)), "建造" if not built else "升级"])
	changed.emit()
	return true


func set_hearth_on(value: bool) -> void:
	if hearth_on == value:
		return
	hearth_on = value
	if not hearth_on:
		hearth_max_power = false
	_push_log("暖核已开启" if hearth_on else "暖核已关闭")
	changed.emit()


func set_hearth_max_power(value: bool) -> void:
	if not hearth_on:
		hearth_max_power = false
		changed.emit()
		return
	hearth_max_power = value
	_push_log("暖核最大功率：%s" % ("开" if hearth_max_power else "关"))
	changed.emit()


func assign_worker(survivor_uid: String, building_uid: String) -> bool:
	var s := _get_survivor(survivor_uid)
	var b := get_building(building_uid)
	if s.is_empty() or b.is_empty():
		return false
	if str(s.get("state", "")) == "sick":
		_push_log("生病的幸存者无法工作")
		return false
	if not bool(b.get("built", false)):
		return false
	var slots := get_worker_slots(b)
	if slots <= 0:
		_push_log("该建筑没有工位")
		return false
	if count_assigned(building_uid) >= slots and str(s.get("assigned_building", "")) != building_uid:
		_push_log("工位已满")
		return false
	s["assigned_building"] = building_uid
	s["state"] = "working"
	_replace_survivor(s)
	changed.emit()
	return true


func unassign_worker(survivor_uid: String) -> void:
	var s := _get_survivor(survivor_uid)
	if s.is_empty():
		return
	if str(s.get("state", "")) == "sick":
		return
	s["assigned_building"] = ""
	s["state"] = "idle"
	_replace_survivor(s)
	changed.emit()


func recruit_survivor() -> bool:
	if survivors.size() >= get_beds():
		_push_log("木屋床位不足")
		return false
	var cost: Dictionary = _survivor_cfg.get("recruit_cost", {"food": 40, "wood": 20})
	for rid in cost:
		if float(resources.get(rid, 0.0)) + 0.001 < float(cost[rid]):
			_push_log("招募资源不足")
			return false
	for rid in cost:
		resources[rid] = float(resources.get(rid, 0.0)) - float(cost[rid])
	var s := _make_survivor()
	survivors.append(s)
	survivor_recruited.emit()
	_push_log("%s 加入了营地" % str(s.get("name", "幸存者")))
	changed.emit()
	return true


func heat_output() -> float:
	var hearth := get_building("hearth")
	if hearth.is_empty() or not bool(hearth.get("built", false)) or not hearth_on:
		return 0.0
	var def := DataLoader.get_building("hearth")
	var level := int(hearth.get("level", 1))
	var heat := float(def.get("heat_base", 24)) + float(def.get("heat_per_level", 8)) * float(level - 1)
	if hearth_max_power:
		heat *= float(_weather_cfg.get("max_power_heat_mult", 1.45))
	return heat


func heat_demand() -> float:
	var demand := float(_weather_cfg.get("base_heat_demand", 18))
	demand += float(_weather_cfg.get("heat_demand_per_survivor", 1.2)) * float(survivors.size())
	if is_night():
		demand += float(_weather_cfg.get("night_heat_demand_bonus", 10))
	if blizzard_remaining > 0.0:
		demand += float(_weather_cfg.get("blizzard_heat_demand_bonus", 22))
	return demand


## Mid-game food and wood bonus from an active hearth. Early levels are unchanged.
func hearth_production_bonus(resource_id: String = "") -> float:
	if not hearth_on:
		return 0.0
	if resource_id != "" and resource_id not in ["food", "wood"]:
		return 0.0
	var def := DataLoader.get_building("hearth")
	var from_level := int(def.get("production_bonus_from_level", 3))
	var level := get_hearth_level()
	if level < from_level:
		return 0.0
	var bonus := float(def.get("production_bonus_base", 0.0)) + float(def.get("production_bonus_per_level", 0.0)) * float(level - from_level)
	return minf(bonus, float(def.get("production_bonus_max", 0.0)))


func fuel_burn_rate() -> float:
	if not hearth_on:
		return 0.0
	var hearth := get_building("hearth")
	if hearth.is_empty() or not bool(hearth.get("built", false)):
		return 0.0
	var def := DataLoader.get_building("hearth")
	var level := int(hearth.get("level", 1))
	var burn := float(def.get("fuel_burn_base", 0.18)) + float(def.get("fuel_burn_per_level", 0.04)) * float(level - 1)
	if hearth_max_power:
		burn *= float(_weather_cfg.get("max_power_fuel_mult", 1.6))
	if is_night():
		burn *= float(_weather_cfg.get("night_fuel_mult", 1.15))
	if blizzard_remaining > 0.0:
		burn *= float(_weather_cfg.get("blizzard_fuel_mult", 1.35))
	return burn


func _load_configs() -> void:
	_survivor_cfg = _read_json_object(SURVIVOR_PATH)
	_weather_cfg = _read_json_object(WEATHER_PATH)


func _read_json_object(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Missing config: %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


## Older saves predate buildings added in later phases; add them unbuilt.
func _ensure_defined_buildings() -> void:
	for def in DataLoader.buildings:
		var id := str(def["id"])
		if get_building(id).is_empty():
			buildings.append(_make_building(id, int(def.get("start_level", 1)), false))


func research_bonus(effect: String) -> float:
	if GameSession.research == null:
		return 0.0
	return GameSession.research.bonus(effect)


## Upgrade duration after the construction-speed research bonus.
func get_effective_upgrade_seconds(building_uid: String) -> float:
	return get_upgrade_seconds(building_uid) / (1.0 + research_bonus("build_speed"))


## Real remaining build time after the current construction-speed bonus.
func get_upgrade_remaining_seconds(building_uid: String) -> float:
	var b := get_building(building_uid)
	if b.is_empty():
		return 0.0
	var remaining := float(b.get("upgrade_remaining", 0.0))
	if remaining <= 0.0:
		return 0.0
	return remaining / (1.0 + research_bonus("build_speed"))


func _make_building(id: String, level: int, built: bool) -> Dictionary:
	return {
		"uid": id,
		"id": id,
		"level": level,
		"built": built,
		"upgrade_remaining": 0.0,
		"upgrading_to": 0,
	}


func _normalize_building(item: Dictionary) -> Dictionary:
	var id := str(item.get("id", item.get("uid", "")))
	return {
		"uid": str(item.get("uid", id)),
		"id": id,
		"level": int(item.get("level", 1)),
		"built": bool(item.get("built", true)),
		"upgrade_remaining": float(item.get("upgrade_remaining", 0.0)),
		"upgrading_to": int(item.get("upgrading_to", 0)),
	}


func _make_survivor() -> Dictionary:
	var pool: Array = _survivor_cfg.get("name_pool_zh", ["旅人"])
	var name := str(pool[_name_index % maxi(1, pool.size())])
	_name_index += 1
	var uid := "s%d" % _next_survivor_serial
	_next_survivor_serial += 1
	return {
		"uid": uid,
		"name": name,
		"state": "idle",
		"assigned_building": "",
		"sick_progress": 0.0,
	}


func _normalize_survivor(item: Dictionary) -> Dictionary:
	return {
		"uid": str(item.get("uid", "s0")),
		"name": str(item.get("name", "旅人")),
		"state": str(item.get("state", "idle")),
		"assigned_building": str(item.get("assigned_building", "")),
		"sick_progress": float(item.get("sick_progress", 0.0)),
	}


func _auto_assign_starters() -> void:
	var targets: Array[String] = ["hunting_lodge", "hunting_lodge", "lumber_camp", "lumber_camp"]
	var idx := 0
	for s in survivors:
		if idx >= targets.size():
			break
		var uid: String = targets[idx]
		var b := get_building(uid)
		if not b.is_empty() and bool(b.get("built", false)):
			s["assigned_building"] = uid
			s["state"] = "working"
			_replace_survivor(s)
		idx += 1


func _replace_building(updated: Dictionary) -> void:
	for i in buildings.size():
		if str(buildings[i].get("uid", "")) == str(updated.get("uid", "")):
			buildings[i] = updated
			return


func _replace_survivor(updated: Dictionary) -> void:
	for i in survivors.size():
		if str(survivors[i].get("uid", "")) == str(updated.get("uid", "")):
			survivors[i] = updated
			return


func _get_survivor(uid: String) -> Dictionary:
	for s in survivors:
		if str(s.get("uid", "")) == uid:
			return s
	return {}


func _cost_for_level(def: Dictionary, level: int) -> Dictionary:
	var scale := pow(float(level), 1.35)
	var cost := {
		"wood": floor(float(def.get("cost_wood_base", 30)) * scale),
		"food": floor(float(def.get("cost_food_base", 20)) * scale),
		"fuel": floor(float(def.get("cost_fuel_base", 10)) * scale),
	}
	var metal_from := int(def.get("cost_metal_from_level", 99))
	if level >= metal_from:
		cost["metal"] = floor(float(def.get("cost_metal_base", 10)) * scale)
	else:
		cost["metal"] = 0.0
	# Strip zeros for display cleanliness but keep keys for deduction.
	return cost


func _zero_rates() -> Dictionary:
	var rates := {}
	for def in DataLoader.resources:
		rates[str(def["id"])] = 0.0
	return rates


func _tick_weather(_delta_sim: float) -> void:
	var now := GameClock.sim_seconds
	if blizzard_remaining > 0.0:
		blizzard_remaining = maxf(0.0, blizzard_remaining - _delta_sim)
		weather_id = "blizzard"
		if blizzard_remaining <= 0.0:
			weather_id = "clear"
			_schedule_next_blizzard()
			_push_log("暴风雪停了。")
	elif now >= next_blizzard_at:
		var duration_days := float(_weather_cfg.get("blizzard_duration_days", 0.28))
		blizzard_remaining = duration_days * GameClock.SECONDS_PER_DAY
		weather_id = "blizzard"
		_push_log("暴风雪来袭！快看暖核和燃料。")


func _schedule_next_blizzard() -> void:
	var min_d := float(_weather_cfg.get("blizzard_interval_days_min", 1.4))
	var max_d := float(_weather_cfg.get("blizzard_interval_days_max", 2.2))
	var span := maxf(0.1, max_d - min_d)
	var pick := min_d + randf() * span
	next_blizzard_at = GameClock.sim_seconds + pick * GameClock.SECONDS_PER_DAY


func _tick_upgrades(delta_sim: float) -> void:
	if build_queue.is_empty():
		_sync_build_queue_uid()
		return
	var speed := 1.0 + research_bonus("build_speed")
	var finished: PackedStringArray = []
	for uid_v in build_queue:
		var uid := str(uid_v)
		var b := get_building(uid)
		if b.is_empty():
			finished.append(uid)
			continue
		var remaining := float(b.get("upgrade_remaining", 0.0)) - delta_sim * speed
		if remaining > 0.0:
			b["upgrade_remaining"] = remaining
			_replace_building(b)
			continue
		var to_level := int(b.get("upgrading_to", int(b.get("level", 1)) + 1))
		var was_built := bool(b.get("built", false))
		b["built"] = true
		b["level"] = to_level
		b["upgrade_remaining"] = 0.0
		b["upgrading_to"] = 0
		_replace_building(b)
		var def := DataLoader.get_building(str(b.get("id", "")))
		_push_log("%s 升至 %d 级" % [str(def.get("name_zh", b.get("id"))), to_level])
		finished.append(uid)
		building_finished.emit(str(b.get("id", "")), to_level, was_built)
	for uid in finished:
		build_queue.erase(uid)
	_sync_build_queue_uid()


func _tick_hearth_and_temperature(delta_sim: float) -> void:
	var burn := fuel_burn_rate()
	if burn > 0.0:
		var have := float(resources.get("fuel", 0.0))
		var used := burn * delta_sim
		if have <= 0.0:
			if hearth_on:
				hearth_on = false
				hearth_max_power = false
				_push_log("燃料耗尽，暖核熄灭了。")
		elif used >= have:
			resources["fuel"] = 0.0
			hearth_on = false
			hearth_max_power = false
			_push_log("燃料耗尽，暖核熄灭了。")
		else:
			resources["fuel"] = have - used
	var target := heat_output() - heat_demand()
	# Soft lerp so temperature reacts over tens of seconds, not instantly.
	var lerp_speed := 0.08
	temperature = lerpf(temperature, target, 1.0 - exp(-lerp_speed * delta_sim))


func _tick_survivors(delta_sim: float) -> void:
	var food_need := float(_survivor_cfg.get("food_per_second", 0.035)) * float(survivors.size())
	var kitchen := get_building("kitchen")
	var efficiency := 1.0
	if not kitchen.is_empty() and bool(kitchen.get("built", false)):
		var kdef := DataLoader.get_building("kitchen")
		var level := int(kitchen.get("level", 1))
		efficiency = float(kdef.get("food_efficiency_base", 1.0)) + float(kdef.get("food_efficiency_per_level", 0.05)) * float(level - 1)
	var actual_need := food_need / maxf(0.5, efficiency)
	var food_have := float(resources.get("food", 0.0))
	var hungry := false
	if actual_need > 0.0:
		if food_have >= actual_need * delta_sim:
			resources["food"] = food_have - actual_need * delta_sim
		else:
			resources["food"] = 0.0
			hungry = true
	var cold := temperature < float(_weather_cfg.get("cold_threshold", -2))
	var critical := temperature < float(_weather_cfg.get("critical_threshold", -12))
	var clinic_beds := get_clinic_beds()
	var clinic := get_building("infirmary_hut")
	var heal_rate := float(_survivor_cfg.get("natural_recover_without_clinic", 0.01))
	if not clinic.is_empty() and bool(clinic.get("built", false)):
		var cdef := DataLoader.get_building("infirmary_hut")
		var level := int(clinic.get("level", 1))
		heal_rate = float(cdef.get("heal_per_second_base", 0.04)) + float(cdef.get("heal_per_second_per_level", 0.015)) * float(level - 1)
	var sick_indices: Array[int] = []
	for i in survivors.size():
		if str(survivors[i].get("state", "")) == "sick":
			sick_indices.append(i)
	var clinic_built := not clinic.is_empty() and bool(clinic.get("built", false))
	for i in survivors.size():
		var s: Dictionary = survivors[i]
		if str(s.get("state", "")) == "sick":
			var bed_index := sick_indices.find(i)
			var has_bed := clinic_built and clinic_beds > 0 and bed_index >= 0 and bed_index < clinic_beds
			var progress := float(s.get("sick_progress", 1.0))
			var rate: float
			if not clinic_built:
				rate = float(_survivor_cfg.get("natural_recover_without_clinic", 0.01))
			elif has_bed:
				rate = heal_rate
			else:
				rate = heal_rate * 0.25
			progress = maxf(0.0, progress - rate * delta_sim)
			if progress <= 0.0:
				s["sick_progress"] = 0.0
				s["state"] = "idle"
				s["assigned_building"] = ""
				_push_log("%s 康复了" % str(s.get("name", "")))
			else:
				s["sick_progress"] = progress
			survivors[i] = s
			continue
		var risk := 0.0
		if cold:
			risk += float(_survivor_cfg.get("sick_from_cold_per_second", 0.08)) * (2.0 if critical else 1.0)
		if hungry:
			risk += float(_survivor_cfg.get("sick_from_hunger_per_second", 0.05))
		if risk > 0.0:
			var progress := float(s.get("sick_progress", 0.0)) + risk * delta_sim
			if progress >= 1.0:
				s["sick_progress"] = 1.0
				s["state"] = "sick"
				s["assigned_building"] = ""
				_push_log("%s 生病了" % str(s.get("name", "")))
			else:
				s["sick_progress"] = progress
			survivors[i] = s
		elif float(s.get("sick_progress", 0.0)) > 0.0:
			s["sick_progress"] = maxf(0.0, float(s.get("sick_progress", 0.0)) - 0.02 * delta_sim)
			survivors[i] = s



func get_morale() -> float:
	return morale


func get_morale_label() -> String:
	var m := int(round(morale))
	if m >= 80:
		return "士气高昂 %d" % m
	if m >= 55:
		return "士气平稳 %d" % m
	if m >= 35:
		return "士气低落 %d" % m
	return "士气崩溃 %d" % m


func morale_production_mult() -> float:
	var cfg: Dictionary = _survivor_cfg.get("morale", {})
	var lo := float(cfg.get("production_at_zero", 0.7))
	var hi := float(cfg.get("production_at_full", 1.15))
	return lerpf(lo, hi, clampf(morale / 100.0, 0.0, 1.0))


func _recompute_morale() -> void:
	var cfg: Dictionary = _survivor_cfg.get("morale", {})
	var score := 0.0
	var tw := float(cfg.get("temp_weight", 30))
	var bw := float(cfg.get("beds_weight", 25))
	var kw := float(cfg.get("kitchen_weight", 25))
	var fw := float(cfg.get("food_weight", 20))
	# Temperature comfort 0..1
	var comfortable := float(_weather_cfg.get("comfortable_temperature", 5.0))
	var cold := float(_weather_cfg.get("cold_threshold", -2.0))
	var critical := float(_weather_cfg.get("critical_threshold", -12.0))
	var temp_score := 1.0
	if temperature <= critical:
		temp_score = 0.0
	elif temperature <= cold:
		temp_score = 0.35
	elif temperature < comfortable:
		temp_score = 0.7
	score += tw * temp_score
	# Beds
	var beds := get_beds()
	var pop := survivors.size()
	var bed_score := 1.0 if pop <= 0 else clampf(float(beds) / float(maxi(1, pop)), 0.0, 1.0)
	if beds < pop:
		bed_score *= 0.5
	score += bw * bed_score
	# Kitchen level
	var kitchen := get_building("kitchen")
	var kitchen_score := 0.2
	if not kitchen.is_empty() and bool(kitchen.get("built", false)):
		kitchen_score = clampf(float(int(kitchen.get("level", 1))) / 8.0, 0.35, 1.0)
	score += kw * kitchen_score
	# Food stock
	var food := float(resources.get("food", 0.0))
	var need := float(_survivor_cfg.get("food_per_second", 0.035)) * float(maxi(1, pop)) * 120.0
	var food_score := clampf(food / maxf(1.0, need), 0.0, 1.0)
	score += fw * food_score
	# Sick penalty
	var sick := count_survivors("sick")
	if pop > 0 and sick > 0:
		score *= clampf(1.0 - 0.12 * float(sick) / float(pop), 0.55, 1.0)
	morale = clampf(score, 0.0, 100.0)


## Assign idle healthy survivors into underfilled production buildings.
## Priority: fuel, food, wood, metal, then other worker buildings.
func auto_assign_workers() -> int:
	var moved := 0
	var priority := ["fuel_pit", "hunting_lodge", "lumber_camp", "ore_pit", "kitchen"]
	var targets: Array = []
	for id in priority:
		var b := get_building(id)
		if not b.is_empty():
			targets.append(b)
	for b in buildings:
		var uid := str(b.get("uid", ""))
		var id := str(b.get("id", ""))
		if id in priority:
			continue
		if get_worker_slots(b) > 0:
			targets.append(b)
	for b in targets:
		var uid := str(b.get("uid", ""))
		var slots := get_worker_slots(b)
		if slots <= 0:
			continue
		while count_assigned(uid) < slots:
			var candidate := ""
			for s in survivors:
				if str(s.get("state", "")) == "sick":
					continue
				if str(s.get("assigned_building", "")) == "":
					candidate = str(s.get("uid", ""))
					break
			if candidate.is_empty():
				break
			if assign_worker(candidate, uid):
				moved += 1
			else:
				break
	if moved > 0:
		_push_log("一键派工：已安排 %d 名幸存者" % moved)
	else:
		_push_log("一键派工：没有可安排的空闲幸存者")
	return moved


func _tick_production(delta_sim: float) -> void:
	var rates := _zero_rates()
	var efficiency := 1.0
	if temperature < float(_weather_cfg.get("cold_threshold", -2)):
		efficiency = 0.55 if temperature < float(_weather_cfg.get("critical_threshold", -12)) else 0.75
	for b in buildings:
		if not bool(b.get("built", false)):
			continue
		if float(b.get("upgrade_remaining", 0.0)) > 0.0:
			continue
		var def := DataLoader.get_building(str(b.get("id", "")))
		var produces := str(def.get("produces", ""))
		if produces.is_empty():
			continue
		var workers := count_assigned(str(b.get("uid", "")))
		if workers <= 0:
			continue
		var level := int(b.get("level", 1))
		var per := float(def.get("output_per_worker", 0.2)) + float(def.get("output_per_level", 0.05)) * float(level - 1)
		var output_bonus := 1.0 + research_bonus("%s_output" % produces) + hearth_production_bonus(produces)
		var amount := per * float(workers) * efficiency * output_bonus * morale_production_mult() * delta_sim
		var cap := get_storage_cap(produces)
		var have := float(resources.get(produces, 0.0))
		var room := maxf(0.0, cap - have)
		var gained := minf(amount, room)
		resources[produces] = have + gained
		rates[produces] = float(rates.get(produces, 0.0)) + (gained / delta_sim if delta_sim > 0.0 else 0.0)
	# Account for continuous drains in displayed rates.
	rates["fuel"] = float(rates.get("fuel", 0.0)) - fuel_burn_rate()
	var food_need := float(_survivor_cfg.get("food_per_second", 0.035)) * float(survivors.size())
	var kitchen := get_building("kitchen")
	var food_eff := 1.0
	if not kitchen.is_empty() and bool(kitchen.get("built", false)):
		var kdef := DataLoader.get_building("kitchen")
		var level := int(kitchen.get("level", 1))
		food_eff = float(kdef.get("food_efficiency_base", 1.0)) + float(kdef.get("food_efficiency_per_level", 0.05)) * float(level - 1)
	rates["food"] = float(rates.get("food", 0.0)) - food_need / maxf(0.5, food_eff)
	resource_rates = rates


func _recompute_storage_and_rates(_delta_sim: float) -> void:
	# Keep overflow from marches/rewards; production already stops at cap.
	for rid in resources.keys():
		resources[rid] = maxf(0.0, float(resources[rid]))


func _push_log(text: String) -> void:
	if _accum_log_cooldown > 0.0 and notices.size() > 0 and str(notices[notices.size() - 1]) == text:
		return
	notices.append(text)
	if notices.size() > 8:
		notices.remove_at(0)
	_accum_log_cooldown = 0.4
	log_message.emit(text)
