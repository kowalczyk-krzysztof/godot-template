class_name GameSuite
extends GdUnitTestSuite
## Shared base for project suites: hermetic engine resets, scene spawners,
## temp paths, and orphan cleanup.


## Root scene under test.
const MAIN_SCENE_PATH := "res://scenes/main.tscn"
## Related temp-file artifacts cleaned with each listed test file.
const TEMP_FILE_SUFFIXES: Array[String] = ["", ".bak", ".tmp", ".bak.tmp"]

## Nodes this suite spawned and must free even when a test forgets.
var _spawned_nodes: Array[Node] = []
## Suite time scale, captured in before() and restored before each test.
var _suite_time_scale := 1.0
## Suite physics ticks, captured in before() and restored before each test.
var _suite_physics_ticks := 60
## Per-test directory under the OS temp dir, created on first use.
var _temp_root := ""


## Temp path under a unique per-test directory, with a cache-dir fallback.
func temp_path(file_name: String) -> String:
	if _temp_root.is_empty():
		var temp_parent := OS.get_environment("TMPDIR")
		if temp_parent.is_empty():
			temp_parent = OS.get_cache_dir()
		temp_parent = temp_parent.trim_suffix("/")
		var parent_error := DirAccess.make_dir_recursive_absolute(temp_parent)
		assert_bool(parent_error == OK).is_true()
		if parent_error != OK:
			return ""
		var candidate_root := temp_parent.path_join(
			"godot-template-tests-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
		)
		var root_error := DirAccess.make_dir_absolute(candidate_root)
		assert_bool(root_error == OK).is_true()
		if root_error != OK:
			return ""
		_temp_root = candidate_root
	return _temp_root.path_join(file_name)


## Removes a test file and its known companion artifacts.
static func remove_temp_file_artifacts(file_path: String) -> void:
	for suffix in TEMP_FILE_SUFFIXES:
		DirAccess.remove_absolute(file_path + suffix)


## Writes one text file for tests that need a fixture; false when it cannot open.
static func write_text_file(file_path: String, file_text: String) -> bool:
	var text_file := FileAccess.open(file_path, FileAccess.WRITE)
	if text_file == null:
		return false
	var wrote_text := text_file.store_string(file_text)
	text_file.close()
	return wrote_text


## Captures clean engine values once before the first test.
func before() -> void:
	_suite_time_scale = Engine.time_scale
	_suite_physics_ticks = Engine.physics_ticks_per_second


## Resets shared engine and service state before each test.
func before_test() -> void:
	_temp_root = ""
	Engine.time_scale = _suite_time_scale
	Engine.physics_ticks_per_second = _suite_physics_ticks
	for action_name in InputMap.get_actions():
		Input.action_release(action_name)
	LocaleLoader.reset_test_state()
	AudioManager.reset_test_state()
	DebugProvider.reset_test_state()
	ButtonBase.reset_test_state()
	ConsoleHistory.reset_test_state()
	ConsoleRender.reset_test_state()


## Frees anything spawned tests left behind at once, so the orphan
## check never sees leftovers.
func after_test() -> void:
	for spawned_node in _spawned_nodes:
		_free_spawned(spawned_node)
	_spawned_nodes.clear()


## Removes this test's now-empty temporary directory.
func cleanup_temp_root() -> void:
	if not _temp_root.is_empty():
		assert_bool(DirAccess.remove_absolute(_temp_root) == OK).is_true()
		_temp_root = ""


## Instantiates the main scene under the runner and tracks it. A missing
## scene fails loudly.
func spawn_main() -> Node:
	var packed_main: PackedScene = load(MAIN_SCENE_PATH)
	var missing_scene_message := "missing main scene: " + MAIN_SCENE_PATH
	assert_object(packed_main).append_failure_message(missing_scene_message).is_not_null()
	if packed_main == null:
		return null
	var main_node: Node = packed_main.instantiate()
	get_tree().root.add_child(main_node)
	_spawned_nodes.append(main_node)
	return main_node


## Adds one node under the tree root and tracks it for cleanup.
func spawn_node(child_node: Node) -> Node:
	get_tree().root.add_child(child_node)
	_spawned_nodes.append(child_node)
	return child_node


## Clears every listed test file and its companion artifacts.
func clear_temp_files(temp_files: Array[String]) -> void:
	for temp_file: String in temp_files:
		remove_temp_file_artifacts(temp_path(temp_file))


## Detaches one node from its parent and frees it now.
static func _free_spawned(child_node: Node) -> void:
	if not is_instance_valid(child_node):
		return
	if child_node.get_parent() != null:
		child_node.get_parent().remove_child(child_node)
	child_node.free()
