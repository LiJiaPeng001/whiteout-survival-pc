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
	theme = UiTheme.get_theme()
	continue_button.disabled = not SaveManager.has_save()
	status_label.text = "已找到存档，可以继续游戏。" if SaveManager.has_save() else "还没有存档。"
	settings_panel.visible = false
	confirm_panel.visible = false

	resolution_option.clear()
	for res in SettingsManager.RESOLUTIONS:
		resolution_option.add_item("%d × %d" % [res.x, res.y])
	var current := SettingsManager.RESOLUTIONS.find(SettingsManager.resolution)
	resolution_option.select(maxi(current, 0))
	fullscreen_check.button_pressed = SettingsManager.fullscreen

	continue_button.pressed.connect(_on_continue)
	new_game_button.pressed.connect(_on_new_game)
	settings_button.pressed.connect(func() -> void: settings_panel.visible = true)
	quit_button.pressed.connect(_on_quit)
	%SettingsCloseButton.pressed.connect(func() -> void: settings_panel.visible = false)
	%ConfirmYesButton.pressed.connect(_start_new_game)
	%ConfirmNoButton.pressed.connect(func() -> void: confirm_panel.visible = false)
	resolution_option.item_selected.connect(_on_resolution_selected)
	fullscreen_check.toggled.connect(func(on: bool) -> void: SettingsManager.set_fullscreen(on))

	if continue_button.disabled:
		new_game_button.grab_focus()
	else:
		continue_button.grab_focus()


func _on_continue() -> void:
	if not GameSession.continue_game():
		status_label.text = "存档读取失败，请开始新游戏。"
		continue_button.disabled = true


func _on_new_game() -> void:
	if SaveManager.has_save():
		confirm_panel.visible = true
	else:
		_start_new_game()


func _start_new_game() -> void:
	confirm_panel.visible = false
	GameSession.start_new_game()


func _on_resolution_selected(index: int) -> void:
	if index >= 0 and index < SettingsManager.RESOLUTIONS.size():
		SettingsManager.set_resolution(SettingsManager.RESOLUTIONS[index])


func _on_quit() -> void:
	get_tree().quit()
