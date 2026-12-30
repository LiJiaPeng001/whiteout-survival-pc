class_name ResearchLab
extends RefCounted
## Phase 5 research: three simplified trees (development, economy, battle).
## One research job at a time. Tech level is capped by the study hall level.

signal changed
signal log_message(text: String)
signal research_completed(tech_id: String, level: int)

const DATA_PATH := "res://data/research.json"
const TREE_IDS: Array[String] = ["development", "economy", "battle"]

var cfg: Dictionary = {}
var techs: Array = []
var _by_id: Dictionary = {}
## tech id -> completed level
var levels: Dictionary = {}
## Active job: {tech_id, to_level, remaining, total} or empty.
var active: Dictionary = {}


func _init() -> void:
	_load()


func _load() -> void:
	cfg = {}
	techs.clear()
	_by_id.clear()
	if not FileAccess.file_exists(DATA_PATH):
		push_error("Missing research data: %s" % DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	cfg = parsed
	for item in cfg.get("techs", []):
		if typeof(item) == TYPE_DICTIONARY:
			techs.append(item)
			_by_id[str(item.get("id", ""))] = item


func setup_new_game() -> void:
	_load()
	levels.clear()
	active.clear()
	changed.emit()


func from_dict(data: Dictionary) -> void:
	_load()
	levels.clear()
	active.clear()
	var saved: Variant = data.get("levels", {})
	if typeof(saved) == TYPE_DICTIONARY:
		for id in saved:
			if _by_id.has(str(id)):
				levels[str(id)] = clampi(int(saved[id]), 0, max_level(str(id)))
	var job: Variant = data.get("active", {})
	if typeof(job) == TYPE_DICTIONARY and _by_id.has(str((job as Dictionary).get("tech_id", ""))):
		active = (job as Dictionary).duplicate(true)
	changed.emit()


func to_dict() -> Dictionary:
	return {
		"levels": levels.duplicate(true),
		"active": active.duplicate(true),
	}


func building_id() -> String:
	return str(cfg.get("building_id", "study_hall"))


func hall_level(city: CitySim) -> int:
	if city == null:
		return 0
	var b := city.get_building(building_id())
	if b.is_empty() or not bool(b.get("built", false)):
		return 0
	return int(b.get("level", 1))


func get_tech(tech_id: String) -> Dictionary:
	return _by_id.get(tech_id, {})


func techs_in_tree(tree: String) -> Array:
	var out: Array = []
	for t in techs:
		if str(t.get("tree", "")) == tree:
			out.append(t)
	return out


func tree_name_zh(tree: String) -> String:
	for t in cfg.get("trees", []):
		if typeof(t) == TYPE_DICTIONARY and str(t.get("id", "")) == tree:
			return str(t.get("name_zh", "未知"))
	return "未知"


func tech_name_zh(tech_id: String) -> String:
	return str(get_tech(tech_id).get("name_zh", "未知研究"))


func get_level(tech_id: String) -> int:
	return int(levels.get(tech_id, 0))


func max_level(tech_id: String) -> int:
	return int(get_tech(tech_id).get("max_level", 1))


func total_levels() -> int:
	var total := 0
	for id in levels:
		total += int(levels[id])
	return total


func effect_name_zh(effect: String) -> String:
	var effects: Dictionary = cfg.get("effects", {})
	var e: Variant = effects.get(effect, {})
	if typeof(e) == TYPE_DICTIONARY:
		return str(e.get("name_zh", "效果"))
	return "效果"


func effect_kind(effect: String) -> String:
	var effects: Dictionary = cfg.get("effects", {})
	var e: Variant = effects.get(effect, {})
	if typeof(e) == TYPE_DICTIONARY:
		return str(e.get("kind", "percent"))
	return "percent"


## Total bonus for an effect id across all completed tech levels.
func bonus(effect: String) -> float:
	var total := 0.0
	for t in techs:
		if str(t.get("effect", "")) == effect:
			total += float(t.get("per_level", 0.0)) * float(get_level(str(t.get("id", ""))))
	return total


func effect_text(tech_id: String, level: int) -> String:
	var t := get_tech(tech_id)
	var effect := str(t.get("effect", ""))
	var value := float(t.get("per_level", 0.0)) * float(level)
	if effect_kind(effect) == "flat":
		return "%s +%d" % [effect_name_zh(effect), int(round(value))]
	return "%s +%d%%" % [effect_name_zh(effect), int(round(value * 100.0))]


func cost_for(tech_id: String, level: int) -> Dictionary:
	var t := get_tech(tech_id)
	var base: Dictionary = t.get("cost", {}) if typeof(t.get("cost", {})) == TYPE_DICTIONARY else {}
	var growth := float(t.get("cost_growth", 1.6))
	var scale := pow(growth, float(maxi(0, level - 1)))
	var out := {}
	for rid in ["food", "wood", "fuel", "metal"]:
		out[rid] = float(floor(float(base.get(rid, 0)) * scale))
	return out


func seconds_for(tech_id: String, level: int) -> float:
	var t := get_tech(tech_id)
	var base := float(t.get("base_seconds", 20)) + float(t.get("seconds_per_level", 15)) * float(maxi(0, level - 1))
	return base / (1.0 + bonus("research_speed"))


func missing_requirements(tech_id: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var t := get_tech(tech_id)
	for req in t.get("requires", []):
		if typeof(req) != TYPE_DICTIONARY:
			continue
		var rid := str(req.get("id", ""))
		var need := int(req.get("level", 1))
		if get_level(rid) < need:
			out.append("%s %d 级" % [tech_name_zh(rid), need])
	return out


func can_research(tech_id: String, city: CitySim) -> Dictionary:
	var result := {"ok": false, "reason": ""}
	var t := get_tech(tech_id)
	if t.is_empty():
		result.reason = "找不到这项研究"
		return result
	var hall := hall_level(city)
	if hall < 1:
		result.reason = "需要先建造研习所"
		return result
	if not active.is_empty():
		result.reason = "已有研究进行中"
		return result
	var level := get_level(tech_id)
	if level >= max_level(tech_id):
		result.reason = "已达最高等级"
		return result
	var next := level + 1
	var need_hall := maxi(int(t.get("hall_level", 1)), next)
	if hall < need_hall:
		result.reason = "需要研习所 %d 级" % need_hall
		return result
	var missing := missing_requirements(tech_id)
	if not missing.is_empty():
		result.reason = "前置：" + "、".join(missing)
		return result
	var cost := cost_for(tech_id, next)
	for rid in cost:
		if float(city.resources.get(rid, 0.0)) + 0.001 < float(cost[rid]):
			result.reason = "资源不足"
			return result
	result.ok = true
	return result


func start_research(tech_id: String, city: CitySim) -> bool:
	var gate := can_research(tech_id, city)
	if not bool(gate.get("ok", false)):
		log_message.emit(str(gate.get("reason", "无法研究")))
		return false
	var next := get_level(tech_id) + 1
	var cost := cost_for(tech_id, next)
	for rid in cost:
		city.resources[rid] = float(city.resources.get(rid, 0.0)) - float(cost[rid])
	var seconds := seconds_for(tech_id, next)
	active = {"tech_id": tech_id, "to_level": next, "remaining": seconds, "total": seconds}
	log_message.emit("开始研究：%s %d 级" % [tech_name_zh(tech_id), next])
	city.changed.emit()
	changed.emit()
	return true


func cancel_research(city: CitySim) -> void:
	if active.is_empty():
		return
	var tech_id := str(active.get("tech_id", ""))
	var cost := cost_for(tech_id, int(active.get("to_level", 1)))
	if city != null:
		for rid in cost:
			city.resources[rid] = float(city.resources.get(rid, 0.0)) + float(cost[rid]) * 0.5
		city.changed.emit()
	log_message.emit("取消研究：%s（返还一半资源）" % tech_name_zh(tech_id))
	active.clear()
	changed.emit()


func tick(delta: float) -> void:
	if delta <= 0.0 or active.is_empty():
		return
	var remaining := float(active.get("remaining", 0.0)) - delta
	if remaining > 0.0:
		active["remaining"] = remaining
		return
	var tech_id := str(active.get("tech_id", ""))
	var to_level := int(active.get("to_level", get_level(tech_id) + 1))
	levels[tech_id] = to_level
	active.clear()
	log_message.emit("研究完成：%s %d 级（%s）" % [tech_name_zh(tech_id), to_level, effect_text(tech_id, to_level)])
	research_completed.emit(tech_id, to_level)
	changed.emit()
