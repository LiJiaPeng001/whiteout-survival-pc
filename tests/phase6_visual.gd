extends Node
## Screenshots for phase 6: guide, settings, zoom.

const OUT_DIR := "/Users/chai-peng/Desktop/project/frosthold-screenshots/phase6"


func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	SaveManager.delete_save()
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	get_tree().root.add_child(menu)
	await _settle()
	DesktopShell.open_settings()
	await _settle()
	await _shot("01_menu_settings.png")
	DesktopShell.close_settings()
	menu.queue_free()
	await _settle()

	GameSession.start_new_game()
	await _settle()
	await _shot("02_city_guide.png")
	var city := get_tree().current_scene
	var guide: Node = city.find_child("TutorialPanel", true, false)
	guide.show_step(5)
	await _settle()
	await _shot("03_city_guide_controls.png")
	guide.find_child("GuideSkip", true, false).pressed.emit()
	await _settle()
	city._on_building_selected("hearth")
	await _settle()
	await _shot("04_city_after_guide.png")
	var map: Control = city.get_node("%CityMap")
	map.zoom_center(1.25)
	map.zoom_center(1.25)
	await _settle()
	await _shot("05_city_zoom_in.png")
	map.reset_view()
	map.zoom_center(0.7)
	await _settle()
	await _shot("06_city_zoom_out.png")
	map.reset_view()
	DesktopShell.open_settings()
	await _settle()
	await _shot("07_city_settings.png")
	DesktopShell.close_settings()
	print("PHASE6_VISUAL done")
	get_tree().quit(0)


func _settle() -> void:
	for i in 10:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	var path := "%s/%s" % [OUT_DIR, name]
	img.save_png(path)
	print("SHOT %s" % path)
