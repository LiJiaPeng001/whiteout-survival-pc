extends Node
## Headless phase 3 checks: heroes, recruitment, development, exploration, idle rewards.

var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	await get_tree().process_frame
	await _run()
	if failures.is_empty():
		print("PHASE3_CHECK: PASS (%d checks)" % checks)
		get_tree().quit(0)
	else:
		for f in failures:
			print("PHASE3_CHECK FAIL: %s" % f)
		print("PHASE3_CHECK: FAIL (%d of %d checks failed)" % [failures.size(), checks])
		get_tree().quit(1)


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _run() -> void:
	SaveManager.delete_save()
	expect(FileAccess.file_exists("res://data/heroes.json"), "heroes.json exists")
	GameSession.start_new_game()
	await _frames(3)
	var heroes: HeroRoster = GameSession.heroes
	expect(heroes != null, "hero roster created")
	expect(heroes.defs.size() == 9, "9 hero definitions, got %d" % heroes.defs.size())

	# Data: three troop classes, rarities, exploration skills, original names.
	var classes := {}
	var rarities := {}
	var banned := ["格温", "赫克托", "米娅", "莫莉", "Gwen", "Hector", "Mia", "Molly"]
	var skills_ok := true
	for def in heroes.defs:
		classes[str(def.get("troop_class", ""))] = true
		rarities[str(def.get("rarity", ""))] = true
		if (def.get("skills", []) as Array).is_empty():
			skills_ok = false
		for b in banned:
			expect(not str(def.get("name_zh", "")).contains(b), "hero name is original: %s" % def.get("name_zh", ""))
	expect(classes.has("infantry") and classes.has("lancer") and classes.has("marksman") and classes.size() == 3, "three troop classes present")
	expect(rarities.size() >= 2, "multiple rarities present")
	expect(skills_ok, "every hero has exploration skills")
	expect(heroes.owned.size() == 2, "2 starting heroes, got %d" % heroes.owned.size())
	expect(heroes.formation_count() == 2, "starting heroes auto placed")
	expect(heroes.tickets >= 1, "starting recruitment tickets")

	# Recruitment.
	var tickets0 := heroes.tickets
	var owned0 := heroes.owned.size()
	var shards0 := 0
	for def in heroes.defs:
		shards0 += heroes.get_shards(str(def.id))
	var result := heroes.recruit()
	expect(bool(result.get("ok", false)), "recruit succeeds with tickets")
	expect(heroes.tickets == tickets0 - 1, "recruit spends a ticket")
	var shards1 := 0
	for def in heroes.defs:
		shards1 += heroes.get_shards(str(def.id))
	expect(heroes.owned.size() == owned0 + 1 or shards1 > shards0, "recruit grants a hero or shards")
	heroes.tickets = 0
	expect(not bool(heroes.recruit().get("ok", true)), "recruit fails without tickets")
	# Recruit until every hero is owned, to exercise duplicates.
	heroes.tickets = 200
	for i in 200:
		heroes.recruit()
		if heroes.owned.size() == heroes.defs.size():
			break
	expect(heroes.owned.size() >= 3, "recruitment can unlock more heroes, owned %d" % heroes.owned.size())

	# Development: level and stars.
	var hid := str(heroes.owned_ids()[0])
	heroes.hero_xp = 100000.0
	var lvl0 := heroes.get_level(hid)
	var power0 := heroes.power_of(hid)
	expect(heroes.level_up(hid), "level up succeeds")
	expect(heroes.get_level(hid) == lvl0 + 1, "level increased")
	expect(heroes.power_of(hid) > power0, "power grows with level")
	while heroes.get_level(hid) < heroes.level_cap_for_stars(heroes.get_stars(hid)):
		if not heroes.level_up(hid):
			break
	expect(not heroes.level_up(hid), "level blocked at star cap")
	var stars0 := heroes.get_stars(hid)
	heroes.owned[hid]["shards"] = 1000
	expect(heroes.star_up(hid), "star up succeeds with shards")
	expect(heroes.get_stars(hid) == stars0 + 1, "stars increased")
	expect(heroes.level_up(hid), "level up possible after star up")
	heroes.owned[hid]["shards"] = 0
	expect(not bool(heroes.can_star_up(hid).ok), "star up blocked without shards")

	# Formation: max 5, front/back rows, swapping.
	heroes.auto_formation()
	expect(heroes.formation_count() == mini(5, heroes.owned.size()), "auto formation fills up to 5")
	expect(HeroRoster.slot_row(0) == "front" and HeroRoster.slot_row(1) == "front", "slots 0-1 front row")
	expect(HeroRoster.slot_row(2) == "back" and HeroRoster.slot_row(4) == "back", "slots 2-4 back row")
	var a := str(heroes.formation[0])
	var b := str(heroes.formation[2])
	if a != "" and b != "":
		heroes.set_slot(2, a)
		expect(str(heroes.formation[2]) == a and str(heroes.formation[0]) == b, "placing a deployed hero swaps slots")
	heroes.clear_slot(4)
	var count_after_clear := heroes.formation_count()
	expect(count_after_clear <= 4, "slot can be cleared")
	heroes.auto_formation()

	# Idle locked before first clear.
	expect(not heroes.can_claim_idle(), "idle rewards locked before clearing stage 1")

	# Battle: a weak team loses later stages, strong team wins early ones.
	var battle := heroes.create_battle()
	expect(battle != null, "battle created for next stage")
	expect(battle.stage == 1, "first battle is stage 1")
	var ally_front := 0
	for u in battle.units:
		if str(u.side) == "ally" and str(u.row) == "front":
			ally_front += 1
	expect(ally_front <= 2, "at most 2 allies in front row")
	battle.run_to_end()
	expect(battle.finished, "auto battle finishes")
	var won := battle.victory
	var reward := heroes.apply_battle_result(1, won)
	if won:
		expect(heroes.highest_cleared == 1, "victory advances stage")
		expect(not reward.is_empty(), "victory grants reward")
	else:
		expect(heroes.highest_cleared == 0, "defeat does not advance stage")

	# Make the team strong and clear several stages.
	for id in heroes.owned:
		heroes.owned[id]["stars"] = 3
		heroes.owned[id]["level"] = 25
	heroes.auto_formation()
	var cleared_before := heroes.highest_cleared
	for i in 6:
		var bt := heroes.create_battle()
		if bt == null:
			break
		bt.run_to_end()
		if not bt.victory:
			break
		var rw := heroes.apply_battle_result(bt.stage, true)
		GameSession.grant_city_reward(rw)
	expect(heroes.highest_cleared > cleared_before, "stages advance with developed heroes (%d -> %d)" % [cleared_before, heroes.highest_cleared])
	expect(heroes.apply_battle_result(heroes.highest_cleared, true).is_empty(), "cannot re-clear an old stage")
	expect(heroes.apply_battle_result(heroes.next_stage(), false).is_empty(), "loss gives no reward")

	# Front row protection: back row enemies are not targetable while front lives.
	var probe := heroes.create_battle()
	if probe != null:
		var target: Dictionary = probe._pick_target("ally")
		expect(not target.is_empty() and str(target.row) == "front", "targets enemy front row first")

	# Idle rewards accumulate with real elapsed time (not game-speed) and can be claimed.
	heroes.idle_seconds = 0.0
	GameClock.set_paused(false)
	GameClock.set_speed(4.0)
	for i in 40:
		GameClock.advance(10.0)
	expect(heroes.idle_seconds >= 399.0, "idle uses real time even at 4x, got %f" % heroes.idle_seconds)
	expect(heroes.idle_seconds < 500.0, "idle not multiplied by game speed, got %f" % heroes.idle_seconds)
	GameClock.set_speed(1.0)
	heroes.idle_seconds = heroes.idle_cap() * 2.0
	heroes.add_offline_seconds(0.0)
	expect(is_equal_approx(heroes.idle_seconds, heroes.idle_cap()), "idle time capped")
	# Pause freezes the city, so idle rewards must freeze too.
	heroes.idle_seconds = 10.0
	var paused_before := heroes.idle_seconds
	GameClock.set_paused(true)
	for i in 5:
		GameClock.advance(1.0)
	expect(is_equal_approx(heroes.idle_seconds, paused_before), "idle does not accrue while paused, got %f" % heroes.idle_seconds)
	GameClock.set_paused(false)
	heroes.idle_seconds = 3600.0
	var pending := heroes.idle_pending()
	expect(int(pending.hero_xp) > 0, "idle pending xp > 0")
	var xp_before := heroes.hero_xp
	var food_before := float(GameSession.sim.resources.get("food", 0.0))
	var claimed := GameSession.claim_idle_rewards()
	expect(not claimed.is_empty(), "idle rewards claimed")
	expect(heroes.hero_xp >= xp_before + float(pending.hero_xp) - 0.01, "claim adds hero xp")
	expect(float(GameSession.sim.resources.get("food", 0.0)) > food_before, "claim adds food")
	expect(heroes.idle_seconds == 0.0, "idle timer resets after claim")
	expect(GameSession.claim_idle_rewards().is_empty(), "cannot claim twice immediately")

	# Save / reload keeps hero state.
	var saved_cleared := heroes.highest_cleared
	var saved_owned := heroes.owned.size()
	var saved_level := heroes.get_level(hid)
	var saved_stars := heroes.get_stars(hid)
	var saved_formation := heroes.formation.duplicate()
	heroes.tickets = 7
	expect(GameSession.save_game(), "save ok")
	GameSession.active = false
	GameClock.stop()
	expect(GameSession.load_game(), "reload ok")
	var h2: HeroRoster = GameSession.heroes
	expect(h2.highest_cleared == saved_cleared, "reloaded stage progress")
	expect(h2.owned.size() == saved_owned, "reloaded owned heroes")
	expect(h2.get_level(hid) == saved_level and h2.get_stars(hid) == saved_stars, "reloaded level and stars")
	expect(h2.formation == saved_formation, "reloaded formation")
	expect(h2.tickets == 7, "reloaded tickets")

	# Old phase 2 save without hero data still loads with defaults.
	var raw := SaveManager.read_save()
	raw.erase("heroes")
	SaveManager.write_save(raw)
	expect(GameSession.load_game(), "phase 2 save loads")
	expect(GameSession.heroes != null and GameSession.heroes.owned.size() == 2, "missing hero data gets defaults")

	# UI: city buttons and hero screen tabs.
	GameSession.active = true
	GameClock.start()
	get_tree().change_scene_to_file("res://scenes/city.tscn")
	await _frames(3)
	var city := get_tree().current_scene
	expect(city.find_child("Open_heroes", true, false) != null, "city has hero button")
	expect(city.find_child("Open_recruit", true, false) != null, "city has recruit button")
	expect(city.find_child("Open_exploration", true, false) != null, "city has exploration button")
	for t in ["heroes", "recruit", "exploration"]:
		GameSession.open_heroes(t)
		await _frames(3)
		var view := get_tree().current_scene
		expect(view != null and view.name == "HeroesView", "hero screen opens for %s" % t)
		expect(view.get("tab") == t, "hero screen shows %s tab" % t)
	var hv := get_tree().current_scene
	hv._on_start_battle()
	await _frames(5)
	expect(hv.battle != null, "battle starts from exploration tab")
	var guard := 0
	while hv.battle != null and not hv.battle.finished and guard < 3000:
		hv.battle.advance(0.5)
		guard += 1
	await _frames(2)
	expect(hv.battle.finished, "UI battle finishes")
	hv._back_to_city()
	await _frames(3)
	expect(get_tree().current_scene.name == "CityView", "back to city from hero screen")
