class_name ButtonBase
extends Button
## Theme-backed base button with cached styles.

## Cached normal surface shared by every button instance.
static var _cached_normal_style: StyleBoxFlat = null
## Cached hover surface shared by every button instance.
static var _cached_hover_style: StyleBoxFlat = null
## Cached pressed surface shared by every button instance.
static var _cached_pressed_style: StyleBoxFlat = null
## Cached focus surface shared by every button instance.
static var _cached_focus_style: StyleBoxFlat = null
## Cached disabled surface shared by every button instance.
static var _cached_disabled_style: StyleBoxFlat = null


## Clears cached styles so tests can rebuild them.
static func reset_test_state() -> void:
	_cached_normal_style = null
	_cached_hover_style = null
	_cached_pressed_style = null
	_cached_focus_style = null
	_cached_disabled_style = null


## Builds one bordered box in the given color with theme side margins.
## Height stays fixed through custom_minimum_size in _ready, so the top
## and bottom margins stay at zero.
static func _make_style(box_color: Color) -> StyleBoxFlat:
	var box_style := StyleBoxFlat.new()
	box_style.bg_color = box_color
	box_style.set_border_width_all(UiTheme.BORDER_WIDTH)
	box_style.border_color = UiTheme.BORDER_COLOR
	box_style.set_corner_radius_all(UiTheme.SIZE_XXS)
	box_style.content_margin_left = UiTheme.SIZE_M
	box_style.content_margin_right = UiTheme.SIZE_M
	return box_style


## Applies the theme states. The cached styles are shared by every
## button, so never change them after creation.
func _ready() -> void:
	UiTheme.apply_pointer_cursor(self)
	if _cached_normal_style == null:
		_cached_normal_style = _make_style(UiTheme.BACKGROUND_PRIMARY)
	if _cached_hover_style == null:
		_cached_hover_style = _make_style(UiTheme.BACKGROUND_HOVER)
	if _cached_pressed_style == null:
		_cached_pressed_style = _make_style(UiTheme.BACKGROUND_PRESSED)
	if _cached_focus_style == null:
		_cached_focus_style = _make_style(UiTheme.BACKGROUND_HOVER)
		_cached_focus_style.set_border_width_all(UiTheme.FOCUS_BORDER_WIDTH)
	if _cached_disabled_style == null:
		_cached_disabled_style = _make_style(UiTheme.BACKGROUND_DISABLED)
	UiTheme.apply_button_overrides(
		self,
		_cached_normal_style,
		_cached_hover_style,
		_cached_pressed_style,
		_cached_focus_style,
		_cached_disabled_style
	)
	custom_minimum_size = Vector2(0, UiTheme.SIZE_XL)
	if not button_down.is_connected(_play_click_sound):
		button_down.connect(_play_click_sound)


## Plays the click sound on press, while actions stay on release so a
## press can still be cancelled by dragging off.
func _play_click_sound() -> void:
	AudioManager.play_click(self)
