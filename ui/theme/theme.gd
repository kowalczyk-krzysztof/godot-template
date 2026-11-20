class_name UiTheme
extends RefCounted
## Theme values and overrides used by shared UI components.


## Small corner radius used by button styles.
const SIZE_XXS := 2
## Horizontal button content padding.
const SIZE_M := 12
## Base button minimum height.
const SIZE_XL := 32
## Base button surface.
const BACKGROUND_PRIMARY := Color(0.045, 0.06, 0.09, 1.0)
## Base button text.
const TEXT_PRIMARY := Color(1.0, 1.0, 1.0, 1.0)
## Hovered and focused button surface.
const BACKGROUND_HOVER := Color(0.135, 0.18, 0.27, 1.0)
## Pressed button surface.
const BACKGROUND_PRESSED := Color(0.07, 0.09, 0.12, 1.0)
## Disabled button surface.
const BACKGROUND_DISABLED := Color(0.10, 0.115, 0.14, 1.0)
## Disabled button text.
const TEXT_DISABLED := Color(0.55, 0.585, 0.64, 1.0)
## Button border color.
const BORDER_COLOR := Color(0.93, 0.96, 1.0, 1.0)
## Button border width.
const BORDER_WIDTH := 1
## Focus border width keeps keyboard focus visible.
const FOCUS_BORDER_WIDTH := BORDER_WIDTH + 1


## Applies the shared style and text colors to a base button.
static func apply_button_overrides(
	button: Button,
	normal_style: StyleBox,
	hover_style: StyleBox,
	pressed_style: StyleBox,
	focus_style: StyleBox,
	disabled_style: StyleBox
) -> void:
	button.add_theme_stylebox_override("normal", normal_style)
	button.add_theme_stylebox_override("hover", hover_style)
	button.add_theme_stylebox_override("pressed", pressed_style)
	button.add_theme_stylebox_override("focus", focus_style)
	button.add_theme_stylebox_override("disabled", disabled_style)
	button.add_theme_color_override("font_color", TEXT_PRIMARY)
	button.add_theme_color_override("font_hover_color", TEXT_PRIMARY)
	button.add_theme_color_override("font_pressed_color", TEXT_PRIMARY)
	button.add_theme_color_override("font_focus_color", TEXT_PRIMARY)
	button.add_theme_color_override("font_hover_pressed_color", TEXT_PRIMARY)
	button.add_theme_color_override("font_disabled_color", TEXT_DISABLED)


## Shows the pointing hand over the base button.
static func apply_pointer_cursor(control: Control) -> void:
	if control == null:
		return
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
