class_name ConsoleRender
extends RefCounted
## Shared helpers for console text and row rendering.

## Child node name for the selectable readout inside every message row.
const ROW_LABEL_NAME := "MessageText"

## Cached hex string for the timestamp tone.
static var _hex_timestamp := ""
## Cached hex string for the command tone.
static var _hex_command := ""
## Cached hex string for the output tone.
static var _hex_output := ""
## Cached hex string for the accent tone.
static var _hex_accent := ""
## Cached hex string for the success tone.
static var _hex_success := ""
## Cached hex string for the warning tone.
static var _hex_warning := ""
## Cached hex string for the error tone.
static var _hex_error := ""


## Clears the cached palette before each project test.
static func reset_test_state() -> void:
	_hex_timestamp = ""
	_hex_command = ""
	_hex_output = ""
	_hex_accent = ""
	_hex_success = ""
	_hex_warning = ""
	_hex_error = ""


## Groups flat key=value lines by leading tag for display.
static func pretty_render(flat_lines: Array[String]) -> Array[String]:
	var pretty_lines: Array[String] = []
	var current_section := ""
	for flat_line in flat_lines:
		var line_tokens := _split_flat_tokens(flat_line)
		if line_tokens.is_empty():
			continue
		var head_token := line_tokens[0]
		if not head_token.contains("="):
			if head_token != current_section:
				current_section = head_token
				pretty_lines.append(head_token + ConsoleTuning.PRETTY_SECTION_SUFFIX)
			for rest_token in line_tokens.slice(1):
				pretty_lines.append(ConsoleTuning.PRETTY_INDENT + _pretty_token(rest_token))
		else:
			if current_section != ConsoleTuning.PRETTY_MISC_SECTION:
				current_section = ConsoleTuning.PRETTY_MISC_SECTION
				pretty_lines.append(
					ConsoleTuning.PRETTY_MISC_SECTION + ConsoleTuning.PRETTY_SECTION_SUFFIX
				)
			for line_token in line_tokens:
				pretty_lines.append(ConsoleTuning.PRETTY_INDENT + _pretty_token(line_token))
	# Indents widen clipped flat lines back past the cap, so clip again and
	# keep every rendered line inside the shared limit.
	for pretty_index in pretty_lines.size():
		pretty_lines[pretty_index] = ConsoleTuning.clip_line(pretty_lines[pretty_index])
	return pretty_lines


## Splits one flat line on spaces outside parentheses, brackets, and
## double-quoted phrases, so vector values like (1.20, 0.55, 4.10) and
## grouped values like [a b] or "a b" survive as single tokens. A line
## with an odd quote count keeps its quotes literal, so one stray quote
## never merges the rest of the line.
static func _split_flat_tokens(flat_line: String) -> Array[String]:
	var line_tokens: Array[String] = []
	var token_start := 0
	var paren_depth := 0
	var bracket_depth := 0
	var in_quotes := false
	var honor_quotes := flat_line.count('"') % 2 == 0
	var open_paren := "(".unicode_at(0)
	var close_paren := ")".unicode_at(0)
	var open_bracket := "[".unicode_at(0)
	var close_bracket := "]".unicode_at(0)
	var quote_mark := '"'.unicode_at(0)
	var space_code := " ".unicode_at(0)
	for token_index in flat_line.length():
		var token_code := flat_line.unicode_at(token_index)
		if token_code == quote_mark and honor_quotes:
			in_quotes = not in_quotes
		elif not in_quotes:
			if token_code == open_paren:
				paren_depth += 1
			elif token_code == close_paren:
				paren_depth = maxi(0, paren_depth - 1)
			elif token_code == open_bracket:
				bracket_depth += 1
			elif token_code == close_bracket:
				bracket_depth = maxi(0, bracket_depth - 1)
			elif token_code == space_code and paren_depth == 0 and bracket_depth == 0:
				if token_index > token_start:
					line_tokens.append(flat_line.substr(token_start, token_index - token_start))
				token_start = token_index + 1
	if token_start < flat_line.length():
		line_tokens.append(flat_line.substr(token_start))
	return line_tokens


## Renders one flat token for display: key=value pairs become key: value.
static func _pretty_token(flat_token: String) -> String:
	var separator_index := flat_token.find("=")
	if separator_index < 0:
		return flat_token
	return flat_token.left(separator_index) + ": " + flat_token.substr(separator_index + 1)


## Fills the palette hex cache on first use; tuning colors are const.
static func _ensure_hex_cache() -> void:
	if not _hex_timestamp.is_empty():
		return
	_hex_timestamp = ConsoleTuning.TIMESTAMP_COLOR.to_html()
	_hex_command = ConsoleTuning.COMMAND_COLOR.to_html()
	_hex_output = ConsoleTuning.OUTPUT_COLOR.to_html()
	_hex_accent = ConsoleTuning.ACCENT_COLOR.to_html()
	_hex_success = ConsoleTuning.SUCCESS_COLOR.to_html()
	_hex_warning = ConsoleTuning.WARNING_COLOR.to_html()
	_hex_error = ConsoleTuning.ERROR_COLOR.to_html()


## Builds a flat panel style with shared margins and corner radius.
static func _new_flat(
	box_color: Color, corner_radius: int, margin_x: float, margin_y: float
) -> StyleBoxFlat:
	var box_style := StyleBoxFlat.new()
	box_style.bg_color = box_color
	box_style.set_corner_radius_all(corner_radius)
	box_style.content_margin_left = margin_x
	box_style.content_margin_right = margin_x
	box_style.content_margin_top = margin_y
	box_style.content_margin_bottom = margin_y
	return box_style


## Builds a padded style for one history-row tint.
static func make_row_style(row_tint: Color) -> StyleBoxFlat:
	return _new_flat(
		row_tint,
		ConsoleTuning.MESSAGE_CORNER_RADIUS,
		ConsoleTuning.MESSAGE_MARGIN_X,
		ConsoleTuning.MESSAGE_MARGIN_Y
	)


## Panel background in the row tints, without their padding: using
## a row style as the panel background would inset the whole console by
## its content margins.
static func make_panel_style(row_tint: Color) -> StyleBoxFlat:
	return _new_flat(row_tint, 0, 0.0, 0.0)


## Chat surface shared by the panel, the scrolls, and the input: the
## chat background with a hairline divider edge against the game. The
## open list paints its row tint over it instead, so the two backdrops
## never stack.
static func make_chat_background() -> StyleBoxFlat:
	var chat_style := _new_flat(ConsoleTuning.CHAT_BACKGROUND, 0, 0.0, 0.0)
	chat_style.set_border_width_all(ConsoleTuning.HAIRLINE_WIDTH)
	chat_style.border_color = ConsoleTuning.DIVIDER_COLOR
	return chat_style


## Input field skin: the chat background with a hairline divider edge,
## swapped for the timestamp tone while the input holds focus. Both
## states share geometry, so focusing never shifts the text.
static func make_input_style(input_focused: bool) -> StyleBoxFlat:
	var input_style := _new_flat(
		ConsoleTuning.CHAT_BACKGROUND,
		ConsoleTuning.MESSAGE_CORNER_RADIUS,
		ConsoleTuning.MESSAGE_MARGIN_X,
		ConsoleTuning.MESSAGE_MARGIN_Y
	)
	input_style.set_border_width_all(ConsoleTuning.HAIRLINE_WIDTH)
	input_style.border_color = (
		ConsoleTuning.TIMESTAMP_COLOR if input_focused else ConsoleTuning.DIVIDER_COLOR
	)
	return input_style


## Creates a selectable row with optional tint and wrapping. Rows do not
## take keyboard focus.
static func build_row(
	rendered_text: String, row_tint: StyleBoxFlat, wrap_lines: bool = true
) -> PanelContainer:
	var row_panel := PanelContainer.new()
	row_panel.focus_mode = Control.FOCUS_NONE
	if row_tint != null:
		row_panel.add_theme_stylebox_override("panel", row_tint)
	var row_text := RichTextLabel.new()
	row_text.name = ROW_LABEL_NAME
	row_text.bbcode_enabled = true
	row_text.autowrap_mode = (
		TextServer.AUTOWRAP_WORD_SMART if wrap_lines else TextServer.AUTOWRAP_OFF
	)
	row_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_text.scroll_active = false
	row_text.fit_content = true
	row_text.selection_enabled = true
	row_text.text = rendered_text
	# Last: enabling selection upgrades the label into TAB travel on some
	# builds, so drop it back out after every property lands.
	row_text.focus_mode = Control.FOCUS_NONE
	row_panel.add_child(row_text)
	return row_panel


## Builds one full-width row for the given message fields, tinted by the caller.
static func build_message_row(
	message_stamp: String,
	message_command: String,
	message_outputs: PackedStringArray,
	row_tint: StyleBoxFlat
) -> PanelContainer:
	return build_row(render_block(message_stamp, message_command, message_outputs), row_tint)


## Renders the timestamp, command, and outputs with console colors.
## ok:, warn:, err:, and " err=" select output status colors.
static func render_block(
	message_stamp: String, message_command: String, message_outputs: PackedStringArray
) -> String:
	_ensure_hex_cache()
	var block_lines: Array[String] = []
	block_lines.append(
		(
			"[color=#%s]%s[/color] [color=#%s]%s[/color]"
			% [
				_hex_timestamp,
				escape_bbcode(message_stamp),
				_hex_command,
				escape_bbcode(message_command)
			]
		)
	)
	for output_line in message_outputs:
		block_lines.append(
			"[color=#%s]%s[/color]" % [_output_hex(output_line), escape_bbcode(output_line)]
		)
	return "\n".join(block_lines)


## Chooses a cached output color from its status marker.
static func _output_hex(output_line: String) -> String:
	_ensure_hex_cache()
	var stripped_line := output_line.strip_edges(true, false)
	if stripped_line.begins_with("ok:"):
		return _hex_success
	if stripped_line.begins_with("warn:"):
		return _hex_warning
	if stripped_line.begins_with("err:") or stripped_line.contains(" err="):
		return _hex_error
	return _hex_output


## Builds a completion row with indentation, a selection marker, and a description.
static func suggest_row_text(
	row_depth: int, row_name: String, row_description: String, row_selected: bool
) -> String:
	_ensure_hex_cache()
	var row_indent := ConsoleTuning.SUGGEST_INDENT.repeat(row_depth)
	var row_marker := (
		ConsoleTuning.SUGGEST_MARKER_SELECTED
		if row_selected
		else ConsoleTuning.SUGGEST_MARKER_UNSELECTED
	)
	if row_depth > 0:
		row_marker = (
			ConsoleTuning.SUGGEST_CHILD_MARKER_SELECTED
			if row_selected
			else ConsoleTuning.SUGGEST_CHILD_MARKER_UNSELECTED
		)
	var name_hex := _hex_accent if row_selected else _hex_command
	return (
		"%s[color=#%s]%s[/color][color=#%s]%s[/color] [color=#%s]%s[/color]"
		% [
			row_indent,
			_hex_timestamp,
			escape_bbcode(row_marker),
			name_hex,
			escape_bbcode(row_name),
			_hex_output,
			escape_bbcode(row_description)
		]
	)


## Escapes brackets so typed commands and output never break the tint markup.
static func escape_bbcode(raw_text: String) -> String:
	return raw_text.replace("[", "[lb]")
