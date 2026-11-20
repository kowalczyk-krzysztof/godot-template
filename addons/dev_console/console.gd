class_name Console
extends CanvasLayer
## Debug-only console. Hosts register commands with [method register_console]
## and can check visibility with [method is_open].

## Scene backing this script; loaded by [method register_console].
const SCENE_PATH := "res://addons/dev_console/console.tscn"
## Game commands serving this instance; replaced on re-registration.
var _commands: Array[ConsoleCommand] = []
## Panel holding the history, input, and completion list.
var _panel: PanelContainer
## Scroll wrapper around the history list.
var _scroll_box: ScrollContainer
## History message list.
var _message_list: VBoxContainer
## Command input line.
var _input_box: LineEdit
## Even-row text tint for the history list.
var _tint_style_even: StyleBoxFlat
## Odd-row text tint for the history list.
var _tint_style_odd: StyleBoxFlat
## Margin-free panel backdrop in the even-row tint, for the open list.
var _panel_style_even: StyleBoxFlat
## Margin-free panel backdrop in the odd-row tint, for the open list.
var _panel_style_odd: StyleBoxFlat
## Background shared by the panel, history, and input.
var _chat_background: StyleBoxFlat
## Panel offsets: left, top, right, bottom from the bottom-left anchor.
var _pending_panel_offsets: Vector4 = ConsoleTuning.DEFAULT_PANEL_OFFSETS
## Completion list rows.
var _suggest_box: VBoxContainer
## Completion scroll area; long rows scroll instead of wrapping.
var _suggest_scroll: ScrollContainer
## History, recall, and persistence; bound in `_ready`.
var _console_history := ConsoleHistory.new()
## Slash completions; bound in `_ready`.
var _console_suggest := ConsoleSuggest.new()


## Creates or updates the host's console. Returns null in release builds
## or when the console scene cannot load.
static func register_console(
	host: Node,
	commands: Array[ConsoleCommand],
	toggle_key: Key = ConsoleTuning.DEFAULT_TOGGLE_KEY,
	panel_offsets: Vector4 = ConsoleTuning.DEFAULT_PANEL_OFFSETS
) -> Console:
	if host == null or not is_instance_valid(host) or not OS.is_debug_build():
		return null
	for hosted_child in host.get_children():
		if hosted_child is Console:
			var existing_console := hosted_child as Console
			existing_console._commands = commands.duplicate()
			existing_console._console_suggest.set_commands(existing_console._commands)
			existing_console.set_panel_offsets(panel_offsets)
			return existing_console
	_ensure_toggle_action(toggle_key)
	if not ResourceLoader.exists(SCENE_PATH):
		return null
	var console_scene := load(SCENE_PATH) as PackedScene
	if console_scene == null:
		return null
	var game_console := console_scene.instantiate() as Console
	if game_console == null:
		return null
	game_console._commands = commands.duplicate()
	game_console._pending_panel_offsets = panel_offsets
	host.add_child(game_console)
	game_console.set_panel_offsets(panel_offsets)
	return game_console


## Adds the toggle action when a host game ships none, and binds toggle_key
## when the action exists but carries no events. Existing project bindings
## stay untouched so the key stays remappable per game.
static func _ensure_toggle_action(toggle_key: Key) -> void:
	if not InputMap.has_action(ConsoleTuning.TOGGLE_ACTION):
		InputMap.add_action(ConsoleTuning.TOGGLE_ACTION)
	if InputMap.action_get_events(ConsoleTuning.TOGGLE_ACTION).is_empty():
		var toggle_event := InputEventKey.new()
		toggle_event.physical_keycode = toggle_key
		InputMap.action_add_event(ConsoleTuning.TOGGLE_ACTION, toggle_event)


## Matches a Ctrl/Cmd chord by the labeled key, so shortcuts work across
## keyboard layouts.
static func _is_chord(wanted_key: Key, input_event: InputEvent) -> bool:
	if not (input_event is InputEventKey):
		return false
	var pressed_event := input_event as InputEventKey
	return (
		pressed_event.pressed
		and not pressed_event.echo
		and pressed_event.keycode == wanted_key
		and (pressed_event.ctrl_pressed or pressed_event.meta_pressed)
	)


## Styles the rows, resolves the scene nodes, binds the collaborators,
## and restores the persisted history.
func _ready() -> void:
	layer = ConsoleTuning.LAYER
	_tint_style_even = ConsoleRender.make_row_style(ConsoleTuning.MESSAGE_TINT_A)
	_tint_style_odd = ConsoleRender.make_row_style(ConsoleTuning.MESSAGE_TINT_B)
	_panel_style_even = ConsoleRender.make_panel_style(ConsoleTuning.MESSAGE_TINT_A)
	_panel_style_odd = ConsoleRender.make_panel_style(ConsoleTuning.MESSAGE_TINT_B)
	_chat_background = ConsoleRender.make_chat_background()
	_panel = get_node_or_null("%Panel") as PanelContainer
	if _panel == null:
		_build_layout_in_code()
		return
	_scroll_box = get_node_or_null("%Scroll") as ScrollContainer
	_message_list = get_node_or_null("%MessageList") as VBoxContainer
	_suggest_box = get_node_or_null("%Suggest") as VBoxContainer
	_suggest_scroll = get_node_or_null("%SuggestScroll") as ScrollContainer
	_input_box = get_node_or_null("%Input") as LineEdit
	_bind_collaborators()
	_apply_tuning_to_scene_tree()
	_drop_message_focus()
	_wire_input()
	_apply_panel_offsets(_pending_panel_offsets)
	_apply_post_layout_state()


## Restores history and starts hidden with completions closed.
func _apply_post_layout_state() -> void:
	_console_history.restore_persisted_history()
	_console_suggest.hide_suggest()
	_panel.visible = false


## Gives scene nodes and styles to the history and suggestion helpers.
func _bind_collaborators() -> void:
	_console_history.message_list = _message_list
	_console_history.scroll_box = _scroll_box
	_console_history.row_even = _tint_style_even
	_console_history.row_odd = _tint_style_odd
	_console_history.bound_tree = get_tree()
	_console_suggest.suggest_box = _suggest_box
	_console_suggest.suggest_scroll = _suggest_scroll
	_console_suggest.history_scroll = _scroll_box
	_console_suggest.panel = _panel
	_console_suggest.row_even = _tint_style_even
	_console_suggest.row_odd = _tint_style_odd
	_console_suggest.panel_even = _panel_style_even
	_console_suggest.panel_odd = _panel_style_odd
	_console_suggest.panel_rest = _chat_background
	_console_suggest.bound_tree = get_tree()
	_console_suggest.commands = _commands


## Keeps message rows and scrollbars out of keyboard focus travel.
func _drop_message_focus() -> void:
	for unfocused_control: Control in [_scroll_box, _message_list, _suggest_box, _suggest_scroll]:
		if unfocused_control != null:
			unfocused_control.focus_mode = Control.FOCUS_NONE
	for focus_scroll: ScrollContainer in [_scroll_box, _suggest_scroll]:
		if focus_scroll == null:
			continue
		for scroll_bar in [focus_scroll.get_v_scroll_bar(), focus_scroll.get_h_scroll_bar()]:
			if scroll_bar != null:
				(scroll_bar as Control).focus_mode = Control.FOCUS_NONE


## Stores offsets and applies them when the panel is ready.
func set_panel_offsets(panel_offsets: Vector4) -> void:
	_pending_panel_offsets = panel_offsets
	if _panel == null:
		return
	_apply_panel_offsets(panel_offsets)


## Connects input handlers once and keeps focus inside the input field.
func _wire_input() -> void:
	if _input_box == null:
		return
	_input_box.add_theme_stylebox_override("normal", ConsoleRender.make_input_style(false))
	_input_box.add_theme_stylebox_override("focus", ConsoleRender.make_input_style(true))
	if not _input_box.text_submitted.is_connected(_on_text_submitted):
		_input_box.text_submitted.connect(_on_text_submitted)
	if not _input_box.text_changed.is_connected(_console_suggest.handle_text_changed):
		_input_box.text_changed.connect(_console_suggest.handle_text_changed)
	if not _input_box.gui_input.is_connected(_on_input_gui_input):
		_input_box.gui_input.connect(_on_input_gui_input)
	_input_box.focus_next = NodePath(".")
	_input_box.focus_previous = NodePath(".")


## Builds the console layout when the scene is unavailable.
func _build_layout_in_code() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_apply_panel_offsets(_pending_panel_offsets)
	var layout_box := VBoxContainer.new()
	layout_box.name = "VBox"
	layout_box.add_theme_constant_override("separation", ConsoleTuning.VBOX_SEPARATION)
	layout_box.alignment = BoxContainer.ALIGNMENT_END
	_panel.add_child(layout_box)
	_scroll_box = ScrollContainer.new()
	_scroll_box.name = "Scroll"
	_scroll_box.add_theme_stylebox_override("panel", _chat_background)
	_scroll_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll_box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout_box.add_child(_scroll_box)
	_message_list = VBoxContainer.new()
	_message_list.name = "MessageList"
	_message_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_message_list.add_theme_constant_override("separation", ConsoleTuning.MESSAGE_SEPARATION)
	_scroll_box.add_child(_message_list)
	_suggest_scroll = ScrollContainer.new()
	_suggest_scroll.name = "SuggestScroll"
	_suggest_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_suggest_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_suggest_scroll.size_flags_stretch_ratio = ConsoleTuning.SUGGEST_STRETCH_RATIO
	_suggest_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_suggest_box = VBoxContainer.new()
	_suggest_box.name = "Suggest"
	_suggest_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_suggest_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_suggest_box.add_theme_constant_override("separation", ConsoleTuning.MESSAGE_SEPARATION)
	_suggest_scroll.add_child(_suggest_box)
	layout_box.add_child(_suggest_scroll)
	_drop_message_focus()
	_input_box = LineEdit.new()
	_input_box.name = "Input"
	_bind_collaborators()
	_wire_input()
	layout_box.add_child(_input_box)
	add_child(_panel)
	_apply_post_layout_state()


## Writes the four offsets onto the panel under its bottom-left anchor.
## Skips silently when the panel is not built yet; every caller resolves
## the panel first, so the skip happens only on a caller bug.
func _apply_panel_offsets(panel_offsets: Vector4) -> void:
	if _panel == null:
		return
	_panel.offset_left = panel_offsets.x
	_panel.offset_top = panel_offsets.y
	_panel.offset_right = panel_offsets.z
	_panel.offset_bottom = panel_offsets.w


## Applies the tuning separations and stretch to the scene-built tree, so
## the editor-visible scene and the code fallback share one const owner.
func _apply_tuning_to_scene_tree() -> void:
	var layout_box := get_node_or_null("%VBox") as VBoxContainer
	if layout_box != null:
		layout_box.add_theme_constant_override("separation", ConsoleTuning.VBOX_SEPARATION)
	if _panel != null:
		_panel.add_theme_stylebox_override("panel", _chat_background)
	if _scroll_box != null:
		_scroll_box.add_theme_stylebox_override("panel", _chat_background)
	if _suggest_scroll != null:
		_suggest_scroll.add_theme_stylebox_override("panel", _chat_background)
	if _message_list != null:
		_message_list.add_theme_constant_override("separation", ConsoleTuning.MESSAGE_SEPARATION)
	if _suggest_box != null:
		_suggest_box.add_theme_constant_override("separation", ConsoleTuning.MESSAGE_SEPARATION)
	if _suggest_scroll != null:
		_suggest_scroll.size_flags_stretch_ratio = ConsoleTuning.SUGGEST_STRETCH_RATIO


## Toggles the panel from an unhandled toggle-action press.
func _unhandled_input(input_event: InputEvent) -> void:
	if _panel == null:
		return
	if input_event is InputEventKey:
		var key_event := input_event as InputEventKey
		if key_event.echo:
			return
	if input_event.is_action_pressed(ConsoleTuning.TOGGLE_ACTION):
		_set_open(not _panel.visible)
		get_viewport().set_input_as_handled()


## True while the console panel is open and taking input.
func is_open() -> bool:
	return _panel != null and _panel.visible


## Shows or hides the panel, focusing input on open and resetting recall on close.
func _set_open(panel_open: bool) -> void:
	if _panel == null:
		return
	_panel.visible = panel_open
	if panel_open:
		if _input_box != null:
			_input_box.grab_focus()
			_input_box.select_all()
	else:
		_console_history.reset_recall()
		_console_suggest.hide_suggest()


## Copies selected message text when available; headless runs skip the clipboard.
## Returns false when no message text is selected.
func _copy_message_selection() -> bool:
	var selected_text := _console_history.selected_message_text()
	if selected_text.is_empty():
		return false
	if DisplayServer.get_name() == "headless":
		return true
	DisplayServer.clipboard_set(selected_text)
	return true


## Handles focus and copy shortcuts when the console is open but input is unfocused.
func _unhandled_key_input(input_event: InputEvent) -> void:
	if _panel == null or not _panel.visible or _input_box == null:
		return
	if not (input_event is InputEventKey):
		return
	var key_event := input_event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	# Select-all with an unfocused input selects the newest message too: the
	# focused-input case runs through gui_input above instead.
	if _is_chord(KEY_A, input_event) and not _input_box.has_focus():
		_console_history.select_newest_message()
		get_viewport().set_input_as_handled()
		return
	# Copy with an unfocused input copies the message selection: the
	# focused-input case runs through gui_input above instead.
	if _is_chord(KEY_C, input_event) and not _input_box.has_focus():
		if _copy_message_selection():
			get_viewport().set_input_as_handled()
			return
	var focus_forward := input_event.is_action_pressed(&"ui_focus_next")
	var focus_back := input_event.is_action_pressed(&"ui_focus_prev")
	if (focus_forward or focus_back) and not _input_box.has_focus():
		_input_box.grab_focus()
		_input_box.select_all()
		get_viewport().set_input_as_handled()


## Routes input shortcuts, suggestion selection, and command history.
func _on_input_gui_input(input_event: InputEvent) -> void:
	if _input_box == null:
		return
	if not (input_event is InputEventKey):
		return
	var key_event := input_event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	var suggest_open := _console_suggest.is_list_open()
	if _handle_select_all_chord(input_event):
		return
	if _handle_copy_chord(input_event):
		return
	if input_event.is_action_pressed(&"ui_cancel"):
		_handle_cancel_key(suggest_open)
	elif input_event.is_action_pressed(ConsoleTuning.TOGGLE_ACTION):
		_handle_toggle_key()
	elif input_event.is_action_pressed(&"ui_text_submit"):
		_handle_submit_key(suggest_open)
	elif input_event.is_action_pressed(&"ui_up"):
		_handle_step_key(-1, suggest_open)
	elif input_event.is_action_pressed(&"ui_down"):
		_handle_step_key(1, suggest_open)


## Selects the newest message on Ctrl/Cmd+A when the input is empty.
func _handle_select_all_chord(input_event: InputEvent) -> bool:
	if not _is_chord(KEY_A, input_event) or not _input_box.text.is_empty():
		return false
	_console_history.select_newest_message()
	_input_box.accept_event()
	return true


## Copies the message selection for empty-input copy; returns true when it
## copied. A non-empty input keeps built-in copy and is left alone.
func _handle_copy_chord(input_event: InputEvent) -> bool:
	if not _is_chord(KEY_C, input_event) or not _input_box.text.is_empty():
		return false
	if not _copy_message_selection():
		return false
	_input_box.accept_event()
	return true


## Hides the open completion list, else drops the input focus.
func _handle_cancel_key(suggest_open: bool) -> void:
	if suggest_open:
		_console_suggest.hide_suggest()
	else:
		_input_box.release_focus()
	_input_box.accept_event()


## Closes the panel from the input, since the focused LineEdit would
## otherwise consume the toggle key as typed text.
func _handle_toggle_key() -> void:
	_set_open(false)
	_input_box.accept_event()


## Confirms the open completion, else submits the typed text through the
## built-in submit path.
func _handle_submit_key(suggest_open: bool) -> void:
	if suggest_open:
		_console_suggest.confirm_suggest(_input_box)
	else:
		_input_box.text_submitted.emit(_input_box.text)
	_input_box.accept_event()


## Steps the open completion list, else walks the command history.
func _handle_step_key(step_direction: int, suggest_open: bool) -> void:
	if suggest_open:
		_console_suggest.step_suggest(step_direction, _input_box)
	else:
		_step_history(step_direction)
	_input_box.accept_event()


## Recalls commands without reopening suggestions.
func _step_history(history_direction: int) -> void:
	if _input_box == null or not _console_history.has_submitted():
		return
	# Programmatic fills stay silent on the pinned engine (probed: .text
	# assignment emits no text_changed), so the hold below is defense if a
	# Godot update ever changes that.
	_console_suggest.set_recall_hold(true)
	_console_history.step_recall(history_direction, _input_box)
	_console_suggest.set_recall_hold(false)
	_console_suggest.hide_suggest()


## Submits input, clears the line, and restores focus after the frame.
func _on_text_submitted(submitted_text: String) -> void:
	_submit_command(submitted_text)
	if _input_box == null or not is_instance_valid(_input_box):
		return
	_input_box.clear()
	# Reset the caret after clear() so the next keystroke appears.
	_input_box.caret_column = 0
	_refocus_input()
	call_deferred("_refocus_input")


## Restores input focus if submit moved it elsewhere.
func _refocus_input() -> void:
	if is_instance_valid(_input_box) and not _input_box.has_focus():
		_input_box.grab_focus()


## Runs a command and renders its output beneath the echoed command.
func _submit_command(raw_command: String) -> void:
	_console_suggest.hide_suggest()
	var stripped_command := raw_command.strip_edges()
	if stripped_command.is_empty():
		return
	_console_history.record_submitted(stripped_command)
	_console_history.reset_recall()
	# Tabs separate too: pasted lines can carry them between words.
	var normalized_command := stripped_command.replace("\t", " ")
	var command_parts := normalized_command.split(" ", false)
	if (
		command_parts[0] == ConsoleTuning.CLEAR_COMMAND
		and not _console_suggest.has_custom_clear_command()
	):
		if command_parts.size() == 1:
			_console_history.clear_messages()
		else:
			_console_history.push_message(stripped_command, [])
		return
	var matched_command: ConsoleCommand = null
	for listed_command in _commands:
		if listed_command == null:
			continue
		if listed_command.command_name == command_parts[0] and listed_command.handler.is_valid():
			matched_command = listed_command
			break
	var output_lines: Array[String] = []
	var surfaced_error := false
	if matched_command != null:
		var handler_result: Variant = matched_command.handler.call(command_parts)
		if handler_result is Array:
			for output_line in handler_result as Array:
				output_lines.append(ConsoleTuning.clip_line(str(output_line)))
		else:
			var error_text := "handler_failed"
			if handler_result is Dictionary:
				var handler_dict := handler_result as Dictionary
				if handler_dict.has(ConsoleCommand.ERROR_KEY):
					error_text = str(handler_dict[ConsoleCommand.ERROR_KEY])
			output_lines.append("err:" + ConsoleTuning.clip_line(error_text))
			surfaced_error = true
		# Rejected commands echo silently: an empty handler result stays
		# empty instead of rendering a lone pretty header. Surfaced errors
		# render raw so the err marker never passes through pretty sections.
		if matched_command.pretty_print and not output_lines.is_empty() and not surfaced_error:
			output_lines = ConsoleRender.pretty_render(output_lines)
	_console_history.push_message(stripped_command, output_lines)
