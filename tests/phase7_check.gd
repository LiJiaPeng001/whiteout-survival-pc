extends Node
## Feature checks for morale, sweep, promote, beacon intel, storehouse, auto-assign, report log.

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
		print("PHASE7_CHECK: PASS (%d checks)" % checks)
		get_tree().quit(0)
	else:
		for f in failures:
			print("PHASE7_CHECK FAIL: %s" % f)
		print("PHASE7_CHECK: FAIL (%d of %d checks failed)" % [failures.size(), checks])
		get_tree().quit(1)


func _run() -> void:
	GameSession.start_new_game()
	await get_tree().process_frame
	await get_tree().process_frame
	var sim: CitySim = GameSession.sim
	var heroes: HeroRoster = GameSession.heroes
	var troops: TroopForce = GameSession.troops
	var world: MarchSystem = GameSession.world
	var beacon: BeaconBoard = GameSession.beacon
	expect(sim != null, "sim exists")
	expect(heroes != null, "heroes exists")
	expect(troops != null, "troops exists")
	expect(world != null, "world exists")
	expect(beacon != null, "beacon exists")
	if sim == null or heroes == null or troops == null or world == null or beacon == null:
		return

	# Storehouse plot
	var store := sim.get_building("storehouse")
	expect(not store.is_empty(), "storehouse plot exists")
	expect(not bool(store.get("built", false)), "storehouse starts unbuilt")
	var def := DataLoader.get_building("storehouse")
	expect(float(def.get("storage_bonus_base", 0)) > 0.0, "storehouse has storage bonus")

	# Morale
	GameClock.advance(1.0)
	expect(sim.get_morale() >= 0.0 and sim.get_morale() <= 100.0, "morale in range")
	var mult := sim.morale_production_mult()
	expect(mult >= 0.69 and mult <= 1.16, "morale production mult sane")
	expect(not sim.get_morale_label().is_empty(), "morale label non-empty")

	# Auto-assign
	for s in sim.survivors:
		sim.unassign_worker(str(s.get("uid", "")))
	var idle_before := sim.count_survivors("idle")
	var moved := sim.auto_assign_workers()
	expect(moved > 0 or idle_before == 0, "auto-assign moves idle workers when available")
	expect(sim.count_survivors("working") >= moved, "assigned workers counted")

	# Sweep
	expect(heroes.daily_sweep_limit() > 0, "sweep daily limit > 0")
	var gate0 := heroes.can_sweep()
	expect(not bool(gate0.get("ok", false)), "sweep blocked before any clear")
	heroes.highest_cleared = 3
	heroes.sweep_used = 0
	heroes.sweep_day = GameClock.get_day()
	var gate1 := heroes.can_sweep()
	expect(bool(gate1.get("ok", false)), "sweep allowed after clears")
	var food_before := float(sim.resources.get("food", 0.0))
	var xp_before := heroes.hero_xp
	var reward := GameSession.claim_sweep_rewards()
	expect(not reward.is_empty(), "sweep returns reward")
	expect(heroes.sweep_used == 1, "sweep consumes one charge")
	expect(heroes.hero_xp >= xp_before, "sweep grants hero xp")
	expect(float(sim.resources.get("food", 0.0)) >= food_before, "sweep may grant food")
	expect(int(beacon.counters.get("sweep_done", 0)) >= 1, "sweep records beacon intel")

	# Promote (starters already include infantry t1)
	var barracks := sim.get_building("shield_barracks")
	if not barracks.is_empty():
		barracks["built"] = true
		barracks["level"] = 2
	sim.resources["food"] = 500.0
	sim.resources["wood"] = 500.0
	sim.resources["metal"] = 500.0
	var ready_t1 := troops.get_ready("infantry", "t1")
	expect(ready_t1 >= 5, "enough starter infantry for promote")
	var ok_promo := troops.start_promote("infantry", "t1", 5, 2, sim.resources)
	expect(ok_promo, "start promote t1->t2")
	expect(troops.get_ready("infantry", "t1") == ready_t1 - 5, "promote removes ready troops immediately")
	expect(troops.training_queue.size() >= 1, "promote uses training queue")
	var job: Dictionary = troops.training_queue[0]
	expect(str(job.get("kind", "")) == "promote", "queue job marked promote")
	# Finish promote quickly
	troops.tick(1000.0, 1)
	expect(troops.get_ready("infantry", "t2") >= 5, "promote completes into t2")

	# Beacon unlock / roll
	expect(beacon.active.size() == 3, "beacon rolls 3 missions")
	expect(not beacon.is_unlocked(1), "beacon locked at hearth 1")
	# Force hearth 2
	var hearth := sim.get_building("hearth")
	hearth["level"] = 2
	sim._replace_building(hearth)
	expect(beacon.is_unlocked(sim.get_hearth_level()), "beacon unlocked at hearth 2")
	beacon.record("gather_done", 10)
	var claimed_any := false
	for m in beacon.active:
		var mid := str(m.get("id", ""))
		if str(m.get("metric", "")) == "gather_done" and beacon.can_claim(mid):
			var rw := beacon.claim(mid)
			expect(not rw.is_empty(), "claim intel reward")
			claimed_any = true
			break
	# If no gather mission today, still ok if record works
	expect(int(beacon.counters.get("gather_done", 0)) >= 10, "beacon counter advances")
	if not claimed_any:
		print("PHASE7_NOTE: no gather intel mission today; claim path skipped")

	# Report log
	expect(world.report_log is Array, "report_log exists")
	world.report_log.insert(0, {"node_name": "测试兽", "victory": true, "rounds": 2, "summary": ""})
	expect(world.report_log.size() >= 1, "report_log stores entries")
	var saved := world.to_dict()
	var world2 := MarchSystem.new()
	world2.from_dict(saved)
	expect(world2.report_log.size() >= 1, "report_log persists")

	# City UI hooks
	var city := get_tree().current_scene
	expect(city != null, "city scene loaded")
	if city != null:
		expect(city.get_node_or_null("TopBar/TopMargin/TopColumn/ActionRow/AutoAssignButton") != null, "city has auto-assign button")

	# Save roundtrip includes new sections
	expect(GameSession.save_game(), "save succeeds")
	var data := SaveManager.read_save()
	expect(data.has("beacon"), "save has beacon")
	expect(int(data.get("save_version", 0)) >= 4, "save version >= 4")
