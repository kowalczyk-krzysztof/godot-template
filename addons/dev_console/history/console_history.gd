class_name ConsoleHistory
extends RefCounted
## Stores displayed messages and command recall for [Console].


## One rendered message: the echo line plus the handler output lines.
## Clearing empties the displayed messages; typed-command recall survives.
class ConsoleMessage:
	## Wall-clock stamp rendered ahead of the command.
	var stamp: String = ""
	## Echoed command line.
	var command: String = ""
	## Handler output lines shown beneath the command.
	var outputs: PackedStringArray = []


## Messages retained across scene changes and restored by [Console].
static var _persisted_messages: Array[ConsoleMessage] = []
## Submitted commands for UP/DOWN recall across scene changes.
static var _persisted_submitted: Array[String] = []
## Row alternation counter: continues the even/odd pattern across restores.
static var _persisted_counter := 0


## Rendered rows, assigned by [Console] in `_ready`.
var message_list: VBoxContainer = null
## History scroller, assigned by [Console] in `_ready`.
var scroll_box: ScrollContainer = null
## Even message-row tint alternating down the history; assigned by the
## owner in `_ready`.
var row_even: StyleBoxFlat = null
## Odd message-row tint alternating down the history; assigned by the
## owner in `_ready`.
var row_odd: StyleBoxFlat = null
## Scene tree used for deferred scrolling.
var bound_tree: SceneTree = null
## Live messages, oldest first; when full, the oldest drops first.
var _messages: Array[ConsoleMessage] = []
## Submitted commands for UP/DOWN recall, oldest removed first.
var _submitted: Array[String] = []
## Recall cursor; -1 when no recall is active.
var _history_cursor := -1
## In-progress draft restored when recall walks past the newest entry.
var _draft_text := ""
## Row tint counter; /clear resets it.
var _message_counter := 0
## Scroll settle armed on every submit, so the scroller settles two
## frames after the latest submit.
var _scroll_settle := ConsoleSettle.new()


## Clears the saved session copy before each project test.
static func reset_test_state() -> void:
	_persisted_messages.clear()
	_persisted_submitted.clear()
	_persisted_counter = 0


## Joins selected text from message labels in display order.
static func join_selected_text(row_labels: Array[RichTextLabel]) -> String:
	var selected_parts: Array[String] = []
	for row_label in row_labels:
		if not row_label.get_selected_text().is_empty():
			selected_parts.append(row_label.get_selected_text())
	return "\n".join(selected_parts)


## True when at least one submitted command is available for recall.
func has_submitted() -> bool:
	return not _submitted.is_empty()


## Resets the recall cursor and draft so reopening starts a fresh session.
func reset_recall() -> void:
	_history_cursor = -1
	_draft_text = ""


## Saves a command for recall across scene changes. Recall keeps the full
## text even when the displayed row is clipped.
func record_submitted(stripped_command: String) -> void:
	_submitted.append(stripped_command)
	while _submitted.size() > ConsoleTuning.HISTORY_LIMIT:
		_submitted.pop_front()
	_persisted_submitted = _submitted.duplicate()


## Moves through command history and restores the draft after the newest
## command. The caret stays at the end of the recalled text.
func step_recall(recall_direction: int, input_box: LineEdit) -> void:
	if input_box == null or _submitted.is_empty():
		return
	if _history_cursor < 0:
		if recall_direction > 0:
			return
		_draft_text = input_box.text
		_history_cursor = _submitted.size() - 1
	elif recall_direction > 0 and _history_cursor >= _submitted.size() - 1:
		_history_cursor = -1
		input_box.text = _draft_text
		input_box.caret_column = input_box.text.length()
		return
	else:
		_history_cursor = clampi(_history_cursor + recall_direction, 0, _submitted.size() - 1)
	input_box.text = _submitted[_history_cursor]
	input_box.caret_column = input_box.text.length()


## Adds a timestamped message and removes the oldest when full. Existing
## rows stay in place so the input keeps focus.
func push_message(stripped_command: String, output_lines: Array[String]) -> void:
	var rendered_message := ConsoleMessage.new()
	rendered_message.stamp = ConsoleTuning.TIMESTAMP_FORMAT % Time.get_time_string_from_system()
	rendered_message.command = ConsoleTuning.clip_line(stripped_command)
	rendered_message.outputs = PackedStringArray(output_lines)
	_messages.append(rendered_message)
	_append_message_row(rendered_message)
	while _messages.size() > ConsoleTuning.MAX_MESSAGES:
		_messages.pop_front()
		_trim_first_row()
	var persisted_message := ConsoleMessage.new()
	persisted_message.stamp = rendered_message.stamp
	persisted_message.command = rendered_message.command
	persisted_message.outputs = rendered_message.outputs.duplicate()
	_persisted_messages.append(persisted_message)
	while _persisted_messages.size() > ConsoleTuning.MAX_MESSAGES:
		_persisted_messages.pop_front()
	_persisted_counter = _message_counter
	_scroll_to_bottom_now()
	_settle_scroll()


## Removes displayed rows without changing the saved messages.
func _drain_message_rows() -> void:
	if message_list == null:
		return
	for row_child in message_list.get_children():
		message_list.remove_child(row_child)
		row_child.free()


## Clears displayed and saved messages. Command recall remains available.
func clear_messages() -> void:
	_messages.clear()
	_message_counter = 0
	_persisted_messages.clear()
	_persisted_counter = 0
	_drain_message_rows()
	_scroll_to_bottom_now()
	_settle_scroll()


## Restores saved messages and command recall after a scene change.
func restore_persisted_history() -> void:
	if _persisted_messages.is_empty() and _persisted_submitted.is_empty():
		return
	_messages.clear()
	_drain_message_rows()
	for persisted_message in _persisted_messages:
		var restored_message := ConsoleMessage.new()
		restored_message.stamp = persisted_message.stamp
		restored_message.command = persisted_message.command
		restored_message.outputs = persisted_message.outputs.duplicate()
		_messages.append(restored_message)
	_submitted = _persisted_submitted.duplicate()
	_message_counter = maxi(_persisted_counter - _messages.size(), 0)
	for rendered_message in _messages:
		_append_message_row(rendered_message)
	_scroll_to_bottom_now()
	_settle_scroll()


## Selects all text in the newest message for quick copying. Empty
## history does nothing and returns quietly.
func select_newest_message() -> void:
	if message_list == null or message_list.get_child_count() == 0:
		return
	var newest_row := message_list.get_child(message_list.get_child_count() - 1) as PanelContainer
	if newest_row == null:
		return
	var newest_text := newest_row.get_node_or_null(ConsoleRender.ROW_LABEL_NAME) as RichTextLabel
	if newest_text != null:
		newest_text.select_all()


## Returns the selected text across messages, oldest first, for the
## copy chord. Empty selection returns an empty string.
func selected_message_text() -> String:
	if message_list == null:
		return ""
	var message_labels: Array[RichTextLabel] = []
	for row_child in message_list.get_children():
		var row_label := row_child.get_node_or_null(ConsoleRender.ROW_LABEL_NAME) as RichTextLabel
		if row_label != null:
			message_labels.append(row_label)
	return join_selected_text(message_labels)


## Appends one row for the new message, alternating from the counter.
func _append_message_row(rendered_message: ConsoleMessage) -> void:
	if message_list == null:
		return
	var row_tint := row_even if _message_counter % 2 == 0 else row_odd
	_message_counter += 1
	message_list.add_child(
		ConsoleRender.build_message_row(
			rendered_message.stamp, rendered_message.command, rendered_message.outputs, row_tint
		)
	)


## Removes the oldest row after the matching message was removed.
func _trim_first_row() -> void:
	if message_list == null or message_list.get_child_count() == 0:
		return
	var oldest_row := message_list.get_child(0)
	message_list.remove_child(oldest_row)
	oldest_row.free()


## First scroll attempt, synchronous with the content change.
func _scroll_to_bottom_now() -> void:
	if scroll_box != null:
		scroll_box.set_deferred("scroll_vertical", ConsoleTuning.SCROLL_BOTTOM)


## Scrolls again after layout settles; the host may remove the console while
## waiting.
func _settle_scroll() -> void:
	if scroll_box == null or bound_tree == null:
		return
	_scroll_settle.arm(bound_tree, ConsoleTuning.SETTLE_FRAMES, _finish_scroll_settle)


## Applies the final scroll position if the scroll box still exists.
func _finish_scroll_settle() -> void:
	if not is_instance_valid(scroll_box):
		return
	var bottom_bar := scroll_box.get_v_scroll_bar()
	if bottom_bar != null:
		scroll_box.scroll_vertical = int(bottom_bar.max_value)
