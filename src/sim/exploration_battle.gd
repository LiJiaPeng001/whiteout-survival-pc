class_name ExplorationBattle
extends RefCounted
## Deterministic auto battle for exploration stages.
## Allies are on the left, enemies on the right. Units attack the opposing
## front row first; the back row can only be targeted once the front row falls.
## Exploration skills fire when their cooldown is ready.

var stage: int = 1
var units: Array = []
var time: float = 0.0
var max_seconds: float = 60.0
var step_seconds: float = 0.1
var finished: bool = false
var victory: bool = false
## Recent battle events for the UI log: { "time": float, "text": String }
var events: Array = []
var _accum: float = 0.0


func setup(p_stage: int, allies: Array, enemies: Array, p_max_seconds: float, p_step: float) -> void:
	stage = p_stage
	max_seconds = p_max_seconds
	step_seconds = maxf(0.02, p_step)
	units.clear()
	events.clear()
	time = 0.0
	finished = false
	victory = false
	_accum = 0.0
	for a in allies:
		units.append(_make_unit(a, "ally"))
	for e in enemies:
		units.append(_make_unit(e, "enemy"))
	_push_event("第 %d 关战斗开始" % stage)


func _make_unit(src: Dictionary, side: String) -> Dictionary:
	var skills: Array = []
	for sk in src.get("skills", []):
		var copy: Dictionary = (sk as Dictionary).duplicate(true)
		copy["remaining"] = float(copy.get("cooldown", 6.0)) * 0.5
		skills.append(copy)
	var hp := float(src.get("hp", 100.0))
	return {
		"id": str(src.get("id", "")),
		"name": str(src.get("name", "")),
		"troop_class": str(src.get("troop_class", "")),
		"side": side,
		"row": str(src.get("row", "front")),
		"slot": int(src.get("slot", 0)),
		"hp": hp,
		"max_hp": hp,
		"shield": 0.0,
		"attack": float(src.get("attack", 10.0)),
		"defense": float(src.get("defense", 0.0)),
		"attack_interval": maxf(0.3, float(src.get("attack_interval", 1.1))),
		"attack_cd": maxf(0.3, float(src.get("attack_interval", 1.1))) * (0.6 if side == "ally" else 0.8),
		"skills": skills,
		"alive": true,
		"last_action": "",
		"flash": 0.0,
	}


## Advances playback by real seconds. Returns true while the battle is running.
func advance(delta: float) -> bool:
	if finished:
		return false
	_accum += delta
	while _accum >= step_seconds and not finished:
		_accum -= step_seconds
		_step(step_seconds)
	return not finished


func run_to_end() -> void:
	var guard := 0
	while not finished and guard < 100000:
		_step(step_seconds)
		guard += 1


func _step(dt: float) -> void:
	time += dt
	for u in units:
		u["flash"] = maxf(0.0, float(u.flash) - dt)
	if time >= max_seconds:
		_finish(false, "战斗超时，挑战失败")
		return
	for u in units:
		if not bool(u.alive):
			continue
		var used_skill := false
		for sk in u.skills:
			sk["remaining"] = float(sk.remaining) - dt
			if float(sk.remaining) <= 0.0 and not used_skill:
				_cast(u, sk)
				sk["remaining"] = float(sk.get("cooldown", 6.0))
				used_skill = true
		u["attack_cd"] = float(u.attack_cd) - dt
		if float(u.attack_cd) <= 0.0:
			u["attack_cd"] = float(u.attack_cd) + float(u.attack_interval)
			if not used_skill:
				var target := _pick_target(str(u.side))
				if not target.is_empty():
					var dmg := _damage(u, target, 1.0)
					_push_event("%s 攻击 %s，造成 %d 伤害" % [u.name, target.name, int(round(dmg))])
		if _check_end():
			return


func _cast(u: Dictionary, sk: Dictionary) -> void:
	var kind := str(sk.get("kind", "damage_single"))
	var power := float(sk.get("power", 1.0))
	var skill_name := str(sk.get("name_zh", "技能"))
	u["last_action"] = skill_name
	match kind:
		"damage_single":
			var target := _pick_target(str(u.side))
			if not target.is_empty():
				var dmg := _damage(u, target, power)
				_push_event("%s 施放「%s」，对 %s 造成 %d 伤害" % [u.name, skill_name, target.name, int(round(dmg))])
		"damage_all":
			var total := 0.0
			for t in _opponents(str(u.side)):
				total += _damage(u, t, power)
			_push_event("%s 施放「%s」，对全体敌人造成 %d 伤害" % [u.name, skill_name, int(round(total))])
		"heal_lowest":
			var target := _lowest_ally(str(u.side))
			if not target.is_empty():
				var healed := _heal(target, float(u.attack) * power)
				_push_event("%s 施放「%s」，治疗 %s %d" % [u.name, skill_name, target.name, int(round(healed))])
		"heal_allies":
			var total := 0.0
			for t in _side_units(str(u.side)):
				total += _heal(t, float(u.attack) * power)
			_push_event("%s 施放「%s」，治疗全体友军 %d" % [u.name, skill_name, int(round(total))])
		"shield_self":
			u["shield"] = float(u.shield) + float(u.attack) * power
			_push_event("%s 施放「%s」，获得护盾" % [u.name, skill_name])
		"shield_allies":
			for t in _side_units(str(u.side)):
				t["shield"] = float(t.shield) + float(u.attack) * power
			_push_event("%s 施放「%s」，为全体友军加上护盾" % [u.name, skill_name])
		_:
			pass


func _damage(attacker: Dictionary, target: Dictionary, power: float) -> float:
	var raw := float(attacker.attack) * power
	var dmg := raw * 100.0 / (100.0 + float(target.defense))
	var shield := float(target.shield)
	if shield > 0.0:
		var absorbed := minf(shield, dmg)
		target["shield"] = shield - absorbed
		dmg -= absorbed
	target["hp"] = maxf(0.0, float(target.hp) - dmg)
	target["flash"] = 0.25
	if float(target.hp) <= 0.0 and bool(target.alive):
		target["alive"] = false
		_push_event("%s 倒下了" % target.name)
	return dmg


func _heal(target: Dictionary, amount: float) -> float:
	var before := float(target.hp)
	target["hp"] = minf(float(target.max_hp), before + amount)
	return float(target.hp) - before


func _side_units(side: String) -> Array:
	var result: Array = []
	for u in units:
		if str(u.side) == side and bool(u.alive):
			result.append(u)
	return result


func _opponents(side: String) -> Array:
	return _side_units("enemy" if side == "ally" else "ally")


func _pick_target(side: String) -> Dictionary:
	var foes := _opponents(side)
	var front: Array = []
	for f in foes:
		if str(f.row) == "front":
			front.append(f)
	var pool := front if not front.is_empty() else foes
	if pool.is_empty():
		return {}
	# Lowest hp ratio first, so focus fire finishes wounded units.
	var best: Dictionary = pool[0]
	for f in pool:
		if float(f.hp) / float(f.max_hp) < float(best.hp) / float(best.max_hp):
			best = f
	return best


func _lowest_ally(side: String) -> Dictionary:
	var mates := _side_units(side)
	if mates.is_empty():
		return {}
	var best: Dictionary = mates[0]
	for m in mates:
		if float(m.hp) / float(m.max_hp) < float(best.hp) / float(best.max_hp):
			best = m
	return best


func _check_end() -> bool:
	if _side_units("enemy").is_empty():
		_finish(true, "战斗胜利")
		return true
	if _side_units("ally").is_empty():
		_finish(false, "全队倒下，挑战失败")
		return true
	return false


func _finish(won: bool, text: String) -> void:
	finished = true
	victory = won
	_push_event(text)


func _push_event(text: String) -> void:
	events.append({"time": time, "text": text})
	if events.size() > 40:
		events.remove_at(0)


func units_on(side: String, row: String) -> Array:
	var result: Array = []
	for u in units:
		if str(u.side) == side and str(u.row) == row:
			result.append(u)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.slot) < int(b.slot))
	return result
