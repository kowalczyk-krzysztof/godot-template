extends RefCounted
## Default debug commands. The main scene loads this script dynamically,
## and the fixture is optional so release builds can omit both modules.

## Key for the current scene in the snapshot payload.
const SCENE_KEY_CURRENT := "current"
## Fixture script behind the snapshot below; gone when tests/ is removed.
const FIXTURE_SCRIPT_PATH := "res://tests/game_fixture.gd"
## Fixture factory method probed then built through dynamic calls.
const MAKE_DEFAULT_METHOD := "make_default"
## Fixture snapshot method probed then read through dynamic calls.
const SNAPSHOT_METHOD := "snapshot"
## Fixture section name in the shared dump.
const SECTION_FIXTURE := "fixture"
## Scene section name in the shared dump.
const SECTION_SCENE := "scene"


## Builds the default command list for [method register_console].
static func build() -> Array[ConsoleCommand]:
	return [
		# Dev-only help copy (this file ships excluded); no tr() by design.
		ConsoleCommand.make("/debug", "Dumps game debug state", handle_debug, true),
	]


## Returns the current debug dump.
static func handle_debug(command_parts: PackedStringArray) -> Array[String]:
	if not ConsoleCommand.takes_no_arguments(command_parts):
		return []
	return DebugProvider.collect_lines()


## Registers the scene and fixture sections in DebugProvider.
static func register_debug_sections() -> void:
	DebugProvider.register_section(SECTION_FIXTURE, fixture_snapshot)
	DebugProvider.register_section(SECTION_SCENE, scene_snapshot)


## Reads fixture defaults when the fixture and its factory are available.
static func fixture_snapshot() -> Dictionary[String, Variant]:
	if not ResourceLoader.exists(FIXTURE_SCRIPT_PATH):
		return {}
	var fixture_script := load(FIXTURE_SCRIPT_PATH) as Script
	if fixture_script == null:
		return {}
	if not _takes_no_required_args(fixture_script.get_script_method_list(), MAKE_DEFAULT_METHOD):
		return {}
	var fixture_default: Variant = fixture_script.call(MAKE_DEFAULT_METHOD)
	return _snapshot_from_factory(fixture_default)


## Reads a Dictionary snapshot from the fixture object when available.
static func _snapshot_from_factory(fixture_default: Variant) -> Dictionary[String, Variant]:
	if not (fixture_default is Object):
		return {}
	var fixture_object := fixture_default as Object
	if not _takes_no_required_args(fixture_object.get_method_list(), SNAPSHOT_METHOD):
		return {}
	var fixture_data: Variant = fixture_object.call(SNAPSHOT_METHOD)
	if not (fixture_data is Dictionary):
		return {}
	var fixture_dictionary := fixture_data as Dictionary
	var snapshot: Dictionary[String, Variant] = {}
	for fixture_key: Variant in fixture_dictionary:
		snapshot[str(fixture_key)] = fixture_dictionary[fixture_key]
	return snapshot


## True when the method exists and has no required arguments.
static func _takes_no_required_args(method_list: Array[Dictionary], method_name: String) -> bool:
	for method_info: Dictionary in method_list:
		if str(method_info.get("name", "")) != method_name:
			continue
		var raw_args: Variant = method_info.get("args", [])
		var raw_defaults: Variant = method_info.get("default_args", [])
		if not (raw_args is Array) or not (raw_defaults is Array):
			return false
		return (raw_args as Array).size() == (raw_defaults as Array).size()
	return false


## Returns the live scene identity as dump data.
static func scene_snapshot() -> Dictionary[String, Variant]:
	var main_loop := Engine.get_main_loop() as SceneTree
	var current_scene: Node = null
	if main_loop != null:
		current_scene = main_loop.current_scene
	return {SCENE_KEY_CURRENT: str(current_scene.name) if current_scene != null else "none"}
