extends Control
## Main menu: new game, continue, settings, quit.

@onready var continue_button: Button = %ContinueButton
@onready var new_game_button: Button = %NewGameButton
@onready var settings_button: Button = %SettingsButton
@onready var quit_button: Button = %QuitButton
@onready var status_label: Label = %StatusLabel
@onready var settings_panel: PanelContainer = %SettingsPanel
@onready var resolution_option: OptionButton = %ResolutionOption
@onready var fullscreen_check: CheckButton = %FullscreenCheck
@onready var confirm_panel: PanelContainer = %ConfirmPanel


func _ready() -> void:
	_reload_menu_background()
	theme = UiTheme.get_theme()
	continue_button.disabled = not SaveManager.has_save()
	status_label.text = "已找到存档，可以继续游戏。" if SaveManager.has_save() else "还没有存档。"
	settings_panel.visible = false
	confirm_panel.visible = false
	if SaveManager.has_save():
		# Probe the save so a damaged file is reported before the player clicks continue.
		SaveManager.read_save()
		if not SaveManager.last_load_error.is_empty() and not SaveManager.loaded_from_backup:
			status_label.text = SaveManager.last_load_error + "可以开始新游戏，损坏的文件会被保留。"
			continue_button.disabled = true
		elif SaveManager.loaded_from_backup:
			status_label.text = SaveManager.last_load_error
	if not SettingsManager.load_warning.is_empty():
		status_label.text = SettingsManager.load_warning
	if not DataLoader.load_errors.is_empty():
		status_label.text = "游戏数据加载失败，请重新安装游戏。"

	continue_button.pressed.connect(_on_continue)
	new_game_button.pressed.connect(_on_new_game)
	settings_button.pressed.connect(func() -> void: DesktopShell.open_settings())
	quit_button.pressed.connect(_on_quit)
	%SettingsCloseButton.pressed.connect(func() -> void: settings_panel.visible = false)
	%ConfirmYesButton.pressed.connect(_start_new_game)
	%ConfirmNoButton.pressed.connect(func() -> void: confirm_panel.visible = false)

	if continue_button.disabled:
		new_game_button.grab_focus()
	else:
		continue_button.grab_focus()


func _on_continue() -> void:
	if not GameSession.continue_game():
		var reason := SaveManager.last_load_error
		status_label.text = (reason if not reason.is_empty() else "存档读取失败。") + "请开始新游戏。"
		continue_button.disabled = true


func _on_new_game() -> void:
	if SaveManager.has_save():
		confirm_panel.visible = true
	else:
		_start_new_game()


func _start_new_game() -> void:
	confirm_panel.visible = false
	GameSession.start_new_game()


func _on_quit() -> void:
	get_tree().quit()

func _reload_menu_background() -> void:
	# Always reload from the PNG on disk so a freshly baked menu_bg is visible.
	var bg := get_node_or_null("Background") as TextureRect
	if bg == null:
		return
	var path := ProjectSettings.globalize_path("res://assets/ui/menu_bg.png")
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		var tex = ResourceLoader.load("res://assets/ui/menu_bg.png", "", ResourceLoader.CACHE_MODE_IGNORE)
		if tex != null:
			bg.texture = tex
		return
	bg.texture = ImageTexture.create_from_image(img)

