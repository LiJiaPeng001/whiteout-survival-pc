# class_name declared below; RefCounted sim object owned by GameSession.
class_name AttendanceBoard
extends RefCounted
## Real-calendar daily attendance with a 7-day repeating streak.

signal changed
signal log_message(text: String)
signal reward_granted(reward: Dictionary)

const DATA_PATH := "res://data/attendance.json"

var cfg: Dictionary = {}
## Last claim date as YYYY-MM-DD in local system time.
var last_claim_date: String = ""
## Streak day index 1..cycle after a successful claim; 0 means never claimed.
var streak_day: int = 0


func setup_new_game() -> void:
	_load()
	last_claim_date = ""
	streak_day = 0
	changed.emit()


func from_dict(data: Dictionary) -> void:
	_load()
	last_claim_date = str(data.get("last_claim_date", ""))
	streak_day = clampi(int(data.get("streak_day", 0)), 0, cycle_days())
	changed.emit()


func to_dict() -> Dictionary:
	return {
		"last_claim_date": last_claim_date,
		"streak_day": streak_day,
	}


func cycle_days() -> int:
	return maxi(1, int(cfg.get("cycle_days", 7)))


func today_key() -> String:
	var d := Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d" % [int(d.year), int(d.month), int(d.day)]


func yesterday_key() -> String:
	# Unix timestamps are UTC. Shift by the local zone before taking the date,
	# otherwise Shanghai mornings before 08:00 treat the day before yesterday as yesterday.
	var bias_minutes := int(Time.get_time_zone_from_system().get("bias", 0))
	var local_unix := Time.get_unix_time_from_system() + float(bias_minutes * 60) - 86400.0
	var d := Time.get_datetime_dict_from_unix_time(int(local_unix))
	return "%04d-%02d-%02d" % [int(d.year), int(d.month), int(d.day)]


func claimed_today() -> bool:
	return last_claim_date == today_key() and not last_claim_date.is_empty()


func next_streak_day() -> int:
	var cycle := cycle_days()
	if last_claim_date.is_empty():
		return 1
	if last_claim_date == today_key():
		return clampi(streak_day, 1, cycle)
	if last_claim_date == yesterday_key():
		var nxt := streak_day + 1
		if nxt > cycle:
			nxt = 1
		return nxt
	return 1


func reward_for_day(day: int) -> Dictionary:
	for item in cfg.get("rewards", []):
		if typeof(item) == TYPE_DICTIONARY and int(item.get("day", 0)) == day:
			return (item as Dictionary).duplicate(true)
	return {}


func can_claim() -> Dictionary:
	var result := {"ok": false, "reason": ""}
	if claimed_today():
		result.reason = "今日已签到"
		return result
	result.ok = true
	return result


func claim() -> Dictionary:
	var gate := can_claim()
	if not bool(gate.get("ok", false)):
		log_message.emit(str(gate.get("reason", "无法签到")))
		return {}
	var day := next_streak_day()
	var reward := reward_for_day(day)
	reward.erase("day")
	last_claim_date = today_key()
	streak_day = day
	reward_granted.emit(reward)
	log_message.emit("签到成功：第 %d 天" % day)
	changed.emit()
	return reward


func _load() -> void:
	if not cfg.is_empty():
		return
	if not FileAccess.file_exists(DATA_PATH):
		cfg = {}
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	cfg = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
