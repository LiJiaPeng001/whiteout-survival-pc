extends Node
## Checks attendance, dual build queue, and hero gear.

var checks := 0
var failures: PackedStringArray = []


func expect(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append(msg)


func _ready() -> void:
	await get_tree().process_frame
	await _run()
	if failures.is_empty():
		print("PHASE8_CHECK: PASS (%d checks)" % checks)
		get_tree().quit(0)
	else:
		for f in failures:
			print("PHASE8_CHECK FAIL: %s" % f)
		print("PHASE8_CHECK: FAIL (%d of %d checks failed)" % [failures.size(), checks])
		get_tree().quit(1)


func _run() -> void:
	GameSession.start_new_game()
	await get_tree().process_frame
	await get_tree().process_frame
	var sim: CitySim = GameSession.sim
	var heroes: HeroRoster = GameSession.heroes
	var research: ResearchLab = GameSession.research
	var attendance: AttendanceBoard = GameSession.attendance
	expect(sim != null, "sim exists")
	expect(heroes != null, "heroes exists")
	expect(research != null, "research exists")
	expect(attendance != null, "attendance exists")
	if sim == null or heroes == null or research == null or attendance == null:
		return

	expect(attendance.cycle_days() == 7, "attendance cycle 7")
	expect(not attendance.today_key().is_empty(), "today key set")
	expect(attendance.next_streak_day() == 1, "first claim is day 1")
	var gate0 := attendance.can_claim()
	expect(bool(gate0.get("ok", false)), "can claim attendance")
	var food_before := float(sim.resources.get("food", 0.0))
	var reward := GameSession.claim_attendance()
	expect(not reward.is_empty(), "attendance reward granted")
	expect(attendance.claimed_today(), "marked claimed today")
	expect(attendance.streak_day == 1, "streak day 1")
	expect(float(sim.resources.get("food", 0.0)) >= food_before, "attendance may grant food")
	var gate1 := attendance.can_claim()
	expect(not bool(gate1.get("ok", false)), "cannot claim twice same day")

	expect(sim.max_build_queues() == 1, "default one build queue")
	sim.resources["food"] = 5000.0
	sim.resources["wood"] = 5000.0
	sim.resources["fuel"] = 5000.0
	sim.resources["metal"] = 5000.0
	while not sim.build_queue.is_empty():
		var uid := str(sim.build_queue[0])
		var bclear := sim.get_building(uid)
		bclear["upgrade_remaining"] = 0.01
		sim._replace_building(bclear)
		sim._tick_upgrades(1.0)
	# Raise hearth so unlock_core_level 2 buildings can start.
	var hearth := sim.get_building("hearth")
	hearth["level"] = 3
	sim._replace_building(hearth)
	var first_uid := "storehouse"
	var second_uid := "study_hall"
	expect(not bool(sim.get_building(first_uid).get("built", false)), "storehouse starts unbuilt")
	expect(not bool(sim.get_building(second_uid).get("built", false)), "study hall starts unbuilt")
	var gate_first := sim.can_upgrade(first_uid)
	expect(bool(gate_first.get("ok", false)), "can start storehouse: %s" % str(gate_first.get("reason", "")))
	expect(sim.start_upgrade(first_uid), "start first upgrade")
	expect(sim.active_build_count() == 1, "one job queued")
	var second := sim.can_upgrade(second_uid)
	expect(not bool(second.get("ok", false)), "second queue blocked before research")
	research.levels["build_craft"] = 2
	research.levels["dual_craft"] = 1
	expect(sim.max_build_queues() == 2, "two queues after dual_craft")
	expect(sim.start_upgrade(second_uid), "start second concurrent upgrade")
	expect(sim.active_build_count() == 2, "two jobs queued")
	expect(sim.build_queue.has(first_uid) and sim.build_queue.has(second_uid), "both buildings upgrading")
	sim._tick_upgrades(100000.0)
	expect(sim.active_build_count() == 0, "queues clear after finish")
	expect(bool(sim.get_building(first_uid).get("built", false)), "storehouse built")
	expect(bool(sim.get_building(second_uid).get("built", false)), "study hall built")

	var hid := ""
	for id in heroes.owned_ids():
		hid = str(id)
		break
	expect(not hid.is_empty(), "has owned hero")
	var base_stats := heroes.stats_for(hid, heroes.get_level(hid), heroes.get_stars(hid))
	expect(heroes.get_gear_level(hid, "weapon") == 0, "weapon starts 0")
	var g0 := heroes.can_upgrade_gear(hid, "weapon", sim.resources)
	expect(bool(g0.get("ok", false)), "can upgrade weapon")
	expect(heroes.upgrade_gear(hid, "weapon", sim.resources), "upgrade weapon")
	expect(heroes.get_gear_level(hid, "weapon") == 1, "weapon level 1")
	var boosted := heroes.stats_for(hid, heroes.get_level(hid), heroes.get_stars(hid))
	expect(float(boosted.get("attack", 0)) > float(base_stats.get("attack", 0)), "weapon boosts attack")
	expect(heroes.total_gear_levels(hid) >= 1, "total gear levels")

	var city := get_tree().current_scene
	expect(city != null, "city scene")
	if city != null:
		expect(city.get_node_or_null("TopBar/TopMargin/TopColumn/ActionRow/AttendanceButton") != null, "attendance button")

	expect(GameSession.save_game(), "save ok")
	var data := SaveManager.read_save()
	expect(int(data.get("save_version", 0)) >= 4, "save version >= 4")
	expect(data.has("attendance"), "save has attendance")
	expect(data.get("city", {}).has("build_queue"), "city save has build_queue")
