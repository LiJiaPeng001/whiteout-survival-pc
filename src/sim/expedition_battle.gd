class_name ExpeditionBattle
extends RefCounted
## Simplified turn-based expedition combat with troop-class counters.
## Produces a battle report dictionary; no realtime presentation.

const CLASSES: Array[String] = ["infantry", "lancer", "marksman"]
const TIERS: Array[String] = ["t1", "t2", "t3"]


## attacker/defender: composition dicts keyed infantry_t1 etc.
## bonuses: {attack_mult, defense_mult, lethality_mult, wound_reduce}
## cfg: troops.json root (counters, battle, tiers)
static func resolve(attacker: Dictionary, defender: Dictionary, bonuses: Dictionary, cfg: Dictionary) -> Dictionary:
	var atk := _build_side(attacker, cfg, bonuses, "我军")
	var def := _build_side(defender, cfg, {}, "敌军")
	var rounds: Array = []
	var max_rounds := int(cfg.get("battle", {}).get("max_rounds", 12)) if typeof(cfg.get("battle", {})) == TYPE_DICTIONARY else 12
	var wound_ratio := float(cfg.get("battle", {}).get("wound_ratio", 0.55)) if typeof(cfg.get("battle", {})) == TYPE_DICTIONARY else 0.55
	wound_ratio = clampf(wound_ratio * (1.0 - float(bonuses.get("wound_reduce", 0.0))), 0.15, 0.9)
	var victory := false
	var reason := ""
	for round_i in range(1, max_rounds + 1):
		if _side_alive(atk) <= 0.0:
			reason = "我军溃败"
			break
		if _side_alive(def) <= 0.0:
			victory = true
			reason = "敌军歼灭"
			break
		var events: Array = []
		_exchange(atk, def, cfg, events)
		_exchange(def, atk, cfg, events)
		rounds.append({"round": round_i, "events": events})
		if _side_alive(def) <= 0.0:
			victory = true
			reason = "敌军歼灭"
			break
		if _side_alive(atk) <= 0.0:
			reason = "我军溃败"
			break
	if reason.is_empty():
		# Timeout: higher remaining power wins.
		victory = _side_alive(atk) >= _side_alive(def)
		reason = "激战结束" if victory else "久攻不下"

	var atk_losses := _losses_from(attacker, atk)
	var def_losses := _losses_from(defender, def)
	var surviving := {}
	var wounded := {}
	var dead := {}
	for key in attacker:
		var start_n := int(attacker[key])
		var lost := int(atk_losses.get(key, 0))
		var remain := maxi(0, start_n - lost)
		if remain > 0:
			surviving[key] = remain
		var w := int(round(float(lost) * wound_ratio))
		var d := lost - w
		if w > 0:
			wounded[key] = w
		if d > 0:
			dead[key] = d

	return {
		"victory": victory,
		"reason": reason,
		"rounds": rounds,
		"attacker_start": attacker.duplicate(true),
		"defender_start": defender.duplicate(true),
		"attacker_surviving": surviving,
		"attacker_wounded": wounded,
		"attacker_dead": dead,
		"defender_losses": def_losses,
		"attacker_power_left": _side_alive(atk),
		"defender_power_left": _side_alive(def),
	}


static func _build_side(composition: Dictionary, cfg: Dictionary, bonuses: Dictionary, label: String) -> Dictionary:
	var units: Dictionary = {}
	for key in composition:
		var n := int(composition[key])
		if n <= 0:
			continue
		var parts := _split_key(str(key))
		if parts.is_empty():
			continue
		var tier_def := _tier_def(cfg, parts[1])
		var attack := float(tier_def.get("attack", 10)) * (1.0 + float(bonuses.get("attack_mult", 0.0)))
		var defense := float(tier_def.get("defense", 8)) * (1.0 + float(bonuses.get("defense_mult", 0.0)))
		var lethality := float(tier_def.get("lethality", 5)) * (1.0 + float(bonuses.get("lethality_mult", 0.0)))
		var hp := float(tier_def.get("hp", 40)) * (1.0 + float(bonuses.get("hp_mult", 0.0)))
		units[str(key)] = {
			"key": str(key),
			"troop_class": parts[0],
			"tier": parts[1],
			"count": float(n),
			"attack": attack,
			"defense": defense,
			"lethality": lethality,
			"hp": hp,
			"label": label,
		}
	return units


static func _exchange(src: Dictionary, dst: Dictionary, cfg: Dictionary, events: Array) -> void:
	for key in src.keys():
		var u: Dictionary = src[key]
		if float(u.get("count", 0.0)) <= 0.0:
			continue
		var target_key := _pick_target(str(u.get("troop_class", "")), dst, cfg)
		if target_key.is_empty() or not dst.has(target_key):
			continue
		var target: Dictionary = dst[target_key]
		if float(target.get("count", 0.0)) <= 0.0:
			continue
		var counter := _is_counter(str(u.get("troop_class", "")), str(target.get("troop_class", "")), cfg)
		var atk_mult := float(cfg.get("counter_attack_mult", 1.35)) if counter else 1.0
		var def_mult := float(cfg.get("counter_defense_mult", 0.8)) if counter else 1.0
		var raw := float(u.count) * float(u.attack) * atk_mult
		var mitigated := raw / maxf(1.0, float(target.defense) * def_mult)
		var kills := mitigated * (0.35 + float(u.lethality) / 40.0)
		kills = minf(kills, float(target.count))
		if kills <= 0.01:
			continue
		target["count"] = float(target.count) - kills
		dst[target_key] = target
		var tag := "（克制）" if counter else ""
		events.append("%s%s 打击 %s，击溃约 %d 人%s" % [
			str(u.label),
			_unit_zh(cfg, u),
			_unit_zh(cfg, target),
			int(round(kills)),
			tag,
		])


static func _pick_target(attacker_class: String, dst: Dictionary, cfg: Dictionary) -> String:
	var preferred := ""
	var counters: Dictionary = cfg.get("counters", {}) if typeof(cfg.get("counters", {})) == TYPE_DICTIONARY else {}
	if counters.has(attacker_class):
		preferred = str(counters[attacker_class])
	# Prefer counter target, else any living unit.
	var fallback := ""
	for key in dst.keys():
		var u: Dictionary = dst[key]
		if float(u.get("count", 0.0)) <= 0.0:
			continue
		if preferred != "" and str(u.get("troop_class", "")) == preferred:
			return str(key)
		if fallback.is_empty():
			fallback = str(key)
	return fallback


static func _is_counter(attacker_class: String, defender_class: String, cfg: Dictionary) -> bool:
	var counters: Dictionary = cfg.get("counters", {}) if typeof(cfg.get("counters", {})) == TYPE_DICTIONARY else {}
	return str(counters.get(attacker_class, "")) == defender_class


static func _side_alive(side: Dictionary) -> float:
	var total := 0.0
	for key in side:
		total += maxf(0.0, float(side[key].get("count", 0.0)))
	return total


static func _losses_from(start: Dictionary, side_after: Dictionary) -> Dictionary:
	var losses := {}
	for key in start:
		var before := float(int(start[key]))
		var after := 0.0
		if side_after.has(key):
			after = maxf(0.0, float(side_after[key].get("count", 0.0)))
		var lost := int(round(before - after))
		if lost > 0:
			losses[str(key)] = mini(int(start[key]), lost)
	return losses


static func _tier_def(cfg: Dictionary, tier: String) -> Dictionary:
	for item in cfg.get("tiers", []):
		if typeof(item) == TYPE_DICTIONARY and str(item.get("id", "")) == tier:
			return item
	return {}


static func _class_zh(cfg: Dictionary, troop_class: String) -> String:
	var classes: Dictionary = cfg.get("classes", {}) if typeof(cfg.get("classes", {})) == TYPE_DICTIONARY else {}
	var entry: Variant = classes.get(troop_class, {})
	if typeof(entry) == TYPE_DICTIONARY:
		return str(entry.get("name_zh", "未知兵种"))
	return "未知兵种"


static func _unit_zh(cfg: Dictionary, unit: Dictionary) -> String:
	var tier := str(unit.get("tier", ""))
	var index := TIERS.find(tier)
	var tier_name := str(_tier_def(cfg, tier).get("name_zh", ""))
	var class_name_zh := _class_zh(cfg, str(unit.get("troop_class", "")))
	if index < 0:
		return class_name_zh
	return "%d阶%s%s" % [index + 1, tier_name, class_name_zh]


static func _split_key(key: String) -> PackedStringArray:
	var idx := key.rfind("_t")
	if idx <= 0:
		return PackedStringArray()
	var troop_class := key.substr(0, idx)
	var tier := key.substr(idx + 1)
	if troop_class not in CLASSES or tier not in TIERS:
		return PackedStringArray()
	return PackedStringArray([troop_class, tier])
