class_name ConsoleTest
extends GameSuite
## Focused behavior checks for the first-party debug console.

var _handled_parts := PackedStringArray()


func test_reregistration_reuses_console_and_dispatches_replacement_command() -> void:
	var host := Node.new()
	spawn_node(host)
	var initial_command := ConsoleCommand.make(
		"/old", "Replaced command", Callable(self, "_handle_probe")
	)
	var console := Console.register_console(host, [initial_command])
	assert_object(console).is_not_null()
	assert_bool(console.is_open()).is_false()

	var replacement_command := ConsoleCommand.make(
		"/probe", "Record split arguments", Callable(self, "_handle_probe")
	)
	var registered_again := Console.register_console(host, [replacement_command])
	assert_bool(registered_again == console).is_true()
	assert_int(host.get_child_count()).is_equal(1)

	console._submit_command("/probe alpha beta")
	assert_int(_handled_parts.size()).is_equal(3)
	assert_str(_handled_parts[0]).is_equal("/probe")
	assert_str(_handled_parts[1]).is_equal("alpha")
	assert_str(_handled_parts[2]).is_equal("beta")


func test_restored_history_preserves_tints_and_scrolls_to_latest() -> void:
	var row_even := StyleBoxFlat.new()
	var row_odd := StyleBoxFlat.new()
	var original_list := VBoxContainer.new()
	spawn_node(original_list)
	var original_history := ConsoleHistory.new()
	original_history.message_list = original_list
	original_history.row_even = row_even
	original_history.row_odd = row_odd
	var message_outputs: Array[String] = ["first line", "second line", "third line"]
	for message_index: int in 7:
		original_history.push_message("/probe_%d" % message_index, message_outputs)

	var restored_scroll := ScrollContainer.new()
	restored_scroll.custom_minimum_size = Vector2(280, 70)
	var restored_list := VBoxContainer.new()
	restored_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restored_scroll.add_child(restored_list)
	spawn_node(restored_scroll)
	var restored_history := ConsoleHistory.new()
	restored_history.message_list = restored_list
	restored_history.scroll_box = restored_scroll
	restored_history.bound_tree = get_tree()
	restored_history.row_even = row_even
	restored_history.row_odd = row_odd
	restored_history.restore_persisted_history()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	assert_int(restored_list.get_child_count()).is_equal(7)
	var first_row := restored_list.get_child(0) as PanelContainer
	var second_row := restored_list.get_child(1) as PanelContainer
	assert_object(first_row.get_theme_stylebox("panel")).is_same(row_even)
	assert_object(second_row.get_theme_stylebox("panel")).is_same(row_odd)
	var vertical_scroll_bar := restored_scroll.get_v_scroll_bar()
	var max_scroll := int(vertical_scroll_bar.max_value - vertical_scroll_bar.page)
	assert_bool(max_scroll > 0).is_true()
	assert_int(restored_scroll.scroll_vertical).is_equal(max_scroll)


func _handle_probe(command_parts: PackedStringArray) -> Array[String]:
	_handled_parts = command_parts.duplicate()
	return ["ok: probe"]
