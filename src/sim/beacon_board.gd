# class_name declared below; RefCounted sim object owned by GameSession.
class_name BeaconBoard
extends RefCounted
## Daily frost-beacon intel missions. Single-player only.

signal changed
signal log_message(text: String)
signal reward_granted(reward: Dictionary)

const DATA_PATH := "res://data/beacon.json"

var cfg: Dictionary = {}
var day: int = 1
var active: Array = []
var counters: Dictionary = {}
var claimed: Dictionary = {}


func setup_new_game() -> void:
	_load()
	day = GameClock.get_day()
	counters.clear()
	claimed.clear()
	_roll_missions()
	changed.emit()


func from_dict(data: Dictionary) -> void:
	_load()
	day = int(data.get("day", GameClock.get_day()))
	counters = _int_dict(data.get("counters", {}))
	claimed = _bool_dict(data.get("claimed", {}))
	active.clear()
	var saved: Variant = data.get("active", [])
	if typeof(saved) == TYPE_ARRAY and not (saved as Array).is_empty():
		for item in saved:
			if typeof(item) == TYPE_DICTIONARY:
				active.append((item as Dictionary).duplicate(true))
	else:
		_roll_missions()
	_ensure_day()
	changed.emit()


func to_dict() -> Dictionary:
	return {
		"day": day,
		"active": active.duplicate(true),
		"counters": counters.duplicate(true),
		"claimed": claimed.duplicate(true),
	}


func tick(_delta: float) -> void:
	_ensure_day()


func is_unlocked(hearth_level: int) -> bool:
	return hearth_level >= int(cfg.get("unlock_hearth_level", 2))


func record(metric: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	_ensure_day()
	counters[metric] = int(counters.get(metric, 0)) + amount
	changed.emit()


func progress_of(mission: Dictionary) -> int:
	return int(counters.get(str(mission.get("metric", "")), 0))


func is_complete(mission: Dictionary) -> bool:
	return progress_of(mission) >= int(mission.get("target", 1))


func is_claimed(mission_id: String) -> bool:
	return bool(claimed.get(mission_id, false))


func can_claim(mission_id: String) -> bool:
	var m := _find(mission_id)
	if m.is_empty() or is_claimed(mission_id):
		return false
	return is_complete(m)


func claim(mission_id: String) -> Dictionary:
	if not can_claim(mission_id):
		return {}
	var m := _find(mission_id)
	claimed[mission_id] = true
	var reward: Dictionary = (m.get("reward", {}) as Dictionary).duplicate(true) if typeof(m.get("reward", {})) == TYPE_DICTIONARY else {}
	reward_granted.emit(reward)
	log_message.emit("领取情报奖励：%s" % str(m.get("name_zh", mission_id)))
	changed.emit()
	return reward


func _ensure_day() -> void:
	var now := GameClock.get_day()
	if now == day:
		return
	day = now
	counters.clear()
	claimed.clear()
	_roll_missions()
	log_message.emit("霜灯情报已刷新")
	changed.emit()


func _roll_missions() -> void:
	active.clear()
	var pool: Array = []
	for item in cfg.get("mission_pool", []):
		if typeof(item) == TYPE_DICTIONARY:
			pool.append((item as Dictionary).duplicate(true))
	pool.shuffle()
	var n := mini(int(cfg.get("missions_per_day", 3)), pool.size())
	for i in n:
		active.append(pool[i])


func _find(mission_id: String) -> Dictionary:
	for m in active:
		if str(m.get("id", "")) == mission_id:
			return m
	return {}


func _load() -> void:
	if not cfg.is_empty():
		return
	if not FileAccess.file_exists(DATA_PATH):
		cfg = {}
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	cfg = parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _int_dict(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in raw:
		out[str(k)] = int(raw[k])
	return out


func _bool_dict(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in raw:
		out[str(k)] = bool(raw[k])
	return out
