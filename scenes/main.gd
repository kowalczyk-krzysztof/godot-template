class_name MainScene
extends Node
## Minimal project host that applies the OS locale and registers the debug console.

## Name of the registered addon node under this scene.
const CONSOLE_NODE_NAME := "DebugConsole"
## Scene the addon creates; missing in release builds.
const CONSOLE_SCENE_PATH := "res://addons/dev_console/console.tscn"
## Addon script behind the scene.
const CONSOLE_SCRIPT_PATH := "res://addons/dev_console/console.gd"
## Game-side command list; excluded from release builds with the module.
const CONSOLE_COMMANDS_SCRIPT_PATH := "res://scenes/console_commands.gd"
## Element type build() must return; compared by path string, never loaded.
const CONSOLE_COMMAND_SCRIPT_PATH := "res://addons/dev_console/console_command.gd"
## Debug-section registrar on the commands script, probed before the call.
const REGISTER_SECTIONS_METHOD := "register_debug_sections"
## Command-list builder on the commands script, probed before the call.
const BUILD_COMMANDS_METHOD := "build"
## Console registrar on the addon script, probed before the call.
const REGISTER_CONSOLE_METHOD := "register_console"

## Checks a loaded script's method and argument count before a dynamic call.
static func _method_takes_arg_count(target: Script, method_name: String, arg_count: int) -> bool:
	for method_info: Dictionary in target.get_script_method_list():
		if str(method_info.get("name", "")) != method_name:
			continue
		var raw_args: Variant = method_info.get("args", [])
		var raw_defaults: Variant = method_info.get("default_args", [])
		if not (raw_args is Array) or not (raw_defaults is Array):
			return false
		var total_args := (raw_args as Array).size()
		var default_count := (raw_defaults as Array).size()
		return total_args - default_count <= arg_count and arg_count <= total_args
	return false


## Applies the OS language and registers the debug console when available.
func _ready() -> void:
	LocaleLoader.apply_os_locale()
	AudioManager.start_music(self)
	_register_console()


## Loads the debug console in debug builds when its files are available.
func _register_console() -> void:
	if not OS.is_debug_build():
		return
	if not ResourceLoader.exists(CONSOLE_SCENE_PATH):
		return
	if not ResourceLoader.exists(CONSOLE_COMMANDS_SCRIPT_PATH):
		return
	if not ResourceLoader.exists(CONSOLE_SCRIPT_PATH):
		return
	# Use engine types so release builds do not depend on addon classes.
	var console_script: Script = load(CONSOLE_SCRIPT_PATH) as Script
	var commands_script: Script = load(CONSOLE_COMMANDS_SCRIPT_PATH) as Script
	if console_script == null or commands_script == null:
		return
	_register_console_scripts(commands_script, console_script)


## Calls the console registration methods when their signatures match.
func _register_console_scripts(commands_script: Script, console_script: Script) -> void:
	if not _method_takes_arg_count(commands_script, REGISTER_SECTIONS_METHOD, 0):
		return
	commands_script.call(REGISTER_SECTIONS_METHOD)
	if not _method_takes_arg_count(commands_script, BUILD_COMMANDS_METHOD, 0):
		return
	# Keep the typed command array; Object.call requires its exact element type.
	var debug_commands: Variant = commands_script.call(BUILD_COMMANDS_METHOD)
	# Check the element script by path; the class name cannot identify
	# script-typed arrays, and a static addon type breaks release builds.
	if not (debug_commands is Array):
		return
	var command_list := debug_commands as Array
	var element_script := command_list.get_typed_script() as Script
	if element_script == null or element_script.resource_path != CONSOLE_COMMAND_SCRIPT_PATH:
		return
	if not _method_takes_arg_count(console_script, REGISTER_CONSOLE_METHOD, 2):
		return
	var game_console := console_script.call(REGISTER_CONSOLE_METHOD, self, debug_commands) as Node
	if game_console != null:
		game_console.name = CONSOLE_NODE_NAME
