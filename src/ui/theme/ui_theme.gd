class_name UiTheme
extends RefCounted
## Builds the basic UI theme in code so the look stays in one place.
## Uses a system CJK font so Simplified Chinese text renders.

const COLOR_BG := Color("0f1b2d")
const COLOR_PANEL := Color(0.09, 0.15, 0.24, 0.92)
const COLOR_PANEL_BORDER := Color("3d5a80")
const COLOR_BUTTON := Color("1f3b5c")
const COLOR_BUTTON_HOVER := Color("2c5282")
const COLOR_BUTTON_PRESSED := Color("17304d")
const COLOR_BUTTON_DISABLED := Color("1a2433")
const COLOR_ACCENT := Color("f2b35c")
const COLOR_TEXT := Color("e8eef6")
const COLOR_TEXT_MUTED := Color("9fb3c8")

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


static func _build() -> Theme:
	var theme := Theme.new()

	var font := SystemFont.new()
	font.font_names = PackedStringArray(["PingFang SC", "Hiragino Sans GB", "Heiti SC", "Microsoft YaHei", "Noto Sans CJK SC", "Noto Sans SC"])
	theme.default_font = font
	theme.default_font_size = 20

	theme.set_color("font_color", "Label", COLOR_TEXT)
	theme.set_color("font_color", "Button", COLOR_TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", COLOR_ACCENT)
	theme.set_color("font_disabled_color", "Button", Color("5d6b7c"))
	theme.set_color("font_color", "OptionButton", COLOR_TEXT)
	theme.set_color("font_color", "CheckButton", COLOR_TEXT)

	theme.set_stylebox("normal", "Button", _box(COLOR_BUTTON, COLOR_PANEL_BORDER))
	theme.set_stylebox("hover", "Button", _box(COLOR_BUTTON_HOVER, COLOR_ACCENT))
	theme.set_stylebox("pressed", "Button", _box(COLOR_BUTTON_PRESSED, COLOR_ACCENT))
	theme.set_stylebox("disabled", "Button", _box(COLOR_BUTTON_DISABLED, Color("2a3646")))
	theme.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), COLOR_ACCENT))

	theme.set_stylebox("normal", "OptionButton", _box(COLOR_BUTTON, COLOR_PANEL_BORDER))
	theme.set_stylebox("hover", "OptionButton", _box(COLOR_BUTTON_HOVER, COLOR_ACCENT))
	theme.set_stylebox("pressed", "OptionButton", _box(COLOR_BUTTON_PRESSED, COLOR_ACCENT))

	theme.set_stylebox("panel", "PanelContainer", _box(COLOR_PANEL, COLOR_PANEL_BORDER, 10, 16))
	theme.set_stylebox("panel", "Panel", _box(COLOR_PANEL, COLOR_PANEL_BORDER, 10, 16))
	return theme


static func _box(bg: Color, border: Color, radius: int = 8, margin: int = 12) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(radius)
	box.content_margin_left = margin
	box.content_margin_right = margin
	box.content_margin_top = margin * 0.6
	box.content_margin_bottom = margin * 0.6
	return box
