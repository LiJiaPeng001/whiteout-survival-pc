extends Node
## Opens the city, advances time through day/night/blizzard beats,
## and writes PNG screenshots for visual acceptance.

const OUT_DIR := "user://phase2_shots"
const DESKTOP_DIR := "/Users/chai-peng/Desktop/project/frosthold-screenshots"


func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(DESKTOP_DIR)
	SaveManager.delete_save()
	GameSession.start_new_game()
	await get_tree().process_frame
	await get_tree().process_frame
	await _settle()
	await _shot("01_new_camp.png")

	var sim: CitySim = GameSession.sim
	for rid in ["food", "wood", "fuel", "metal"]:
		sim.resources[rid] = 5000.0
	# Select hearth via map signal path if possible.
	var city := get_tree().current_scene
	if city and city.has_method("_on_building_selected"):
		city._on_building_selected("hearth")
	await _settle()
	await _shot("02_hearth_selected.png")

	sim.start_upgrade("hearth")
	GameClock.set_speed(4.0)
	for i in 30:
		await get_tree().process_frame
	await _shot("03_hearth_upgrading.png")

	for i in 200:
		GameClock.advance(0.5)
		if sim.build_queue_uid.is_empty():
			break
	await _settle()
	await _shot("04_hearth_level2.png")

	# Force night look.
	GameClock.sim_seconds = float(GameClock.get_day() - 1) * GameClock.SECONDS_PER_DAY + (21.0 / 24.0) * GameClock.SECONDS_PER_DAY
	await _settle()
	await _shot("05_night.png")

	# Blizzard.
	sim.blizzard_remaining = 80.0
	sim.weather_id = "blizzard"
	await _settle()
	await _shot("06_blizzard.png")

	print("PHASE2_VISUAL: wrote screenshots to %s and %s" % [ProjectSettings.globalize_path(OUT_DIR), DESKTOP_DIR])
	get_tree().quit(0)


func _settle() -> void:
	for i in 8:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	var user_path := "%s/%s" % [OUT_DIR, name]
	var err := img.save_png(user_path)
	if err != OK:
		push_error("Failed to save %s: %s" % [user_path, error_string(err)])
	var desktop_path := "%s/%s" % [DESKTOP_DIR, name]
	img.save_png(desktop_path)
	print("SHOT %s" % desktop_path)
