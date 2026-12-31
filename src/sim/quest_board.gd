class_name QuestBoard
extends RefCounted
## Phase 5 quests: chapter quests that teach the loop, daily quests that
## reset every in-game day, and long-term growth goals.

signal changed
signal log_message(text: String)

const DATA_PATH := "res://data/quests.json"
const RESOURCE_IDS: Array[String] = ["food", "wood", "fuel", "metal"]

var cfg: Dictionary = {}
## Lifetime action counters.
var counters: Dictionary = {}
## Counters accumulated during the current in-game day.
var daily_counters: Dictionary = {}
var daily_day: int = 1
var daily_claimed: Dictionary = {}
var daily_all_claimed: bool = false
## Current chapter index; equals chapter count when all chapters are done.
var chapter_index: int = 0
var chapter_claimed: Dictionary = {}
var chapter_reward_claimed: Dictionary = {}
var growth_claimed: Dictionary = {}


func _init() -> void:
	_load()


func _load() -> void:
	cfg = {}
	if not FileAccess.file_exists(DATA_PATH):
		push_error("Missing quest data: %s" % DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		cfg = parsed


func setup_new_game() -> void:
	_load()
	counters.clear()
	daily_counters.clear()
	daily_day = GameClock.get_day()
	daily_claimed.clear()
	daily_all_claimed = false
	chapter_index = 0
	chapter_claimed.clear()
	chapter_reward_claimed.clear()
	growth_claimed.clear()
	changed.emit()


func from_dict(data: Dictionary) -> void:
	_load()
	counters = _int_dict(data.get("counters", {}))
	daily_counters = _int_dict(data.get("daily_counters", {}))
	daily_day = int(data.get("daily_day", GameClock.get_day()))
	daily_claimed = _bool_dict(data.get("daily_claimed", {}))
	daily_all_claimed = bool(data.get("daily_all_claimed", false))
	chapter_index = clampi(int(data.get("chapter_index", 0)), 0, chapters().size())
	chapter_claimed = _bool_dict(data.get("chapter_claimed", {}))
	chapter_reward_claimed = _bool_dict(data.get("chapter_reward_claimed", {}))
	growth_claimed = _bool_dict(data.get("growth_claimed", {}))
	changed.emit()


func to_dict() -> Dictionary:
	return {
		"counters": counters.duplicate(true),
		"daily_counters": daily_counters.duplicate(true),
		"daily_day": daily_day,
		"daily_claimed": daily_claimed.duplicate(true),
		"daily_all_claimed": daily_all_claimed,
		"chapter_index": chapter_index,
		"chapter_claimed": chapter_claimed.duplicate(true),
		"chapter_reward_claimed": chapter_reward_claimed.duplicate(true),
		"growth_claimed": growth_claimed.duplicate(true),
	}


func _int_dict(value: Variant) -> Dictionary:
	var out := {}
	if typeof(value) == TYPE_DICTIONARY:
		for k in value:
			out[str(k)] = int(value[k])
	return out


func _bool_dict(value: Variant) -> Dictionary:
	var out := {}
	if typeof(value) == TYPE_DICTIONARY:
		for k in value:
			if bool(value[k]):
				out[str(k)] = true
	return out


# ---------------------------------------------------------------- counters

func add_counter(metric: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	counters[metric] = int(counters.get(metric, 0)) + amount
	daily_counters[metric] = int(daily_counters.get(metric, 0)) + amount
	changed.emit()


func tick() -> void:
	var day := GameClock.get_day()
	if day != daily_day:
		daily_day = day
		daily_counters.clear()
		daily_claimed.clear()
		daily_all_claimed = false
		log_message.emit("新的一天，每日任务已刷新")
		changed.emit()


# ---------------------------------------------------------------- data access

func chapters() -> Array:
	var c: Variant = cfg.get("chapters", [])
	return c if typeof(c) == TYPE_ARRAY else []


func daily_quests() -> Array:
	var c: Variant = cfg.get("daily", [])
	return c if typeof(c) == TYPE_ARRAY else []


func growth_goals() -> Array:
	var c: Variant = cfg.get("growth", [])
	return c if typeof(c) == TYPE_ARRAY else []


func current_chapter() -> Dictionary:
	var list := chapters()
	if chapter_index < 0 or chapter_index >= list.size():
		return {}
	return list[chapter_index]


func all_chapters_done() -> bool:
	return chapter_index >= chapters().size()


# ---------------------------------------------------------------- progress

func _building_level(city: CitySim, building_id: String) -> int:
	if city == null:
		return 0
	var b := city.get_building(building_id)
	if b.is_empty() or not bool(b.get("built", false)):
		return 0
	return int(b.get("level", 1))


## Current progress value for a quest definition.
func progress_of(q: Dictionary, daily: bool = false) -> int:
	var metric := str(q.get("metric", ""))
	var session := GameSession
	var city: CitySim = session.sim
	match metric:
		"hearth_level":
			return city.get_hearth_level() if city != null else 0
		"building_level", "building_built":
			return _building_level(city, str(q.get("building", "")))
		"workers":
			if city == null:
				return 0
			var n := 0
			for s in city.survivors:
				if str(s.get("state", "")) == "working":
					n += 1
			return n
		"survivor_count":
			return city.survivors.size() if city != null else 0
		"building_workers":
			if city == null:
				return 0
			var building_id := str(q.get("building", ""))
			var b := city.get_building(building_id)
			if b.is_empty() or not bool(b.get("built", false)):
				return 0
			return city.count_assigned(str(b.get("uid", building_id)))
		"exploration_stage":
			return session.heroes.highest_cleared if session.heroes != null else 0
		"owned_heroes":
			return session.heroes.owned.size() if session.heroes != null else 0
		"hero_max_level":
			if session.heroes == null:
				return 0
			var best := 0
			for hid in session.heroes.owned:
				best = maxi(best, session.heroes.get_level(str(hid)))
			return best
		"research_levels":
			if daily:
				return int(daily_counters.get(metric, 0))
			return session.research.total_levels() if session.research != null else 0
		_:
			if daily:
				return int(daily_counters.get(metric, 0))
			return int(counters.get(metric, 0))


func is_complete(q: Dictionary, daily: bool = false) -> bool:
	if not _requirements_met(q):
		return false
	return progress_of(q, daily) >= int(q.get("target", 1))


func _requirements_met(q: Dictionary) -> bool:
	var req: Variant = q.get("require_building_level", {})
	if typeof(req) == TYPE_DICTIONARY and not (req as Dictionary).is_empty():
		var building_id := str(req.get("building", ""))
		var need := int(req.get("level", 1))
		if _building_level(GameSession.sim, building_id) < need:
			return false
	return true


func chapter_quest_claimed(quest_id: String) -> bool:
	return bool(chapter_claimed.get(quest_id, false))


func chapter_all_claimed() -> bool:
	var ch := current_chapter()
	if ch.is_empty():
		return false
	for q in ch.get("quests", []):
		if not chapter_quest_claimed(str(q.get("id", ""))):
			return false
	return true


func _grant(reward: Dictionary) -> void:
	var session := GameSession
	if session.sim != null:
		for rid in RESOURCE_IDS:
			var amount := float(reward.get(rid, 0))
			if amount > 0.0:
				session.sim.resources[rid] = float(session.sim.resources.get(rid, 0.0)) + amount
		session.sim.changed.emit()
	if session.heroes != null:
		session.heroes.hero_xp += float(reward.get("hero_xp", 0))
		session.heroes.tickets += int(reward.get("tickets", 0))
		session.heroes.changed.emit()


func reward_text(reward: Dictionary) -> String:
	var parts: PackedStringArray = []
	for rid in RESOURCE_IDS:
		var amount := int(reward.get(rid, 0))
		if amount > 0:
			parts.append("%s %d" % [str(DataLoader.get_resource(rid).get("name_zh", "资源")), amount])
	if int(reward.get("hero_xp", 0)) > 0:
		parts.append("英雄经验 %d" % int(reward.get("hero_xp", 0)))
	if int(reward.get("tickets", 0)) > 0:
		parts.append("招募券 %d" % int(reward.get("tickets", 0)))
	return "、".join(parts) if not parts.is_empty() else "无"


func _find(list: Array, quest_id: String) -> Dictionary:
	for q in list:
		if typeof(q) == TYPE_DICTIONARY and str(q.get("id", "")) == quest_id:
			return q
	return {}


func claim_chapter_quest(quest_id: String) -> bool:
	var ch := current_chapter()
	if ch.is_empty():
		return false
	var q := _find(ch.get("quests", []), quest_id)
	if q.is_empty() or chapter_quest_claimed(quest_id) or not is_complete(q):
		return false
	chapter_claimed[quest_id] = true
	_grant(q.get("reward", {}))
	log_message.emit("任务完成：%s（%s）" % [str(q.get("title_zh", "")), reward_text(q.get("reward", {}))])
	changed.emit()
	return true


func claim_chapter_reward() -> bool:
	var ch := current_chapter()
	if ch.is_empty() or not chapter_all_claimed():
		return false
	var chapter_id := str(ch.get("id", ""))
	if bool(chapter_reward_claimed.get(chapter_id, false)):
		return false
	chapter_reward_claimed[chapter_id] = true
	_grant(ch.get("reward", {}))
	log_message.emit("%s 完成，章节奖励：%s" % [str(ch.get("title_zh", "")), reward_text(ch.get("reward", {}))])
	chapter_index += 1
	changed.emit()
	return true


func claim_daily(quest_id: String) -> bool:
	var q := _find(daily_quests(), quest_id)
	if q.is_empty() or bool(daily_claimed.get(quest_id, false)) or not is_complete(q, true):
		return false
	daily_claimed[quest_id] = true
	_grant(q.get("reward", {}))
	log_message.emit("每日任务完成：%s" % str(q.get("title_zh", "")))
	changed.emit()
	return true


func daily_all_claimed_count() -> int:
	var n := 0
	for q in daily_quests():
		if bool(daily_claimed.get(str(q.get("id", "")), false)):
			n += 1
	return n


func can_claim_daily_all() -> bool:
	return not daily_all_claimed and daily_all_claimed_count() >= daily_quests().size() and daily_quests().size() > 0


func claim_daily_all() -> bool:
	if not can_claim_daily_all():
		return false
	daily_all_claimed = true
	var reward: Dictionary = cfg.get("daily_all_reward", {})
	_grant(reward)
	log_message.emit("每日任务全部完成，额外奖励：%s" % reward_text(reward))
	changed.emit()
	return true


func claim_growth(goal_id: String) -> bool:
	var q := _find(growth_goals(), goal_id)
	if q.is_empty() or bool(growth_claimed.get(goal_id, false)) or not is_complete(q):
		return false
	growth_claimed[goal_id] = true
	_grant(q.get("reward", {}))
	log_message.emit("成长目标达成：%s" % str(q.get("title_zh", "")))
	changed.emit()
	return true


## Number of rewards the player can claim right now.
func claimable_count() -> int:
	var n := 0
	var ch := current_chapter()
	if not ch.is_empty():
		for q in ch.get("quests", []):
			if not chapter_quest_claimed(str(q.get("id", ""))) and is_complete(q):
				n += 1
		if chapter_all_claimed():
			n += 1
	for q in daily_quests():
		if not bool(daily_claimed.get(str(q.get("id", "")), false)) and is_complete(q, true):
			n += 1
	if can_claim_daily_all():
		n += 1
	for q in growth_goals():
		if not bool(growth_claimed.get(str(q.get("id", "")), false)) and is_complete(q):
			n += 1
	return n


## Short-term goal lines for the city tracker: unclaimed quests of the current chapter.
func tracker_lines(limit: int = 3) -> Array:
	var out: Array = []
	var ch := current_chapter()
	if ch.is_empty():
		return out
	for q in ch.get("quests", []):
		var id := str(q.get("id", ""))
		if chapter_quest_claimed(id):
			continue
		var target := int(q.get("target", 1))
		out.append({
			"title": str(q.get("title_zh", "")),
			"progress": mini(progress_of(q), target),
			"target": target,
			"done": is_complete(q),
		})
		if out.size() >= limit:
			break
	return out
