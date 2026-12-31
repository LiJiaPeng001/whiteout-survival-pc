class_name HeroRoster
extends RefCounted
## Phase 3 hero roster: recruitment, levels, stars, exploration formation,
## stage progression and idle rewards. Original data from res://data/heroes.json.

signal changed
signal log_message(text: String)
## Phase 5 quest hooks.
signal hero_recruited
signal idle_claimed
signal stage_cleared(stage: int)

const HEROES_PATH := "res://data/heroes.json"
const SLOT_COUNT := 5
## Slots 0-1 are the front row, slots 2-4 the back row.
const FRONT_SLOTS: Array[int] = [0, 1]
const BACK_SLOTS: Array[int] = [2, 3, 4]

var cfg: Dictionary = {}
var defs: Array = []
var _defs_by_id: Dictionary = {}

## hero id -> { "level": int, "stars": int, "shards": int }
var owned: Dictionary = {}
## Shards of heroes not yet owned.
var loose_shards: Dictionary = {}
var tickets: int = 0
var hero_xp: float = 0.0
## Five hero ids, "" for empty.
var formation: Array = ["", "", "", "", ""]
var highest_cleared: int = 0
var idle_seconds: float = 0.0
var sweep_used: int = 0
var sweep_day: int = 1
var rng_seed: int = 20261230

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_load_cfg()


func _load_cfg() -> void:
	cfg = {}
	defs.clear()
	_defs_by_id.clear()
	if not FileAccess.file_exists(HEROES_PATH):
		push_error("Missing hero data: %s" % HEROES_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HEROES_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Hero data is not an object")
		return
	cfg = parsed
	for item in cfg.get("heroes", []):
		if typeof(item) == TYPE_DICTIONARY:
			defs.append(item)
			_defs_by_id[str(item.get("id", ""))] = item
	_rng.seed = rng_seed


func setup_new_game() -> void:
	_load_cfg()
	owned.clear()
	loose_shards.clear()
	var start: Dictionary = cfg.get("starting", {})
	tickets = int(start.get("tickets", 3))
	hero_xp = float(start.get("hero_xp", 0))
	formation = ["", "", "", "", ""]
	highest_cleared = 0
	idle_seconds = 0.0
	sweep_used = 0
	sweep_day = GameClock.get_day()
	for hid in start.get("heroes", []):
		_grant_hero(str(hid))
	auto_formation()
	changed.emit()


func from_dict(data: Dictionary) -> void:
	_load_cfg()
	if data.is_empty():
		setup_new_game()
		return
	owned.clear()
	var saved_owned: Variant = data.get("owned", {})
	if typeof(saved_owned) == TYPE_DICTIONARY:
		for hid in saved_owned:
			if not _defs_by_id.has(str(hid)) or typeof(saved_owned[hid]) != TYPE_DICTIONARY:
				continue
			var h: Dictionary = saved_owned[hid]
			var gear_raw: Variant = h.get("gear", {})
			owned[str(hid)] = {
				"level": clampi(int(h.get("level", 1)), 1, max_level()),
				"stars": clampi(int(h.get("stars", 1)), 1, max_stars()),
				"shards": maxi(0, int(h.get("shards", 0))),
				"gear": _normalize_gear(gear_raw),
			}
	loose_shards.clear()
	var saved_loose: Variant = data.get("loose_shards", {})
	if typeof(saved_loose) == TYPE_DICTIONARY:
		for hid in saved_loose:
			if _defs_by_id.has(str(hid)) and not owned.has(str(hid)):
				loose_shards[str(hid)] = maxi(0, int(saved_loose[hid]))
	tickets = maxi(0, int(data.get("tickets", 0)))
	hero_xp = maxf(0.0, float(data.get("hero_xp", 0.0)))
	formation = ["", "", "", "", ""]
	var saved_formation: Variant = data.get("formation", [])
	if typeof(saved_formation) == TYPE_ARRAY:
		for i in mini(SLOT_COUNT, saved_formation.size()):
			var hid := str(saved_formation[i])
			if owned.has(hid) and not formation.has(hid):
				formation[i] = hid
	highest_cleared = clampi(int(data.get("highest_cleared", 0)), 0, stage_count())
	idle_seconds = clampf(float(data.get("idle_seconds", 0.0)), 0.0, idle_cap())
	sweep_used = int(data.get("sweep_used", 0))
	sweep_day = int(data.get("sweep_day", GameClock.get_day()))
	rng_seed = int(data.get("rng_seed", 20261230))
	_rng.seed = rng_seed
	_rng.state = int(data.get("rng_state", _rng.state))
	changed.emit()


func to_dict() -> Dictionary:
	return {
		"owned": owned.duplicate(true),
		"loose_shards": loose_shards.duplicate(true),
		"tickets": tickets,
		"hero_xp": hero_xp,
		"formation": formation.duplicate(),
		"highest_cleared": highest_cleared,
		"idle_seconds": idle_seconds,
		"sweep_used": sweep_used,
		"sweep_day": sweep_day,
		"rng_seed": rng_seed,
		"rng_state": _rng.state,
	}


# ---------------------------------------------------------------- definitions

func get_def(hero_id: String) -> Dictionary:
	return _defs_by_id.get(hero_id, {})


func has_def(hero_id: String) -> bool:
	return _defs_by_id.has(hero_id)


func class_name_zh(troop_class: String) -> String:
	return str(cfg.get("classes", {}).get(troop_class, {}).get("name_zh", troop_class))


func class_color(troop_class: String) -> Color:
	return Color(str(cfg.get("classes", {}).get(troop_class, {}).get("color", "#9fb3c8")))


func rarity_name_zh(rarity: String) -> String:
	return str(cfg.get("rarities", {}).get(rarity, {}).get("name_zh", rarity))


func rarity_color(rarity: String) -> Color:
	return Color(str(cfg.get("rarities", {}).get(rarity, {}).get("color", "#9fb3c8")))


func _prog(key: String, fallback: float) -> float:
	return float(cfg.get("progression", {}).get(key, fallback))


func max_level() -> int:
	return int(_prog("max_level", 60))


func max_stars() -> int:
	return int(_prog("max_stars", 5))


func stage_count() -> int:
	return int(cfg.get("exploration", {}).get("stage_count", 30))


func idle_cap() -> float:
	return float(cfg.get("idle", {}).get("cap_seconds", 28800))


# ---------------------------------------------------------------- roster

func is_owned(hero_id: String) -> bool:
	return owned.has(hero_id)


func owned_ids() -> Array:
	var ids: Array = []
	for def in defs:
		var hid := str(def.get("id", ""))
		if owned.has(hid):
			ids.append(hid)
	ids.sort_custom(func(a: String, b: String) -> bool:
		var pa := power_of(a)
		var pb := power_of(b)
		if pa == pb:
			return a < b
		return pa > pb)
	return ids


func get_level(hero_id: String) -> int:
	return int(owned.get(hero_id, {}).get("level", 0))


func get_stars(hero_id: String) -> int:
	return int(owned.get(hero_id, {}).get("stars", 0))


func get_shards(hero_id: String) -> int:
	if owned.has(hero_id):
		return int(owned[hero_id].get("shards", 0))
	return int(loose_shards.get(hero_id, 0))


func level_cap_for_stars(stars: int) -> int:
	var cap := int(_prog("level_cap_base", 10)) + int(_prog("level_cap_per_star", 10)) * (stars - 1)
	return mini(cap, max_level())


func stats_for(hero_id: String, level: int, stars: int) -> Dictionary:
	var def := get_def(hero_id)
	var mult := (1.0 + _prog("level_stat_growth", 0.08) * float(level - 1)) * (1.0 + _prog("star_stat_growth", 0.15) * float(stars - 1))
	var hp := float(def.get("base_hp", 100)) * mult
	var attack := float(def.get("base_attack", 10)) * mult
	var defense := float(def.get("base_defense", 5)) * mult
	if is_owned(hero_id):
		hp *= 1.0 + gear_stat_bonus(hero_id, "hp")
		attack *= 1.0 + gear_stat_bonus(hero_id, "attack")
		defense *= 1.0 + gear_stat_bonus(hero_id, "defense")
	return {
		"hp": hp,
		"attack": attack,
		"defense": defense,
	}


func skill_multiplier(hero_id: String) -> float:
	var level := get_level(hero_id)
	var stars := get_stars(hero_id)
	return (1.0 + _prog("skill_growth_per_level", 0.03) * float(level - 1)) * (1.0 + _prog("skill_growth_per_star", 0.08) * float(stars - 1))


func power_of(hero_id: String) -> int:
	if not owned.has(hero_id):
		return 0
	var s := stats_for(hero_id, get_level(hero_id), get_stars(hero_id))
	return int(round(float(s.hp) * 0.2 + float(s.attack) * 2.0 + float(s.defense) * 1.0))


func _grant_hero(hero_id: String) -> void:
	if not _defs_by_id.has(hero_id) or owned.has(hero_id):
		return
	owned[hero_id] = {"level": 1, "stars": 1, "shards": int(loose_shards.get(hero_id, 0)), "gear": _empty_gear()}
	loose_shards.erase(hero_id)


# ---------------------------------------------------------------- development


func _gear_cfg() -> Dictionary:
	var g: Variant = cfg.get("gear", {})
	return g if typeof(g) == TYPE_DICTIONARY else {}


func _empty_gear() -> Dictionary:
	var out := {}
	for slot in _gear_cfg().get("slots", []):
		if typeof(slot) == TYPE_DICTIONARY:
			out[str(slot.get("id", ""))] = 0
	if out.is_empty():
		out = {"weapon": 0, "armor": 0, "charm": 0}
	return out


func _normalize_gear(raw: Variant) -> Dictionary:
	var out := _empty_gear()
	var max_lv := int(_gear_cfg().get("max_level", 10))
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for sid in out.keys():
		out[sid] = clampi(int(raw.get(sid, 0)), 0, max_lv)
	return out


func get_gear(hero_id: String) -> Dictionary:
	if not owned.has(hero_id):
		return _empty_gear()
	var h: Dictionary = owned[hero_id]
	return _normalize_gear(h.get("gear", {}))


func get_gear_level(hero_id: String, slot_id: String) -> int:
	return int(get_gear(hero_id).get(slot_id, 0))


func gear_slot_def(slot_id: String) -> Dictionary:
	for slot in _gear_cfg().get("slots", []):
		if typeof(slot) == TYPE_DICTIONARY and str(slot.get("id", "")) == slot_id:
			return slot
	return {}


func gear_stat_bonus(hero_id: String, stat: String) -> float:
	var total := 0.0
	var gear := get_gear(hero_id)
	for slot in _gear_cfg().get("slots", []):
		if typeof(slot) != TYPE_DICTIONARY:
			continue
		if str(slot.get("stat", "")) != stat:
			continue
		var lv := int(gear.get(str(slot.get("id", "")), 0))
		total += float(slot.get("bonus_per_level", 0.04)) * float(lv)
	return total


func total_gear_levels(hero_id: String) -> int:
	var total := 0
	var gear := get_gear(hero_id)
	for sid in gear:
		total += int(gear[sid])
	return total


func gear_upgrade_cost(hero_id: String, slot_id: String) -> Dictionary:
	var lv := get_gear_level(hero_id, slot_id)
	var base: Dictionary = _gear_cfg().get("upgrade_cost", {}) if typeof(_gear_cfg().get("upgrade_cost", {})) == TYPE_DICTIONARY else {}
	var growth := float(_gear_cfg().get("cost_growth", 1.35))
	var mult := pow(growth, float(lv))
	var out := {}
	for rid in base:
		out[str(rid)] = float(base[rid]) * mult
	return out


func can_upgrade_gear(hero_id: String, slot_id: String, resources: Dictionary) -> Dictionary:
	var result := {"ok": false, "reason": ""}
	if not is_owned(hero_id):
		result.reason = "尚未拥有该英雄"
		return result
	var slot := gear_slot_def(slot_id)
	if slot.is_empty():
		result.reason = "未知装备栏"
		return result
	var max_lv := int(_gear_cfg().get("max_level", 10))
	if get_gear_level(hero_id, slot_id) >= max_lv:
		result.reason = "装备已满级"
		return result
	var cost := gear_upgrade_cost(hero_id, slot_id)
	for rid in cost:
		if float(resources.get(rid, 0.0)) + 0.001 < float(cost[rid]):
			result.reason = "资源不足"
			return result
	result.ok = true
	return result


func upgrade_gear(hero_id: String, slot_id: String, resources: Dictionary) -> bool:
	var gate := can_upgrade_gear(hero_id, slot_id, resources)
	if not bool(gate.get("ok", false)):
		log_message.emit(str(gate.get("reason", "无法强化装备")))
		return false
	var cost := gear_upgrade_cost(hero_id, slot_id)
	for rid in cost:
		resources[rid] = float(resources.get(rid, 0.0)) - float(cost[rid])
	var gear := get_gear(hero_id)
	gear[slot_id] = int(gear.get(slot_id, 0)) + 1
	var h: Dictionary = owned[hero_id]
	h["gear"] = gear
	owned[hero_id] = h
	var slot := gear_slot_def(slot_id)
	log_message.emit("%s 的%s强化至 %d 级" % [hero_name(hero_id), str(slot.get("name_zh", slot_id)), int(gear[slot_id])])
	changed.emit()
	return true

func level_up_cost(hero_id: String) -> int:
	var level := get_level(hero_id)
	return int(_prog("level_cost_base", 20)) + int(_prog("level_cost_per_level", 12)) * (level - 1)


func can_level_up(hero_id: String) -> Dictionary:
	var result := {"ok": false, "reason": ""}
	if not owned.has(hero_id):
		result.reason = "尚未拥有该英雄"
		return result
	var level := get_level(hero_id)
	if level >= max_level():
		result.reason = "已达最高等级"
		return result
	if level >= level_cap_for_stars(get_stars(hero_id)):
		result.reason = "需要先升星才能继续升级"
		return result
	if hero_xp + 0.001 < float(level_up_cost(hero_id)):
		result.reason = "英雄经验不足"
		return result
	result.ok = true
	return result


func level_up(hero_id: String) -> bool:
	var gate := can_level_up(hero_id)
	if not bool(gate.ok):
		log_message.emit(str(gate.reason))
		return false
	hero_xp -= float(level_up_cost(hero_id))
	owned[hero_id]["level"] = get_level(hero_id) + 1
	log_message.emit("%s 升到 %d 级" % [hero_name(hero_id), get_level(hero_id)])
	changed.emit()
	return true


func star_up_cost(hero_id: String) -> int:
	var stars := get_stars(hero_id)
	var costs: Array = cfg.get("progression", {}).get("star_shard_costs", [10, 20, 40, 80])
	if stars < 1 or stars > costs.size():
		return -1
	return int(costs[stars - 1])


func can_star_up(hero_id: String) -> Dictionary:
	var result := {"ok": false, "reason": ""}
	if not owned.has(hero_id):
		result.reason = "尚未拥有该英雄"
		return result
	if get_stars(hero_id) >= max_stars():
		result.reason = "已达最高星级"
		return result
	var cost := star_up_cost(hero_id)
	if get_shards(hero_id) < cost:
		result.reason = "碎片不足（%d/%d）" % [get_shards(hero_id), cost]
		return result
	result.ok = true
	return result


func star_up(hero_id: String) -> bool:
	var gate := can_star_up(hero_id)
	if not bool(gate.ok):
		log_message.emit(str(gate.reason))
		return false
	owned[hero_id]["shards"] = get_shards(hero_id) - star_up_cost(hero_id)
	owned[hero_id]["stars"] = get_stars(hero_id) + 1
	log_message.emit("%s 升到 %d 星" % [hero_name(hero_id), get_stars(hero_id)])
	changed.emit()
	return true


func hero_name(hero_id: String) -> String:
	return str(get_def(hero_id).get("name_zh", hero_id))


# ---------------------------------------------------------------- recruitment

func recruit_cost() -> int:
	return int(cfg.get("recruitment", {}).get("ticket_cost", 1))


func can_recruit() -> bool:
	return tickets >= recruit_cost()


## Simplified single recruitment entry. Returns a result dictionary:
## { ok, hero_id, is_new, shards, rarity }
func recruit() -> Dictionary:
	if not can_recruit():
		log_message.emit("招募券不足")
		return {"ok": false, "reason": "招募券不足"}
	tickets -= recruit_cost()
	hero_recruited.emit()
	var weights: Dictionary = cfg.get("recruitment", {}).get("weights", {"rare": 70, "epic": 25, "legendary": 5})
	var total := 0.0
	for r in weights:
		total += float(weights[r])
	var roll := _rng.randf() * total
	var rarity := "rare"
	for r in ["rare", "epic", "legendary"]:
		if not weights.has(r):
			continue
		roll -= float(weights[r])
		if roll <= 0.0:
			rarity = r
			break
	var pool: Array = []
	for def in defs:
		if str(def.get("rarity", "")) == rarity:
			pool.append(str(def.get("id", "")))
	if pool.is_empty():
		for def in defs:
			pool.append(str(def.get("id", "")))
	var hero_id := str(pool[_rng.randi_range(0, pool.size() - 1)])
	var result := {"ok": true, "hero_id": hero_id, "is_new": false, "shards": 0, "rarity": str(get_def(hero_id).get("rarity", rarity))}
	if owned.has(hero_id):
		var shards := int(cfg.get("recruitment", {}).get("duplicate_shards", {}).get(result.rarity, 5))
		owned[hero_id]["shards"] = get_shards(hero_id) + shards
		result.shards = shards
		log_message.emit("招募到重复的 %s，转化为碎片 ×%d" % [hero_name(hero_id), shards])
	else:
		_grant_hero(hero_id)
		result.is_new = true
		log_message.emit("招募到新英雄：%s" % hero_name(hero_id))
		if formation_count() < SLOT_COUNT:
			auto_formation()
	changed.emit()
	return result


# ---------------------------------------------------------------- formation

static func slot_row(slot: int) -> String:
	return "front" if FRONT_SLOTS.has(slot) else "back"


func formation_count() -> int:
	var n := 0
	for hid in formation:
		if str(hid) != "":
			n += 1
	return n


func slot_of(hero_id: String) -> int:
	return formation.find(hero_id)


## Places a hero in a slot. If the hero is already placed elsewhere the two swap.
func set_slot(slot: int, hero_id: String) -> bool:
	if slot < 0 or slot >= SLOT_COUNT:
		return false
	if hero_id != "" and not owned.has(hero_id):
		return false
	if hero_id != "" and GameSession.world != null and GameSession.world.is_hero_occupied(hero_id):
		log_message.emit("该英雄正在出征，无法编入探险队")
		return false
	var previous := str(formation[slot])
	if hero_id != "":
		var other := slot_of(hero_id)
		if other >= 0 and other != slot:
			formation[other] = previous
	formation[slot] = hero_id
	changed.emit()
	return true


func clear_slot(slot: int) -> void:
	if slot >= 0 and slot < SLOT_COUNT:
		formation[slot] = ""
		changed.emit()


## Fills the formation with the strongest owned heroes, preferring each hero's preferred row.
func auto_formation() -> void:
	formation = ["", "", "", "", ""]
	var ids := owned_ids()
	var free_front: Array = FRONT_SLOTS.duplicate()
	var free_back: Array = BACK_SLOTS.duplicate()
	var leftover: Array = []
	for hid in ids:
		var id := str(hid)
		if GameSession.world != null and GameSession.world.is_hero_occupied(id):
			continue
		if free_front.is_empty() and free_back.is_empty():
			break
		var pref := str(get_def(id).get("preferred_row", "front"))
		if pref == "front" and not free_front.is_empty():
			formation[free_front.pop_front()] = id
		elif pref == "back" and not free_back.is_empty():
			formation[free_back.pop_front()] = id
		else:
			leftover.append(id)
	for hid in leftover:
		if not free_front.is_empty():
			formation[free_front.pop_front()] = str(hid)
		elif not free_back.is_empty():
			formation[free_back.pop_front()] = str(hid)
	changed.emit()


func formation_power() -> int:
	var total := 0
	for hid in formation:
		if str(hid) != "":
			total += power_of(str(hid))
	return total


# ---------------------------------------------------------------- stages

func next_stage() -> int:
	return mini(highest_cleared + 1, stage_count())


func all_stages_cleared() -> bool:
	return highest_cleared >= stage_count()


func _expl(key: String, fallback: float) -> float:
	return float(cfg.get("exploration", {}).get(key, fallback))


## Enemy units for a stage. Layout: up to 2 front, rest back.
func stage_enemies(stage: int) -> Array:
	var enemies: Array = []
	var count := 3 if stage < 4 else (4 if stage < 10 else 5)
	var hp := _expl("enemy_hp_base", 150) * pow(_expl("enemy_hp_growth", 1.11), float(stage - 1))
	var atk := _expl("enemy_attack_base", 15) * pow(_expl("enemy_attack_growth", 1.10), float(stage - 1))
	var dfs := _expl("enemy_defense_base", 4) * pow(_expl("enemy_defense_growth", 1.06), float(stage - 1))
	var names := ["雪原流寇", "冻土掠夺者", "冰原野兽", "寒风匪徒", "荒原猎手"]
	var classes := ["infantry", "lancer", "marksman", "infantry", "marksman"]
	for i in count:
		var front := i < 2
		enemies.append({
			"id": "enemy_%d" % i,
			"name": names[(stage + i) % names.size()],
			"troop_class": classes[i % classes.size()],
			"row": "front" if front else "back",
			"slot": i if front else i,
			"hp": hp * (1.15 if front else 0.85),
			"attack": atk * (0.9 if front else 1.1),
			"defense": dfs * (1.2 if front else 0.8),
			"attack_interval": 1.2,
			"skills": [],
		})
	return enemies


func stage_enemy_power(stage: int) -> int:
	var total := 0.0
	for e in stage_enemies(stage):
		total += float(e.hp) * 0.2 + float(e.attack) * 2.0 + float(e.defense)
	return int(round(total))


func stage_reward(stage: int) -> Dictionary:
	var reward := {
		"hero_xp": int(_expl("reward_hero_xp_base", 30) + _expl("reward_hero_xp_per_stage", 10) * float(stage - 1)),
		"food": int(_expl("reward_food_base", 20) + _expl("reward_food_per_stage", 5) * float(stage - 1)),
		"tickets": 0,
	}
	var every := int(_expl("ticket_every_stages", 3))
	if every > 0 and stage % every == 0:
		reward.tickets = 1
	return reward


## Builds a battle for the next stage. Returns null when not possible.
func create_battle() -> ExplorationBattle:
	if all_stages_cleared() or formation_count() == 0:
		return null
	for hid in formation:
		var id := str(hid)
		if id != "" and GameSession.world != null and GameSession.world.is_hero_occupied(id):
			log_message.emit("有英雄正在出征，无法开始探险")
			return null
	var allies: Array = []
	for slot in SLOT_COUNT:
		var hid := str(formation[slot])
		if hid == "":
			continue
		var def := get_def(hid)
		var s := stats_for(hid, get_level(hid), get_stars(hid))
		var skills: Array = []
		var smult := skill_multiplier(hid)
		for sk in def.get("skills", []):
			var copy: Dictionary = (sk as Dictionary).duplicate(true)
			copy["power"] = float(copy.get("power", 1.0)) * smult
			skills.append(copy)
		allies.append({
			"id": hid,
			"name": hero_name(hid),
			"troop_class": str(def.get("troop_class", "infantry")),
			"row": slot_row(slot),
			"slot": slot,
			"hp": float(s.hp),
			"attack": float(s.attack),
			"defense": float(s.defense),
			"attack_interval": float(def.get("attack_interval", 1.1)),
			"skills": skills,
		})
	var stage := next_stage()
	var battle := ExplorationBattle.new()
	battle.setup(stage, allies, stage_enemies(stage), float(cfg.get("battle", {}).get("max_seconds", 60.0)), float(cfg.get("battle", {}).get("step_seconds", 0.1)))
	return battle


## Applies the result of a finished battle for the given stage.
func apply_battle_result(stage: int, victory: bool) -> Dictionary:
	if not victory or stage != highest_cleared + 1:
		return {}
	highest_cleared = stage
	stage_cleared.emit(stage)
	var reward := stage_reward(stage)
	hero_xp += float(reward.hero_xp)
	tickets += int(reward.tickets)
	log_message.emit("探险第 %d 关通过" % stage)
	changed.emit()
	return reward



func _sweep_cfg(key: String, fallback: float) -> float:
	return float(cfg.get("sweep", {}).get(key, fallback))


func daily_sweep_limit() -> int:
	return int(_sweep_cfg("daily_limit", 5))


func sweep_remaining() -> int:
	_ensure_sweep_day()
	return maxi(0, daily_sweep_limit() - sweep_used)


func _ensure_sweep_day() -> void:
	var day := GameClock.get_day()
	if day != sweep_day:
		sweep_day = day
		sweep_used = 0


func can_sweep() -> Dictionary:
	var result := {"ok": false, "reason": ""}
	_ensure_sweep_day()
	if highest_cleared <= 0:
		result.reason = "尚未通关任何关卡"
		return result
	if sweep_remaining() <= 0:
		result.reason = "今日扫荡次数已用完"
		return result
	result.ok = true
	return result


## Sweep the highest cleared stage for partial rewards. Counts toward daily intel.
func sweep() -> Dictionary:
	var gate := can_sweep()
	if not bool(gate.get("ok", false)):
		log_message.emit(str(gate.get("reason", "无法扫荡")))
		return {}
	var stage := highest_cleared
	var full := stage_reward(stage)
	var ratio := _sweep_cfg("reward_ratio", 0.5)
	var reward := {
		"hero_xp": int(floor(float(full.get("hero_xp", 0)) * ratio)),
		"food": int(floor(float(full.get("food", 0)) * ratio)),
		"tickets": 1 if int(full.get("tickets", 0)) > 0 and ratio >= 0.5 else 0,
		"stage": stage,
	}
	hero_xp += float(reward.hero_xp)
	tickets += int(reward.tickets)
	sweep_used += 1
	log_message.emit("扫荡第 %d 关" % stage)
	changed.emit()
	return reward


# ---------------------------------------------------------------- idle rewards

func tick(_delta_sim: float) -> void:
	# Idle rewards are advanced from GameSession with real elapsed time.
	pass


## Adds real elapsed seconds to the idle timer (offline, or running at any speed).
func add_offline_seconds(seconds: float) -> void:
	if highest_cleared <= 0:
		return
	idle_seconds = minf(idle_cap(), maxf(0.0, idle_seconds) + maxf(0.0, seconds))


func _idle(key: String, fallback: float) -> float:
	return float(cfg.get("idle", {}).get(key, fallback))


func idle_pending() -> Dictionary:
	var hours := idle_seconds / 3600.0
	var stage := float(highest_cleared)
	var reward := {"hero_xp": 0, "food": 0, "wood": 0, "tickets": 0}
	if highest_cleared <= 0:
		return reward
	reward.hero_xp = int(floor((_idle("hero_xp_base_per_hour", 40) + _idle("hero_xp_per_stage_per_hour", 12) * stage) * hours))
	reward.food = int(floor((_idle("food_base_per_hour", 30) + _idle("food_per_stage_per_hour", 6) * stage) * hours))
	reward.wood = int(floor((_idle("wood_base_per_hour", 30) + _idle("wood_per_stage_per_hour", 6) * stage) * hours))
	var every := _idle("ticket_every_seconds", 7200)
	if every > 0.0:
		reward.tickets = int(floor(idle_seconds / every))
	return reward


func can_claim_idle() -> bool:
	if highest_cleared <= 0:
		return false
	if idle_seconds < _idle("min_claim_seconds", 60):
		return false
	var p := idle_pending()
	return int(p.hero_xp) + int(p.food) + int(p.wood) + int(p.tickets) > 0


func claim_idle() -> Dictionary:
	if not can_claim_idle():
		return {}
	var reward := idle_pending()
	hero_xp += float(reward.hero_xp)
	tickets += int(reward.tickets)
	idle_seconds = 0.0
	idle_claimed.emit()
	log_message.emit("领取挂机奖励")
	changed.emit()
	return reward
