class_name ConsoleSuggest
extends RefCounted
## Builds and filters slash-command completions for [Console].


## Completion row data and its reusable UI nodes.
class SuggestRecord:
	## Nesting depth; top-level commands sit at depth 0.
	var depth := 0
	## Full invocation text filled into the input on accept.
	var name := ""
	## One-line help shown beside the name.
	var description := ""
	## Panel built once for this row; null until the first list open.
	var row_panel: PanelContainer = null
	## Selectable readout inside the panel; null until the first list open.
	var row_label: RichTextLabel = null


## Container for completion rows.
var suggest_box: VBoxContainer = null
## Scroll area for completion rows.
var suggest_scroll: ScrollContainer = null
## Console panel tinted to match the open list.
var panel: PanelContainer = null
## Even-row tint.
var row_even: StyleBoxFlat = null
## Odd-row tint.
var row_odd: StyleBoxFlat = null
## Even-row panel backdrop.
var panel_even: StyleBoxFlat = null
## Odd-row panel backdrop.
var panel_odd: StyleBoxFlat = null
## Panel background restored when the list hides.
var panel_rest: StyleBoxFlat = null
## Scene tree used for deferred scrolling.
var bound_tree: SceneTree = null
## History scroller, hidden while completions are open.
var history_scroll: ScrollContainer = null
## Registered commands; rows are built once and reused.
var commands: Array[ConsoleCommand] = []
## Rows matching the current input, in display order.
var _suggest_rows: Array[SuggestRecord] = []
## Every row in build order, backing the filter above.
var _suggest_all: Array[SuggestRecord] = []
## Row lookup by full invocation text for the filter walk.
var _suggest_by_name: Dictionary[String, SuggestRecord] = {}
## True once the row nodes exist; commands never change at runtime.
var _suggest_built := false
## Selected completion row; -1 when the list is hidden or empty.
var _suggest_index := -1
## Holds completions back for one recalled text change, so history
## recall never opens the list.
var _recall_hold := false
## Follow-scroll settle armed on every step, so the scroll settles two
## frames after the latest selection.
var _follow_settle := ConsoleSettle.new()


## Builds one flattened completion record.
static func _make_suggest_record(
	record_depth: int, record_name: String, record_description: String
) -> SuggestRecord:
	var suggest_record := SuggestRecord.new()
	suggest_record.depth = record_depth
	suggest_record.name = record_name
	suggest_record.description = record_description
	return suggest_record


## Returns a scroll offset that keeps the row visible.
static func follow_offset(
	row_top: float, row_bottom: float, view_top: int, view_height: float
) -> int:
	if row_top < view_top:
		return int(row_top)
	if row_bottom > view_top + view_height:
		return int(ceil(row_bottom - view_height))
	return view_top


## Holds or releases completions for recalled text: the owner sets the hold
## around history recall, and the next text change consumes it.
func set_recall_hold(held_back: bool) -> void:
	_recall_hold = held_back


## Replaces commands and rebuilds rows on the next open.
func set_commands(new_commands: Array[ConsoleCommand]) -> void:
	commands = new_commands
	_free_suggest_panels()
	_suggest_rows.clear()
	_suggest_all.clear()
	_suggest_by_name.clear()
	_suggest_built = false
	_suggest_index = -1
	hide_suggest()


## Frees rows from the previous command list.
func _free_suggest_panels() -> void:
	for built_row in _suggest_all:
		if built_row.row_panel == null or not is_instance_valid(built_row.row_panel):
			continue
		var row_parent := built_row.row_panel.get_parent()
		if row_parent != null:
			row_parent.remove_child(built_row.row_panel)
		built_row.row_panel.queue_free()
		built_row.row_panel = null
		built_row.row_label = null


## True while the completion list is open and taking arrow keys.
func is_list_open() -> bool:
	return suggest_box != null and suggest_box.visible


## Skips completions while restoring recall; otherwise refreshes the list.
func handle_text_changed(new_text: String) -> void:
	if _recall_hold:
		_recall_hold = false
		hide_suggest()
		return
	_refresh_suggest(new_text)


## True when the host registered its own /clear command with a valid
## handler, which takes precedence over the built-in history wipe.
func has_custom_clear_command() -> bool:
	for listed_command in commands:
		if listed_command == null:
			continue
		if (
			listed_command.command_name == ConsoleTuning.CLEAR_COMMAND
			and listed_command.handler.is_valid()
		):
			return true
	return false


## Hides the completion list and clears the selection. Rows persist
## hidden for the next open, so showing never rebuilds them. The open
## list's row-tint override goes with it; the resting chat surface stays.
func hide_suggest() -> void:
	_suggest_rows.clear()
	_suggest_index = -1
	for hidden_row in _suggest_all:
		if hidden_row.row_panel != null:
			hidden_row.row_panel.visible = false
	_restore_resting_surface()
	_set_suggest_visible(false)


## Returns the panel and the scroll to the resting chat surface now that
## the open list's row tint is gone. Without a bound surface the old
## bare-panel rest applies, so unbound hosts keep the previous look.
func _restore_resting_surface() -> void:
	if panel_rest == null:
		if panel != null:
			panel.remove_theme_stylebox_override("panel")
		if suggest_scroll != null:
			suggest_scroll.remove_theme_stylebox_override("panel")
		return
	if panel != null:
		panel.add_theme_stylebox_override("panel", panel_rest)
	if suggest_scroll != null:
		suggest_scroll.add_theme_stylebox_override("panel", panel_rest)


## Moves the selection, previews the command, and scrolls it into view.
func step_suggest(selection_direction: int, input_box: LineEdit) -> void:
	if _suggest_rows.is_empty():
		return
	var stepped_index := 0
	if _suggest_index < 0:
		stepped_index = 0 if selection_direction > 0 else _suggest_rows.size() - 1
	else:
		stepped_index = (
			(_suggest_index + selection_direction + _suggest_rows.size()) % _suggest_rows.size()
		)
	preview_suggest_row(stepped_index, input_box)


## Highlights a row and fills the input without submitting it.
func preview_suggest_row(preview_index: int, input_box: LineEdit) -> void:
	if preview_index < 0 or preview_index >= _suggest_rows.size():
		return
	_suggest_index = preview_index
	_paint_suggest_rows()
	_follow_suggest_selection()
	# Preview fills assign .text directly, which never emits text_changed,
	# so the fill needs no hold: the next real keystroke refreshes normally.
	if input_box != null:
		input_box.text = _suggest_rows[_suggest_index].name + " "
		input_box.caret_column = input_box.text.length()


## Opens the first child of a selected parent or submits a selected leaf.
## With no selection, confirms the first row.
func confirm_suggest(input_box: LineEdit) -> void:
	if input_box == null or _suggest_rows.is_empty():
		return
	var confirmed_index := _suggest_index if _suggest_index >= 0 else 0
	if confirmed_index >= _suggest_rows.size():
		return
	var confirmed_row := _suggest_rows[confirmed_index]
	var child_index := _first_child_index(confirmed_index)
	if child_index >= 0:
		preview_suggest_row(child_index, input_box)
		return
	input_box.text = confirmed_row.name
	input_box.caret_column = input_box.text.length()
	input_box.text_submitted.emit(input_box.text)


## Returns the first direct child row, or -1 when the command is a leaf.
func _first_child_index(parent_index: int) -> int:
	var parent_depth := _suggest_rows[parent_index].depth
	for row_index in range(parent_index + 1, _suggest_rows.size()):
		var row_depth := _suggest_rows[row_index].depth
		if row_depth <= parent_depth:
			return -1
		if row_depth == parent_depth + 1:
			return row_index
	return -1


## Shows matching commands and their ancestors, reusing existing rows.
func _refresh_suggest(new_text: String) -> void:
	_suggest_rows.clear()
	_suggest_index = -1
	if suggest_box == null or not new_text.begins_with("/"):
		hide_suggest()
		return
	if not _suggest_built:
		_build_suggest_all()
		_suggest_built = true
	for listed_command in commands:
		_collect_suggest_branch(listed_command, 0, new_text)
	if (
		not has_custom_clear_command()
		and ConsoleTuning.CLEAR_COMMAND.begins_with(new_text)
		and _suggest_rows.size() < ConsoleTuning.SUGGEST_MAX_ROWS
	):
		var clear_record: SuggestRecord = _suggest_by_name.get(ConsoleTuning.CLEAR_COMMAND)
		if clear_record != null:
			_suggest_rows.append(clear_record)
	if _suggest_rows.is_empty():
		hide_suggest()
		return
	_layout_suggest_rows()
	if suggest_scroll != null:
		suggest_scroll.scroll_vertical = 0
		suggest_scroll.scroll_horizontal = 0
	_set_suggest_visible(true)


## Builds and caches completion rows, excluding the built-in /clear when
## the host registered its own.
func _build_suggest_all() -> void:
	_suggest_all.clear()
	_suggest_by_name.clear()
	for listed_command in commands:
		_build_suggest_branch(listed_command, 0)
	if not has_custom_clear_command():
		_suggest_all.append(
			_make_suggest_record(0, ConsoleTuning.CLEAR_COMMAND, ConsoleTuning.CLEAR_DESCRIPTION)
		)
	for built_record in _suggest_all.duplicate():
		_suggest_by_name[built_record.name] = built_record
		built_record.row_panel = _build_suggest_row()
		var built_label: RichTextLabel = (
			built_record.row_panel.get_node_or_null(ConsoleRender.ROW_LABEL_NAME) as RichTextLabel
		)
		if built_label == null:
			_suggest_all.erase(built_record)
			_suggest_by_name.erase(built_record.name)
			built_record.row_panel.queue_free()
			built_record.row_panel = null
			continue
		built_record.row_label = built_label
		suggest_box.add_child(built_record.row_panel)


## Adds valid top-level commands and descendants within row and depth limits.
func _build_suggest_branch(branch_command: ConsoleCommand, branch_depth: int) -> void:
	if branch_command == null:
		return
	if branch_depth == 0 and not branch_command.handler.is_valid():
		return
	if (
		_suggest_all.size() >= ConsoleTuning.SUGGEST_MAX_ROWS
		or branch_depth > ConsoleTuning.SUGGEST_MAX_DEPTH
	):
		return
	for built_record in _suggest_all:
		if built_record.name == branch_command.command_name:
			return
	_suggest_all.append(
		_make_suggest_record(branch_depth, branch_command.command_name, branch_command.description)
	)
	for listed_child in branch_command.children:
		_build_suggest_branch(listed_child, branch_depth + 1)


## Adds a matching branch and its subtree, or matching descendants with
## their parent rows for context.
func _collect_suggest_branch(
	branch_command: ConsoleCommand, branch_depth: int, slash_prefix: String
) -> bool:
	if branch_command == null:
		return false
	if branch_depth == 0 and not branch_command.handler.is_valid():
		return false
	if _suggest_rows.size() >= ConsoleTuning.SUGGEST_MAX_ROWS:
		return false
	var branch_record: SuggestRecord = _suggest_by_name.get(branch_command.command_name)
	if branch_record == null:
		return false
	if branch_command.command_name.begins_with(slash_prefix):
		_append_suggest_match(branch_command, branch_depth)
		return true
	var ancestor_slot := _suggest_rows.size()
	var descendant_matched := false
	if branch_depth < ConsoleTuning.SUGGEST_MAX_DEPTH:
		for listed_child in branch_command.children:
			if _collect_suggest_branch(listed_child, branch_depth + 1, slash_prefix):
				descendant_matched = true
	if descendant_matched and not _suggest_rows.has(branch_record):
		_suggest_rows.insert(ancestor_slot, branch_record)
	return descendant_matched


## Appends one branch plus every built descendant to the filtered rows.
## Skips records already listed: children share the global name lookup,
## so identical child text under two parents resolves to one panel, and
## appending it twice would move that panel twice and desync indices.
func _append_suggest_match(branch_command: ConsoleCommand, branch_depth: int) -> void:
	if branch_command == null:
		return
	if (
		_suggest_rows.size() >= ConsoleTuning.SUGGEST_MAX_ROWS
		or branch_depth > ConsoleTuning.SUGGEST_MAX_DEPTH
	):
		return
	var branch_record: SuggestRecord = _suggest_by_name.get(branch_command.command_name)
	if branch_record == null or _suggest_rows.has(branch_record):
		return
	_suggest_rows.append(branch_record)
	for listed_child in branch_command.children:
		_append_suggest_match(listed_child, branch_depth + 1)


## Lays out the filtered rows in place: matched rows move to the top in
## order, the rest hide where they are, and every row repaints its tint
## and marker. Tint alternates per top-level group, so nested children
## share their parent row. No row is ever rebuilt while typing.
func _layout_suggest_rows() -> void:
	if suggest_box == null:
		return
	for row_index in _suggest_rows.size():
		var placed_row := _suggest_rows[row_index]
		suggest_box.move_child(placed_row.row_panel, row_index)
		placed_row.row_panel.visible = true
		placed_row.row_panel.size_flags_vertical = (
			Control.SIZE_EXPAND_FILL if row_index == _suggest_rows.size() - 1 else Control.SIZE_FILL
		)
	# Identity, not name: an invalid custom /clear shares the builtin's
	# name while staying unlisted, so name-keyed hiding would leak it.
	for hidden_row in _suggest_all:
		if not _suggest_rows.has(hidden_row):
			hidden_row.row_panel.visible = false
	_paint_suggest_rows()


## Repaints row markers and tints. The panel uses the last row's tint.
func _paint_suggest_rows() -> void:
	var group_index := -1
	var last_even := true
	for row_index in _suggest_rows.size():
		var suggest_row := _suggest_rows[row_index]
		if suggest_row.depth == 0:
			group_index += 1
		var is_even_row := group_index % 2 == 0
		last_even = is_even_row
		_paint_suggest_row(
			suggest_row, row_index == _suggest_index, row_even if is_even_row else row_odd
		)
	var list_tint := panel_even if last_even else panel_odd
	if list_tint == null:
		_restore_resting_surface()
	else:
		if panel != null:
			panel.add_theme_stylebox_override("panel", list_tint)
		if suggest_scroll != null:
			suggest_scroll.add_theme_stylebox_override("panel", list_tint)


## Creates one reusable completion row.
func _build_suggest_row() -> PanelContainer:
	return ConsoleRender.build_row("", row_even, false)


## Updates one completion row's text and tint.
func _paint_suggest_row(
	suggest_row: SuggestRecord, row_selected: bool, row_tint: StyleBoxFlat
) -> void:
	suggest_row.row_label.text = ConsoleRender.suggest_row_text(
		suggest_row.depth, suggest_row.name, suggest_row.description, row_selected
	)
	if row_tint != null:
		suggest_row.row_panel.add_theme_stylebox_override("panel", row_tint)


## Scrolls the selected row into view after layout settles.
func _follow_suggest_selection() -> void:
	if bound_tree == null or suggest_scroll == null or suggest_box == null:
		return
	_follow_settle.arm(bound_tree, ConsoleTuning.SETTLE_FRAMES, _finish_follow_settle)


## Keeps the selection visible after the settle window.
func _finish_follow_settle() -> void:
	if not is_instance_valid(suggest_box) or not is_instance_valid(suggest_scroll):
		return
	if _suggest_index < 0 or _suggest_index >= _suggest_rows.size():
		return
	# Filtered rows move to the front in _layout, so the index reads
	# _suggest_rows directly instead of the full child list.
	var selected_record := _suggest_rows[_suggest_index]
	var selected_row: Control = null
	if (
		selected_record != null
		and selected_record.row_panel != null
		and is_instance_valid(selected_record.row_panel)
	):
		selected_row = selected_record.row_panel as Control
	if selected_row == null:
		return
	suggest_scroll.scroll_vertical = follow_offset(
		selected_row.position.y,
		selected_row.position.y + selected_row.size.y,
		suggest_scroll.scroll_vertical,
		suggest_scroll.size.y
	)


## Shows completions in place of history, or restores history when closed.
func _set_suggest_visible(list_visible: bool) -> void:
	if suggest_box != null:
		suggest_box.visible = list_visible
	if suggest_scroll != null:
		suggest_scroll.visible = list_visible
	if history_scroll != null:
		history_scroll.visible = not list_visible
