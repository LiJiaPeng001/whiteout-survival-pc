# class_name declared below; RefCounted sim object owned by GameSession.
class_name TroopForce
extends RefCounted
## Troop training, ready counts, wounded healing and march allocation.

signal changed
signal log_message(text: String)
## Phase 5 quest hook.
signal troops_trained(count: int)

const DATA_PATH := "res://data/troops.json"
const CLASSES: Array[String] = ["infantry", "lancer", "marksman"]
const TIERS: Array[String] = ["t1", "t2", "t3"]

var cfg: Dictionary = {}
## ready[class][tier] -> int
var ready: Dictionary = {}
## wounded[class][tier] -> int (in rest ward)
var wounded: Dictionary = {}
## Training jobs: {id, troop_class, tier, remaining_count, unit_seconds, progress, paid:bool}
var training_queue: Array = []
var _next_job_id: int = 1
var _heal_progress: float = 0.0


func setup_new_game() -> void:
	_load_cfg()
	ready = _empty_matrix()
	wounded = _empty_matrix()
	training_queue.clear()
	_next_job_id = 1
	_heal_progress = 0.0
	var starting: Dictionary = cfg.get("starting", {})
	for key in starting:
		var parts := _split_key(str(key))
		if parts.is_empty():
			continue
		_set_count(ready, parts[0], parts[1], int(starting[key]))
	changed.emit()


func from_dict(data: Dictionary) -> void:
	_load_cfg()
	ready = _empty_matrix()
	wounded = _empty_matrix()
	training_queue.clear()
	_heal_progress = float(data.get("heal_progress", 0.0))
	_next_job_id = int(data.get("next_job_id", 1))
	_read_matrix(ready, data.get("ready", {}))
	_read_matrix(wounded, data.get("wounded", {}))
	var jobs: Variant = data.get("training_queue", [])
	if typeof(jobs) == TYPE_ARRAY:
		for item in jobs:
			if typeof(item) == TYPE_DICTIONARY:
				training_queue.append((item as Dictionary).duplicate(true))
	# Fresh phase-3 saves have no troops section; seed a small starter force once.
	if data.is_empty() or (not data.has("ready") and not data.has("training_queue")):
		var starting: Dictionary = cfg.get("starting", {})
		for key in starting:
			var parts := _split_key(str(key))
			if parts.is_empty():
				continue
			_set_count(ready, parts[0], parts[1], int(starting[key]))
	changed.emit()


func to_dict() -> Dictionary:
	return {
		"ready": _matrix_to_dict(ready),
		"wounded": _matrix_to_dict(wounded),
		"training_queue": training_queue.duplicate(true),
		"next_job_id": _next_job_id,
		"heal_progress": _heal_progress,
	}


func tick(delta: float, rest_ward_level: int) -> void:
	if delta <= 0.0:
		return
	_tick_training(delta)
	_tick_healing(delta, rest_ward_level)


func get_tier_def(tier: String) -> Dictionary:
	for item in cfg.get("tiers", []):
		if typeof(item) == TYPE_DICTIONARY and str(item.get("id", "")) == tier:
			return item
	return {}


func get_class_name_zh(troop_class: String) -> String:
	var classes: Dictionary = cfg.get("classes", {})
	var entry: Variant = classes.get(troop_class, {})
	if typeof(entry) == TYPE_DICTIONARY:
		return str(entry.get("name_zh", "未知兵种"))
	return "未知兵种"


func get_tier_name_zh(tier: String) -> String:
	var def := get_tier_def(tier)
	return str(def.get("name_zh", "未知兵阶"))


func get_tier_label_zh(tier: String) -> String:
	var index := TIERS.find(tier)
	if index < 0:
		return "未知兵阶"
	return "%d阶%s" % [index + 1, get_tier_name_zh(tier)]


func get_unit_name_zh(key: String) -> String:
	var parts := _split_key(key)
	if parts.is_empty():
		return "未知部队"
	return get_tier_label_zh(parts[1]) + get_class_name_zh(parts[0])


func get_ready(troop_class: String, tier: String) -> int:
	return _get_count(ready, troop_class, tier)


func get_wounded(troop_class: String, tier: String) -> int:
	return _get_count(wounded, troop_class, tier)


func total_ready() -> int:
	var total := 0
	for c in CLASSES:
		for t in TIERS:
			total += get_ready(c, t)
	return total


func total_wounded() -> int:
	var total := 0
	for c in CLASSES:
		for t in TIERS:
			total += get_wounded(c, t)
	return total


func infirmary_capacity(rest_ward_level: int) -> int:
	var inf: Dictionary = cfg.get("infirmary", {})
	var level := maxi(1, rest_ward_level)
	return int(inf.get("capacity_base", 30)) + int(inf.get("capacity_per_level", 25)) * (level - 1)


func max_trainable_tier(hearth_level: int) -> String:
	var best := "t1"
	for item in cfg.get("tiers", []):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		if hearth_level >= int(item.get("unlock_hearth", 99)):
			best = str(item.get("id", best))
	return best


func can_train(troop_class: String, tier: String, count: int, hearth_level: int, barracks_level: int, resources: Dictionary) -> Dictionary:
	var result := {"ok": false, "reason": ""}
	if troop_class not in CLASSES:
		result.reason = "未知兵种"
		return result
	if tier not in TIERS:
		result.reason = "未知兵阶"
		return result
	if count <= 0:
		result.reason = "数量无效"
		return result
	if barracks_level < 1:
		result.reason = "兵营未建造"
		return result
	var tier_def := get_tier_def(tier)
	if tier_def.is_empty():
		result.reason = "缺少兵阶数据"
		return result
	if hearth_level < int(tier_def.get("unlock_hearth", 1)):
		result.reason = "需要暖核 %d 级" % int(tier_def.get("unlock_hearth", 1))
		return result
	# Higher tiers also need a barracks level gate (shortened for single-player).
	var tier_index := TIERS.find(tier)
	if barracks_level < tier_index + 1:
		result.reason = "兵营需要 %d 级" % (tier_index + 1)
		return result
	var train_cfg: Dictionary = cfg.get("training", {})
	if training_queue.size() >= int(train_cfg.get("max_queue", 3)):
		result.reason = "训练队列已满"
		return result
	var cost := training_cost(troop_class, tier, count)
	for rid in cost:
		if float(resources.get(rid, 0.0)) + 0.001 < float(cost[rid]):
			result.reason = "资源不足"
			return result
	result.ok = true
	return result


func training_cost(_troop_class: String, tier: String, count: int) -> Dictionary:
	var tier_def := get_tier_def(tier)
	var n := float(maxi(0, count))
	return {
		"food": float(tier_def.get("train_food", 0)) * n,
		"wood": float(tier_def.get("train_wood", 0)) * n,
		"metal": float(tier_def.get("train_metal", 0)) * n,
	}


func start_training(troop_class: String, tier: String, count: int, hearth_level: int, barracks_level: int, resources: Dictionary) -> bool:
	var gate := can_train(troop_class, tier, count, hearth_level, barracks_level, resources)
	if not bool(gate.get("ok", false)):
		_push_log(str(gate.get("reason", "无法训练")))
		return false
	var cost := training_cost(troop_class, tier, count)
	for rid in cost:
		resources[rid] = float(resources.get(rid, 0.0)) - float(cost[rid])
	var tier_def := get_tier_def(tier)
	var job := {
		"id": "train_%d" % _next_job_id,
		"troop_class": troop_class,
		"tier": tier,
		"remaining_count": count,
		"unit_seconds": float(tier_def.get("train_seconds", 5)),
		"progress": 0.0,
	}
	_next_job_id += 1
	training_queue.append(job)
	_push_log("开始训练 %d 名%s%s" % [count, get_tier_name_zh(tier), get_class_name_zh(troop_class)])
	changed.emit()
	return true



func promotion_def(from_tier: String, to_tier: String) -> Dictionary:
	var key := "%s_to_%s" % [from_tier, to_tier]
	var promo: Dictionary = cfg.get("promotion", {})
	var entry: Variant = promo.get(key, {})
	return entry if typeof(entry) == TYPE_DICTIONARY else {}


func can_promote(troop_class: String, from_tier: String, count: int, barracks_level: int, resources: Dictionary) -> Dictionary:
	var result := {"ok": false, "reason": ""}
	if troop_class not in CLASSES:
		result.reason = "未知兵种"
		return result
	var to_tier := ""
	if from_tier == "t1":
		to_tier = "t2"
	elif from_tier == "t2":
		to_tier = "t3"
	else:
		result.reason = "已是最高兵阶"
		return result
	if count <= 0:
		result.reason = "数量无效"
		return result
	if get_ready(troop_class, from_tier) < count:
		result.reason = "可晋升士兵不足"
		return result
	var def := promotion_def(from_tier, to_tier)
	if def.is_empty():
		result.reason = "缺少晋升数据"
		return result
	if barracks_level < int(def.get("barracks_level", 1)):
		result.reason = "兵营需要 %d 级" % int(def.get("barracks_level", 1))
		return result
	var train_cfg: Dictionary = cfg.get("training", {})
	if training_queue.size() >= int(train_cfg.get("max_queue", 3)):
		result.reason = "训练队列已满"
		return result
	for rid in ["food", "wood", "metal"]:
		var need := float(def.get(rid, 0)) * float(count)
		if float(resources.get(rid, 0.0)) + 0.001 < need:
			result.reason = "资源不足"
			return result
	result.ok = true
	result.to_tier = to_tier
	return result


func promote_cost(from_tier: String, to_tier: String, count: int) -> Dictionary:
	var def := promotion_def(from_tier, to_tier)
	var n := float(maxi(0, count))
	return {
		"food": float(def.get("food", 0)) * n,
		"wood": float(def.get("wood", 0)) * n,
		"metal": float(def.get("metal", 0)) * n,
	}


func start_promote(troop_class: String, from_tier: String, count: int, barracks_level: int, resources: Dictionary) -> bool:
	var gate := can_promote(troop_class, from_tier, count, barracks_level, resources)
	if not bool(gate.get("ok", false)):
		_push_log(str(gate.get("reason", "无法晋升")))
		return false
	var to_tier := str(gate.get("to_tier", ""))
	var cost := promote_cost(from_tier, to_tier, count)
	for rid in cost:
		resources[rid] = float(resources.get(rid, 0.0)) - float(cost[rid])
	# Remove from ready immediately so they cannot march while promoting.
	_set_count(ready, troop_class, from_tier, get_ready(troop_class, from_tier) - count)
	var def := promotion_def(from_tier, to_tier)
	var job := {
		"id": "promo_%d" % _next_job_id,
		"kind": "promote",
		"troop_class": troop_class,
		"tier": to_tier,
		"from_tier": from_tier,
		"remaining_count": count,
		"unit_seconds": float(def.get("seconds", 5)),
		"progress": 0.0,
	}
	_next_job_id += 1
	training_queue.append(job)
	_push_log("开始晋升 %d 名%s → %s" % [count, get_tier_name_zh(from_tier) + get_class_name_zh(troop_class), get_tier_name_zh(to_tier)])
	changed.emit()
	return true


## Removes ready troops for a march. composition keys like "infantry_t1".
## Returns the taken composition, or empty if not enough troops.
func take_for_march(composition: Dictionary) -> Dictionary:
	var taken := {}
	for key in composition:
		var need := int(composition[key])
		if need <= 0:
			continue
		var parts := _split_key(str(key))
		if parts.is_empty():
			return {}
		if get_ready(parts[0], parts[1]) < need:
			return {}
	for key in composition:
		var need := int(composition[key])
		if need <= 0:
			continue
		var parts := _split_key(str(key))
		_set_count(ready, parts[0], parts[1], get_ready(parts[0], parts[1]) - need)
		taken[str(key)] = need
	if not taken.is_empty():
		changed.emit()
	return taken


func return_troops(surviving: Dictionary, new_wounded: Dictionary, rest_ward_level: int) -> Dictionary:
	## Adds survivors back to ready; sends wounded to infirmary. Overflow may be lost.
	## Returns {healed_ready_added, wounded_admitted, wounded_lost}.
	var summary := {"ready_added": 0, "wounded_admitted": 0, "wounded_lost": 0}
	for key in surviving:
		var parts := _split_key(str(key))
		if parts.is_empty():
			continue
		var n := maxi(0, int(surviving[key]))
		_set_count(ready, parts[0], parts[1], get_ready(parts[0], parts[1]) + n)
		summary.ready_added += n
	var capacity := infirmary_capacity(rest_ward_level)
	var used := total_wounded()
	var free := maxi(0, capacity - used)
	var pending: Array = []
	for key in new_wounded:
		var parts := _split_key(str(key))
		if parts.is_empty():
			continue
		var n := maxi(0, int(new_wounded[key]))
		if n > 0:
			pending.append({"class": parts[0], "tier": parts[1], "n": n})
	for item in pending:
		var n: int = int(item.n)
		var admit := mini(n, free)
		var lost := n - admit
		if admit > 0:
			_set_count(wounded, str(item["class"]), str(item.tier), get_wounded(str(item["class"]), str(item.tier)) + admit)
			summary.wounded_admitted += admit
			free -= admit
		summary.wounded_lost += lost
	if int(summary.wounded_lost) > 0:
		_push_log("归息所已满，%d 名伤兵无法收治" % int(summary.wounded_lost))
	elif int(summary.wounded_admitted) > 0:
		_push_log("%d 名伤兵进入归息所" % int(summary.wounded_admitted))
	changed.emit()
	return summary


func composition_power(composition: Dictionary) -> float:
	var power := 0.0
	for key in composition:
		var parts := _split_key(str(key))
		if parts.is_empty():
			continue
		var tier_def := get_tier_def(parts[1])
		var n := float(int(composition[key]))
		power += n * (
			float(tier_def.get("attack", 0))
			+ float(tier_def.get("defense", 0))
			+ float(tier_def.get("lethality", 0)) * 0.5
			+ float(tier_def.get("hp", 0)) * 0.15
		)
	return power


func flat_composition() -> Dictionary:
	var out := {}
	for c in CLASSES:
		for t in TIERS:
			var n := get_ready(c, t)
			if n > 0:
				out["%s_%s" % [c, t]] = n
	return out


func _tick_training(delta: float) -> void:
	if training_queue.is_empty():
		return
	var job: Dictionary = training_queue[0]
	var unit := float(job.get("unit_seconds", 5.0))
	var progress := float(job.get("progress", 0.0)) + delta * (1.0 + _research_bonus("train_speed"))
	var finished := 0
	while progress >= unit and int(job.get("remaining_count", 0)) > 0:
		progress -= unit
		job["remaining_count"] = int(job.get("remaining_count", 0)) - 1
		finished += 1
		var tc := str(job.get("troop_class", ""))
		var tier := str(job.get("tier", ""))
		_set_count(ready, tc, tier, get_ready(tc, tier) + 1)
	job["progress"] = progress
	training_queue[0] = job
	if finished > 0:
		var done_label := "晋升完成" if str(job.get("kind", "train")) == "promote" else "训练完成"
		_push_log("%s %d 名%s%s" % [done_label, finished, get_tier_name_zh(str(job.get("tier", ""))), get_class_name_zh(str(job.get("troop_class", "")))])
		if str(job.get("kind", "train")) != "promote":
			troops_trained.emit(finished)
		changed.emit()
	if int(job.get("remaining_count", 0)) <= 0:
		training_queue.remove_at(0)
		changed.emit()


func _tick_healing(delta: float, rest_ward_level: int) -> void:
	if total_wounded() <= 0 or rest_ward_level < 1:
		_heal_progress = 0.0
		return
	var inf: Dictionary = cfg.get("infirmary", {})
	var need := float(inf.get("heal_seconds_per_troop", 3.0))
	# Higher ward levels heal a bit faster.
	need = maxf(0.8, need / (1.0 + 0.12 * float(rest_ward_level - 1)))
	_heal_progress += delta * (1.0 + _research_bonus("heal_speed"))
	var healed_any := false
	while _heal_progress >= need and total_wounded() > 0:
		_heal_progress -= need
		var target := _pick_wounded()
		if target.is_empty():
			break
		var tc: String = str(target.troop_class)
		var tier: String = str(target.tier)
		_set_count(wounded, tc, tier, get_wounded(tc, tier) - 1)
		_set_count(ready, tc, tier, get_ready(tc, tier) + 1)
		healed_any = true
	if healed_any:
		changed.emit()


func _pick_wounded() -> Dictionary:
	# Heal higher tiers first.
	var rev := TIERS.duplicate()
	rev.reverse()
	for t in rev:
		for c in CLASSES:
			if get_wounded(c, t) > 0:
				return {"troop_class": c, "tier": t}
	return {}


func _research_bonus(effect: String) -> float:
	if GameSession.research == null:
		return 0.0
	return GameSession.research.bonus(effect)


func _load_cfg() -> void:
	if not FileAccess.file_exists(DATA_PATH):
		push_error("Missing troops data: %s" % DATA_PATH)
		cfg = {}
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	cfg = parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _empty_matrix() -> Dictionary:
	var m := {}
	for c in CLASSES:
		m[c] = {}
		for t in TIERS:
			m[c][t] = 0
	return m


func _get_count(matrix: Dictionary, troop_class: String, tier: String) -> int:
	var row: Variant = matrix.get(troop_class, {})
	if typeof(row) != TYPE_DICTIONARY:
		return 0
	return int(row.get(tier, 0))


func _set_count(matrix: Dictionary, troop_class: String, tier: String, value: int) -> void:
	if not matrix.has(troop_class) or typeof(matrix[troop_class]) != TYPE_DICTIONARY:
		matrix[troop_class] = {}
	matrix[troop_class][tier] = maxi(0, value)


func _matrix_to_dict(matrix: Dictionary) -> Dictionary:
	var out := {}
	for c in CLASSES:
		out[c] = {}
		for t in TIERS:
			out[c][t] = _get_count(matrix, c, t)
	return out


func _read_matrix(target: Dictionary, data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	for c in data:
		var row: Variant = data[c]
		if typeof(row) != TYPE_DICTIONARY:
			continue
		for t in row:
			_set_count(target, str(c), str(t), int(row[t]))


func _split_key(key: String) -> PackedStringArray:
	# infantry_t1 / lancer_t2
	var idx := key.rfind("_t")
	if idx <= 0:
		return PackedStringArray()
	var troop_class := key.substr(0, idx)
	var tier := key.substr(idx + 1)
	if troop_class not in CLASSES or tier not in TIERS:
		return PackedStringArray()
	return PackedStringArray([troop_class, tier])


func _push_log(text: String) -> void:
	log_message.emit(text)
