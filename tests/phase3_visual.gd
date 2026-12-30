extends Node
## Opens the hero screen and writes screenshots of recruitment, hero details
## and an exploration battle.

const OUT_DIR := "/Users/chai-peng/Desktop/project/frosthold-screenshots/phase3"


func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	SaveManager.delete_save()
	GameSession.start_new_game()
	await _settle()

	var heroes: HeroRoster = GameSession.heroes
	heroes.tickets = 6
	GameSession.open_heroes("recruit")
	await _settle()
	var view := get_tree().current_scene
	view._on_recruit()
	await _settle()
	view._on_recruit()
	await _settle()
	await _shot("01_recruitment.png")

	view._show_tab("heroes")
	# Pick a hero with two skills if owned, otherwise the first owned hero.
	var pick := ""
	for id in heroes.owned_ids():
		if (heroes.get_def(str(id)).get("skills", []) as Array).size() > 1:
			pick = str(id)
			break
	if pick.is_empty():
		pick = str(heroes.owned_ids()[0])
	heroes.hero_xp = 2000.0
	heroes.owned[pick]["shards"] = 12
	view.selected_hero = pick
	view._refresh()
	await _settle()
	await _shot("02_hero_details.png")

	view._show_tab("exploration")
	heroes.auto_formation()
	view._refresh()
	await _settle()
	await _shot("03_exploration_formation.png")
	view._on_start_battle()
	# Advance into the middle of the fight so skills and hp bars are visible.
	# Freeze automatic playback so the shot lands in the middle of the fight.
	view.set_process(false)
	for i in 22:
		if view.battle != null and not view.battle.finished:
			view.battle.advance(0.1)
		view._battle_field.queue_redraw()
		view._refresh_battle_log()
		await get_tree().process_frame
	print("BATTLE SHOT time %.1f finished %s" % [view.battle.time, str(view.battle.finished)])
	await _shot("04_exploration_battle.png")
	view.set_process(true)
	var guard := 0
	while view.battle != null and not view.battle.finished and guard < 2000:
		view.battle.advance(0.5)
		guard += 1
	await _settle()
	await _shot("05_exploration_result.png")

	if heroes.highest_cleared > 0:
		heroes.idle_seconds = 5400.0
		view._refresh()
		await _settle()
		await _shot("06_idle_rewards.png")

	view._back_to_city()
	await _settle()
	await _shot("07_city_with_hero_buttons.png")

	print("PHASE3_VISUAL: wrote screenshots to %s" % OUT_DIR)
	get_tree().quit(0)


func _settle() -> void:
	for i in 10:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	var path := "%s/%s" % [OUT_DIR, name]
	var err := img.save_png(path)
	if err != OK:
		push_error("Failed to save %s: %s" % [path, error_string(err)])
	print("SHOT %s" % path)
