extends Node
## Headless phase 5 checks: research trees, quests, save/load, pacing.

var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	await get_tree().process_frame
	await _run()
	if failures.is_empty():
		print("PHASE5_CHECK: PASS (%d checks)" % checks)
		get_tree().quit(0)
	else:
		for f in failures:
			print("PHASE5_CHECK FAIL: %s" % f)
		print("PHASE5_CHECK: FAIL (%d of %d checks failed)" % [failures.size(), checks])
		get_tree().quit(1)


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _advance(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		var step := minf(1.0, left)
		GameClock.advance(step)
		left -= step


func _level(id: String) -> int:
	var b: Dictionary = GameSession.sim.get_building(id)
	if b.is_empty() or not bool(b.get("built", false)):
		return 0
	return int(b.get("level", 1))


func _set_level(id: String, level: int) -> void:
	var b: Dictionary = GameSession.sim.get_building(id)
	b["built"] = true
	b["level"] = level
	b["upgrade_remaining"] = 0.0


func _rich() -> void:
	for rid in ["food", "wood", "fuel", "metal"]:
		GameSession.sim.resources[rid] = 50000.0


func _run() -> void:
	SaveManager.delete_save()
	expect(FileAccess.file_exists("res://data/research.json"), "research.json exists")
	expect(FileAccess.file_exists("res://data/quests.json"), "quests.json exists")
	expect(DataLoader.has_building("study_hall"), "study hall building loaded")
	expect(str(DataLoader.get_building("study_hall").get("name_zh", "")) == "研习所", "study hall has Chinese name")

	GameSession.start_new_game()
	await _frames(3)
	var sim: CitySim = GameSession.sim
	var lab: ResearchLab = GameSession.research
	var q: QuestBoard = GameSession.quests
	expect(lab != null, "research created")
	expect(q != null, "quests created")
	expect(not sim.get_building("study_hall").is_empty(), "study hall plot exists")
	expect(_level("study_hall") == 0, "study hall starts unbuilt")

	var city := get_tree().current_scene
	expect(city.get_node_or_null("TopBar/TopMargin/TopColumn/ActionRow/Open_research") != null, "city has research entry")
	expect(city.get_node_or_null("TopBar/TopMargin/TopColumn/ActionRow/Open_quests") != null, "city has quest entry")
	expect(city.get_node_or_null("QuestTracker") != null, "city shows quest tracker")

	# Three trees.
	for tree in ["development", "economy", "battle"]:
		expect(lab.techs_in_tree(tree).size() >= 3, "tree %s has at least 3 techs" % tree)
	expect(lab.techs.size() >= 12, "at least 12 techs, got %d" % lab.techs.size())

	# Locked before the hall is built.
	_rich()
	var gate := lab.can_research("build_craft", sim)
	expect(not bool(gate.get("ok", false)), "research blocked before study hall")
	expect(str(gate.get("reason", "")).contains("研习所"), "lock reason names 研习所")
	expect(not lab.start_research("build_craft", sim), "cannot start research without hall")

	# Hall unlock requires hearth 2.
	expect(not bool(sim.can_upgrade("study_hall").get("ok", false)), "study hall locked at hearth 1")
	_set_level("hearth", 2)
	expect(bool(sim.can_upgrade("study_hall").get("ok", false)), "study hall buildable at hearth 2")
	expect(sim.start_upgrade("study_hall"), "start building study hall")
	_advance(200.0)
	expect(_level("study_hall") == 1, "study hall built")
	expect(int(q.counters.get("upgrades", 0)) >= 1, "building completion counted for quests")

	# Prerequisites.
	gate = lab.can_research("study_method", sim)
	expect(not bool(gate.get("ok", false)), "study_method needs build_craft")
	gate = lab.can_research("build_craft", sim)
	expect(bool(gate.get("ok", false)), "build_craft available: %s" % str(gate.get("reason", "")))

	# Start and finish research.
	var wood_before := float(sim.resources["wood"])
	expect(lab.start_research("build_craft", sim), "start build_craft")
	expect(float(sim.resources["wood"]) < wood_before, "research costs resources")
	expect(not lab.active.is_empty(), "research active")
	expect(not bool(lab.can_research("wood_yield", sim).get("ok", false)), "only one research at a time")
	_advance(float(lab.active.get("remaining", 0.0)) + 1.0)
	expect(lab.get_level("build_craft") == 1, "build_craft level 1")
	expect(lab.active.is_empty(), "research slot free after completion")
	expect(is_equal_approx(lab.bonus("build_speed"), 0.06), "build speed bonus 6%%, got %f" % lab.bonus("build_speed"))
	expect(int(q.counters.get("research_levels", 0)) == 1, "research completion counted")

	# Hall level caps tech level.
	gate = lab.can_research("build_craft", sim)
	expect(not bool(gate.get("ok", false)), "level 2 needs study hall 2")
	_set_level("study_hall", 3)
	_set_level("hearth", 5)

	# Construction speed applies.
	var base := sim.get_upgrade_seconds("lumber_camp")
	var eff := sim.get_effective_upgrade_seconds("lumber_camp")
	expect(eff < base, "construction research shortens upgrade time")
	# In-progress remaining uses the same boost as the pre-start estimate.
	sim.resources["wood"] = 99999.0
	sim.resources["food"] = 99999.0
	sim.resources["metal"] = 99999.0
	sim.resources["fuel"] = 99999.0
	if not sim.build_queue_uid.is_empty():
		var clearing := sim.get_building(sim.build_queue_uid)
		clearing["upgrade_remaining"] = 0.01
		sim._replace_building(clearing)
		_advance(1.0)
	expect(sim.build_queue_uid.is_empty(), "build queue clear before remaining check")
	expect(sim.start_upgrade("kitchen"), "start kitchen upgrade for remaining check")
	var rem_uid := sim.build_queue_uid
	var rem_raw := float(sim.get_building(rem_uid).get("upgrade_remaining", 0.0))
	var rem_real := sim.get_upgrade_remaining_seconds(rem_uid)
	expect(rem_real < rem_raw, "displayed remaining is boost-adjusted")
	expect(is_equal_approx(rem_real, rem_raw / (1.0 + sim.research_bonus("build_speed"))), "remaining seconds formula")
	# Finish the test upgrade so later checks are not blocked.
	var finishing := sim.get_building(rem_uid)
	finishing["upgrade_remaining"] = 0.01
	sim._replace_building(finishing)
	_advance(1.0)
	expect(sim.build_queue_uid.is_empty(), "remaining-check upgrade finished")

	# Research speed.
	expect(lab.start_research("study_method", sim), "start study_method")
	_advance(500.0)
	expect(lab.get_level("study_method") == 1, "study_method done")
	expect(lab.bonus("research_speed") > 0.0, "research speed bonus")
	var t_before := lab.seconds_for("wood_yield", 1)
	expect(t_before < 20.0, "research speed shortens research time")

	# Economy bonus.
	expect(lab.start_research("wood_yield", sim), "start wood_yield")
	_advance(500.0)
	expect(lab.get_level("wood_yield") == 1, "wood_yield done")
	expect(lab.bonus("wood_output") > 0.0, "wood output bonus")

	# Battle bonus reaches expedition bonuses.
	expect(lab.start_research("troop_attack", sim), "start troop_attack")
	_advance(500.0)
	var bonuses := GameSession.world.hero_bonuses(GameSession.heroes)
	expect(float(bonuses.get("attack_mult", 0.0)) >= 0.05 - 0.0001, "battle research adds attack bonus")

	# Training speed.
	expect(lab.start_research("drill_order", sim), "start drill_order")
	_advance(500.0)
	expect(lab.bonus("train_speed") > 0.0, "training speed bonus")

	# Cancel refunds half.
	expect(lab.start_research("food_yield", sim), "start food_yield")
	var food_mid := float(sim.resources["food"])
	lab.cancel_research(sim)
	expect(lab.active.is_empty(), "cancel clears research")
	expect(float(sim.resources["food"]) > food_mid, "cancel refunds resources")

	# Research screen opens.
	GameSession.open_research()
	await _frames(3)
	expect(get_tree().current_scene != null and get_tree().current_scene.name == "ResearchView", "research screen opens")
	GameSession.return_to_city()
	await _frames(3)

	# ---- Quests ----
	q = GameSession.quests
	expect(q.chapters().size() >= 4, "at least 4 chapters")
	expect(q.daily_quests().size() >= 4, "daily quests exist")
	expect(q.growth_goals().size() >= 6, "growth goals exist")
	expect(q.chapter_index == 0, "starts at chapter 1")
	expect(q.claimable_count() > 0, "some chapter quest already claimable at start")
	var ch: Dictionary = q.current_chapter()
	for item in ch.get("quests", []):
		var id := str(item.get("id", ""))
		if q.is_complete(item):
			expect(q.claim_chapter_quest(id), "claim completed chapter quest %s" % id)
			expect(not q.claim_chapter_quest(id), "cannot claim %s twice" % id)
	# Finish chapter 1 by setting state that matches player-facing quest text.
	sim = GameSession.sim
	_set_level("lumber_camp", 2)
	_set_level("fuel_pit", 1)
	_set_level("bunkhouse", 2)
	# Assign a survivor to the fuel pit (c1_fuel).
	var fuel_uid := ""
	for b in sim.buildings:
		if str(b.get("id", "")) == "fuel_pit":
			fuel_uid = str(b.get("uid", "fuel_pit"))
			break
	expect(not fuel_uid.is_empty(), "fuel pit uid found")
	var assigned := false
	for i in sim.survivors.size():
		var s: Dictionary = sim.survivors[i]
		if str(s.get("state", "")) != "sick":
			s["state"] = "working"
			s["assigned_building"] = fuel_uid
			sim.survivors[i] = s
			assigned = true
			break
	expect(assigned, "assigned survivor to fuel pit")
	q.add_counter("survivors_recruited")
	for item in ch.get("quests", []):
		var id := str(item.get("id", ""))
		expect(q.is_complete(item), "chapter 1 quest %s complete" % id)
		q.claim_chapter_quest(id)
	expect(q.chapter_all_claimed(), "chapter 1 all claimed")
	expect(q.claim_chapter_reward(), "claim chapter 1 reward")
	expect(q.chapter_index == 1, "advanced to chapter 2")
	expect(not q.claim_chapter_reward(), "cannot claim chapter reward twice")
	# Inconsistent save guard: chapter_reward_claimed blocks even if index is rewound.
	q.chapter_index = 0
	expect(not q.claim_chapter_reward(), "claimed flag blocks duplicate chapter reward")
	q.chapter_index = 1


	# Counters from actions.
	var recruits_before := int(q.counters.get("hero_recruits", 0))
	GameSession.heroes.tickets = 5
	GameSession.heroes.recruit()
	expect(int(q.counters.get("hero_recruits", 0)) == recruits_before + 1, "hero recruit counted")
	var trained_before := int(q.counters.get("troops_trained", 0))
	_rich()
	GameSession.troops.start_training("infantry", "t1", 5, sim.get_hearth_level(), _level("shield_barracks"), sim.resources)
	_advance(60.0)
	expect(int(q.counters.get("troops_trained", 0)) >= trained_before + 5, "trained troops counted")

	# Daily quests.
	print("DAILYDBG day ", GameClock.get_day(), " daily_day ", q.daily_day, " counters ", q.counters, " daily ", q.daily_counters)
	_rich()
	if sim.build_queue_uid.is_empty() and sim.start_upgrade("kitchen"):
		_advance(400.0)
	var daily: Dictionary = q.daily_quests()[0]
	var daily_id := str(daily.get("id", ""))
	expect(q.is_complete(daily, true), "daily upgrade quest complete today")
	expect(q.claim_daily(daily_id), "claim daily quest")
	var day_before := GameClock.get_day()
	_advance(GameClock.SECONDS_PER_DAY + 1.0)
	expect(GameClock.get_day() > day_before, "day advanced")
	expect(not bool(q.daily_claimed.get(daily_id, false)), "daily quests reset next day")


	expect(not q.is_complete(daily, true), "daily progress reset next day")

	# Growth goals.
	var g: Dictionary = q.growth_goals()[0]
	expect(q.is_complete(g), "growth goal hearth 3 complete at hearth 5")
	expect(q.claim_growth(str(g.get("id", ""))), "claim growth goal")

	GameSession.open_quests("daily")
	await _frames(3)
	expect(get_tree().current_scene != null and get_tree().current_scene.name == "QuestsView", "quest screen opens")
	GameSession.return_to_city()
	await _frames(3)

	# ---- Save / load ----
	var saved_levels: int = GameSession.research.total_levels()
	var saved_chapter: int = GameSession.quests.chapter_index
	var saved_recruits: int = int(GameSession.quests.counters.get("hero_recruits", 0))
	expect(GameSession.save_game(), "save succeeds")
	GameSession.return_to_menu()
	await _frames(2)
	expect(GameSession.continue_game(), "load succeeds")
	await _frames(3)
	expect(GameSession.research.total_levels() == saved_levels, "research levels restored")
	expect(GameSession.quests.chapter_index == saved_chapter, "chapter restored")
	expect(int(GameSession.quests.counters.get("hero_recruits", 0)) == saved_recruits, "quest counters restored")
	expect(_level("study_hall") == 3, "study hall restored")

	# Older save without research/quests and without study hall loads with defaults.
	var raw: Dictionary = SaveManager.read_save()
	raw.erase("research")
	raw.erase("quests")
	var bl: Array = raw["city"]["buildings"]
	var kept: Array = []
	for b in bl:
		if str(b.get("id", "")) != "study_hall":
			kept.append(b)
	raw["city"]["buildings"] = kept
	SaveManager.write_save(raw)
	expect(GameSession.load_game(), "older save loads")
	expect(GameSession.research != null and GameSession.research.total_levels() == 0, "older save gets empty research")
	expect(GameSession.quests != null and GameSession.quests.chapter_index == 0, "older save starts chapter 1")
	expect(not GameSession.sim.get_building("study_hall").is_empty(), "older save gains study hall plot")
	expect(_level("study_hall") == 0, "added study hall is unbuilt")

	await _pacing()


## Keeps fuel workers first, then splits the rest between food and wood.
func _balance_workers(sim: CitySim) -> void:
	var healthy: Array = []
	for s in sim.survivors:
		if str(s.get("state", "")) != "sick":
			healthy.append(s)
	var plan := {"fuel_pit": 0, "hunting_lodge": 0, "lumber_camp": 0, "ore_pit": 0}
	var left := healthy.size()
	var fuel: Dictionary = sim.get_building("fuel_pit")
	if not fuel.is_empty() and bool(fuel.get("built", false)) and left >= 3:
		plan["fuel_pit"] = mini(2, sim.get_worker_slots(fuel))
		left -= int(plan["fuel_pit"])
	var food_slots := sim.get_worker_slots(sim.get_building("hunting_lodge"))
	plan["hunting_lodge"] = mini(food_slots, int(ceil(float(left) / 2.0)))
	left -= int(plan["hunting_lodge"])
	var wood_slots := sim.get_worker_slots(sim.get_building("lumber_camp"))
	plan["lumber_camp"] = mini(wood_slots, left)
	left -= int(plan["lumber_camp"])
	var ore: Dictionary = sim.get_building("ore_pit")
	if not ore.is_empty() and bool(ore.get("built", false)) and healthy.size() >= 5:
		var moved_from_wood := int(plan["lumber_camp"]) > 1
		plan["ore_pit"] = 1
		if moved_from_wood:
			plan["lumber_camp"] = int(plan["lumber_camp"]) - 1
		elif int(plan["hunting_lodge"]) > 1:
			plan["hunting_lodge"] = int(plan["hunting_lodge"]) - 1
		left = maxi(0, left - 1)
	if left > 0:
		plan["lumber_camp"] = int(plan["lumber_camp"]) + left
	# Unassign workers that exceed the plan, then fill.
	for target in plan:
		while sim.count_assigned(target) > int(plan[target]):
			for s in sim.survivors:
				if str(s.get("assigned_building", "")) == target and str(s.get("state", "")) == "working":
					sim.unassign_worker(str(s.get("uid", "")))
					break
	for target in ["fuel_pit", "hunting_lodge", "lumber_camp", "ore_pit"]:
		while sim.count_assigned(target) < int(plan[target]):
			var moved := false
			for s in sim.survivors:
				if str(s.get("state", "")) == "idle":
					moved = sim.assign_worker(str(s.get("uid", "")), target)
					break
			if not moved:
				break


## Plays a scripted early game and reports when hearth levels are reached.
func _pacing() -> void:
	SaveManager.delete_save()
	GameSession.start_new_game()
	await _frames(3)
	GameClock.set_paused(false)
	GameClock.set_speed(1.0)
	var sim: CitySim = GameSession.sim
	var reached := {}
	var elapsed := 0.0
	var order := ["hearth", "lumber_camp", "hunting_lodge", "bunkhouse", "fuel_pit", "kitchen", "study_hall", "ore_pit", "infirmary_hut"]
	var step := 2.0
	while elapsed < 7200.0 and sim.get_hearth_level() < 6:
		_balance_workers(sim)
		if not sim.hearth_on and float(sim.resources.get("fuel", 0.0)) > 5.0:
			sim.set_hearth_on(true)
		if sim.survivors.size() < sim.get_beds():
			sim.recruit_survivor()
		if sim.build_queue_uid.is_empty():
			# Prefer hearth, otherwise the lowest-level eligible building.
			var pick := ""
			if float(sim.resources.get("fuel", 0.0)) < 80.0 and bool(sim.can_upgrade("fuel_pit").get("ok", false)):
				pick = "fuel_pit"
			elif bool(sim.can_upgrade("hearth").get("ok", false)):
				pick = "hearth"
			else:
				var best := 999
				for id in order:
					var b: Dictionary = sim.get_building(id)
					if b.is_empty():
						continue
					if not bool(sim.can_upgrade(id).get("ok", false)):
						continue
					var lv := 0 if not bool(b.get("built", false)) else int(b.get("level", 1))
					if lv < best:
						best = lv
						pick = id
			if not pick.is_empty():
				var cost := sim.get_upgrade_cost(pick)
				var reserve := 25.0 + 5.0 * float(sim.survivors.size())
				var hearth_wood := float(sim.get_upgrade_cost("hearth").get("wood", 0.0))
				var picked: Dictionary = sim.get_building(pick)
				var essential := pick in ["fuel_pit", "lumber_camp", "hunting_lodge", "bunkhouse"] and not bool(picked.get("built", false))
				var keeps_hearth_wood := pick == "hearth" or essential or float(sim.resources.get("wood", 0.0)) - float(cost.get("wood", 0.0)) >= hearth_wood
				if keeps_hearth_wood and (pick == "hearth" or float(sim.resources.get("food", 0.0)) - float(cost.get("food", 0.0)) >= reserve):
					sim.start_upgrade(pick)
		# Claim chapter quests as they complete.
		var q: QuestBoard = GameSession.quests
		var ch := q.current_chapter()
		for item in ch.get("quests", []):
			if q.is_complete(item):
				q.claim_chapter_quest(str(item.get("id", "")))
		if q.chapter_all_claimed():
			q.claim_chapter_reward()
		# Research when possible.
		var lab: ResearchLab = GameSession.research
		if lab.hall_level(sim) > 0 and lab.active.is_empty():
			var hearth_cost := sim.get_upgrade_cost("hearth")
			var reserve_wood := float(hearth_cost.get("wood", 0.0)) + 100.0
			for t in lab.techs if float(sim.resources.get("wood", 0.0)) > reserve_wood else []:
				if bool(lab.can_research(str(t.get("id", "")), sim).get("ok", false)):
					lab.start_research(str(t.get("id", "")), sim)
					break
		_advance(step)
		elapsed += step
		if int(elapsed) % 120 == 0:
			var lv := []
			for b in sim.buildings:
				lv.append("%s:%d%s" % [str(b.get("id")), int(b.get("level", 1)), "" if bool(b.get("built", false)) else "u"])
			var sts := []
			for sv in sim.survivors:
				sts.append("%s@%s" % [str(sv.get("state")), str(sv.get("assigned_building"))])
			print("PACE workers ", " ".join(sts), " rates ", sim.resource_rates, " weather ", sim.get_weather_label(), " hearth_on ", sim.hearth_on)
			print("PACE t=%.0f hearth %d res %s surv %d sick %d temp %.1f queue %s | %s" % [elapsed, sim.get_hearth_level(), str(sim.resources), sim.survivors.size(), sim.count_survivors("sick"), sim.temperature, sim.build_queue_uid, " ".join(lv)])
		var hl := sim.get_hearth_level()
		if not reached.has(hl):
			reached[hl] = elapsed
	var keys := reached.keys()
	keys.sort()
	for k in keys:
		print("PHASE5_PACING: hearth %d at %.0f s (%.1f min), chapter %d" % [int(k), float(reached[k]), float(reached[k]) / 60.0, GameSession.quests.chapter_index + 1])
	print("PHASE5_PACING: survivors %d, sick %d, research levels %d, resources %s" % [sim.survivors.size(), sim.count_survivors("sick"), GameSession.research.total_levels(), str(sim.resources)])
	expect(reached.has(3), "scripted play reaches hearth 3")
	if reached.has(3):
		expect(float(reached[3]) <= 2400.0, "hearth 3 within 40 minutes, took %.0f s" % float(reached[3]))
	expect(reached.has(5), "scripted play reaches hearth 5 within 2 hours")
	expect(sim.count_survivors("sick") < sim.survivors.size(), "not all survivors sick at end of pacing run")

	# Offline catch-up (after day-sensitive checks).
	GameSession.heroes.highest_cleared = maxi(GameSession.heroes.highest_cleared, 1)
	GameSession.heroes.idle_seconds = 0.0
	var clock_before_offline := GameClock.sim_seconds
	var march_before := GameSession.world.active_march_count() if GameSession.world != null else 0
	GameSession._apply_offline_catchup(60.0)
	expect(GameSession.heroes.idle_seconds >= 59.0, "offline grants idle real seconds")
	expect(GameClock.sim_seconds >= clock_before_offline + 59.0, "offline advances simulation clock")
	expect(GameSession.world.active_march_count() == march_before or GameSession.world != null, "world still available after offline")
	GameSession.pending_notice = ""
	GameSession.heroes.idle_seconds = 0.0
	GameSession._apply_offline_catchup(GameSession.OFFLINE_CATCHUP_CAP_SECONDS + 1000.0)
	expect(GameSession.heroes.idle_seconds <= GameSession.heroes.idle_cap() + 0.1, "offline idle respects idle cap")
	expect(GameSession.pending_notice.contains("8 小时"), "long offline sets a notice")

