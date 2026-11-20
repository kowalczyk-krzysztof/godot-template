class_name SkillCheckerTest
extends GameSuite
## Regression suite for the first-party GDScript project and Steam checkers.

const PROJECT_CHECKER_SCRIPT := preload("res://tools/check_godot_project.gd")
const STEAM_CHECKER_SCRIPT := preload("res://tools/check_steam_vdf.gd")
const PROJECT_TEMP_DIR := "skill_checker_project"
const CHECKER_TEMP_FILES: Array[String] = [
	"skill_checker_app_build.vdf",
	"skill_checker_project/project.godot",
	"skill_checker_project/app_build.vdf",
	"skill_checker_project/depot_build_67890.vdf",
	"skill_checker_project/content/game.pck",
	"skill_checker_project/content/unreadable.pck",
	"skill_checker_project/assets/icon.png",
	"skill_checker_project/assets/icon.png.import",
	"skill_checker_project/main.tscn",
	"skill_checker_project/scripts/entry.gd",
	"skill_checker_project/scripts/entry.gd.uid",
	"skill_checker_project/addons/gdUnit4/.gdignore",
	"skill_checker_project/addons/gdUnit4/fixture.gd",
	"skill_checker_project/addons/gdUnit4/plugin.cfg",
]


func before_test() -> void:
	super.before_test()
	_clear_checker_temp_files()


func after_test() -> void:
	super.after_test()
	_clear_checker_temp_files()
	cleanup_temp_root()


func test_temp_paths_are_isolated_between_suite_instances() -> void:
	var first_path := temp_path(PROJECT_TEMP_DIR)
	var second_suite: GameSuite = GameSuite.new()
	var second_path := second_suite.temp_path(PROJECT_TEMP_DIR)
	assert_bool(first_path != second_path).is_true()
	second_suite.after_test()
	second_suite.cleanup_temp_root()
	second_suite.free()


func test_non_ascii_steam_app_id_reports_validation_error() -> void:
	var issues := _run_steam_checker('"AppBuild" { "AppID" "²" "Depots" { "123" "depot.vdf" } }')
	(
		assert_bool(_issues_contain_message(issues, 'AppID "²" is not a positive whole number'))
		. is_true()
	)


func test_zero_and_non_ascii_steam_depot_ids_report_validation_error() -> void:
	for depot_id: String in ["0", "²"]:
		var app_build := '"AppBuild" { "AppID" "123" "Depots" { "%s" "depot.vdf" } }' % depot_id
		var issues := _run_steam_checker(app_build)
		(
			assert_bool(
				_issues_contain_message(
					issues, 'depot ID "%s" in Depots is not a positive number' % depot_id
				)
			)
			. is_true()
		)


func test_valid_steam_build_reports_mapped_content() -> void:
	var content_text := "fixture content"
	var project_root := _prepare_steam_checker_project(content_text)
	var checker := STEAM_CHECKER_SCRIPT.Checker.new()
	checker.run(project_root.path_join("app_build.vdf"))
	assert_bool(checker.usage_problem().is_empty()).is_true()
	assert_bool(checker.has_errors()).is_false()
	assert_bool(checker.has_warnings()).is_false()
	assert_bool(checker.depots.size() == 1).is_true()
	var depot := checker.depots[0]
	assert_bool(int(depot["files"]) == 1).is_true()
	assert_bool(int(depot["bytes"]) == content_text.to_utf8_buffer().size()).is_true()


func test_unreadable_steam_content_reports_error() -> void:
	var project_root := _prepare_steam_checker_project("fixture content")
	var checker := STEAM_CHECKER_SCRIPT.Checker.new()
	checker.content_size_reader = Callable(self, "_unreadable_content_size")
	checker.run(project_root.path_join("app_build.vdf"))
	assert_bool(checker.has_errors()).is_true()
	assert_bool(_issues_contain_message(checker.issues, "mapped file could not be read")).is_true()


func test_project_checker_reports_missing_script_resource() -> void:
	var project_root := _prepare_project_checker_project()
	var scripts_dir := project_root.path_join("scripts")
	(
		assert_bool(
			write_text_file(
				scripts_dir.path_join("entry.gd"),
				'extends Node\nconst MISSING = preload("res://missing.gd")\n'
			)
		)
		. is_true()
	)
	var checker := PROJECT_CHECKER_SCRIPT.Checker.new(project_root)
	checker.run()
	var missing_script := false
	for issue: Dictionary in checker.issues:
		if issue["code"] == "script-path-missing":
			missing_script = true
	assert_bool(missing_script).is_true()


func test_project_checker_ignores_path_calls_inside_script_strings() -> void:
	var project_root := _prepare_project_checker_project()
	var script_text := (
		"extends Node\n"
		+ "const EXAMPLE := 'preload(\"res://missing.gd\")'\n"
		+ "const DOC := \"\"\"\n"
		+ "preload(\"res://missing.gd\")\n"
		+ "\"\"\"\n"
	)
	(
		assert_bool(
			write_text_file(project_root.path_join("scripts/entry.gd"), script_text)
		)
		. is_true()
	)
	var checker := PROJECT_CHECKER_SCRIPT.Checker.new(project_root)
	checker.run()
	assert_bool(_issues_contain_code(checker.issues, "script-path-missing")).is_false()


func test_project_checker_reports_missing_multiline_script_resource() -> void:
	var project_root := _prepare_project_checker_project()
	var script_text := (
		"extends Node\n"
		+ "const MISSING := preload(\n"
		+ "    \"res://missing.gd\"\n"
		+ ")\n"
	)
	assert_bool(
		write_text_file(project_root.path_join("scripts/entry.gd"), script_text)
	).is_true()
	var checker := PROJECT_CHECKER_SCRIPT.Checker.new(project_root)
	checker.run()
	assert_bool(_issues_contain_code(checker.issues, "script-path-missing")).is_true()


func test_project_checker_reports_connection_with_reused_broken_node_name() -> void:
	var project_root := _prepare_project_checker_project()
	var scene_text := (
		'[gd_scene format=3]\n'
		+ '[node name="Root" type="Node"]\n'
		+ '[node name="Orphan" type="Node" parent="Missing"]\n'
		+ '[node name="Other" type="Node" parent="."]\n'
		+ '[connection signal="child_entered_tree" from="Other/Orphan" to="."]\n'
	)
	assert_bool(write_text_file(project_root.path_join("main.tscn"), scene_text)).is_true()
	var checker := PROJECT_CHECKER_SCRIPT.Checker.new(project_root)
	checker.run()
	assert_bool(_issues_contain_code(checker.issues, "node-parent-missing")).is_true()
	assert_bool(_issues_contain_code(checker.issues, "connection-node-missing")).is_true()


func test_project_checker_warns_when_scan_depth_is_exceeded() -> void:
	var project_root := _prepare_project_checker_project()
	var deep_path := project_root.path_join("scripts")
	for _index: int in range(PROJECT_CHECKER_SCRIPT.Checker.MAX_SCAN_DEPTH):
		deep_path = deep_path.path_join("d")
	assert_bool(DirAccess.make_dir_recursive_absolute(deep_path) == OK).is_true()
	assert_bool(
		write_text_file(
			deep_path.path_join("deep.gd"),
			'extends Node\nconst MISSING = preload("res://missing.gd")\n'
		)
	).is_true()
	var checker := PROJECT_CHECKER_SCRIPT.Checker.new(project_root)
	checker.run()
	assert_bool(_issues_contain_code(checker.issues, "scan-depth-limit")).is_true()


func test_project_checker_ignores_path_references_in_project_comments() -> void:
	var project_root := _prepare_project_checker_project()
	var project_text := (
		"[application]\n"
		+ 'run/main_scene="res://main.tscn" ; Example "res://missing.tscn"\n'
	)
	assert_bool(write_text_file(project_root.path_join("project.godot"), project_text)).is_true()
	var checker := PROJECT_CHECKER_SCRIPT.Checker.new(project_root)
	checker.run()
	assert_bool(_issues_contain_code(checker.issues, "project-path-missing")).is_false()
	assert_bool(checker.has_errors()).is_false()


func test_project_checker_skips_vendored_gdunit_references() -> void:
	var project_root := _prepare_project_checker_project()
	var vendored_dir := project_root.path_join("addons/gdUnit4")
	assert_bool(DirAccess.make_dir_recursive_absolute(vendored_dir) == OK).is_true()
	(
		assert_bool(
			write_text_file(
				vendored_dir.path_join("fixture.gd"),
				'extends Node\nconst MISSING = preload("res://missing.gd")\n'
			)
		)
		. is_true()
	)
	var checker := PROJECT_CHECKER_SCRIPT.Checker.new(project_root)
	checker.run()
	assert_bool(_issues_contain_code(checker.issues, "script-path-missing")).is_false()


func test_project_checker_validates_explicit_vendor_plugin_existence() -> void:
	var project_root := _prepare_project_checker_project()
	var vendored_dir := project_root.path_join("addons/gdUnit4")
	assert_bool(DirAccess.make_dir_recursive_absolute(vendored_dir) == OK).is_true()
	assert_bool(write_text_file(vendored_dir.path_join(".gdignore"), "")).is_true()
	assert_bool(write_text_file(vendored_dir.path_join("plugin.cfg"), "[plugin]\n")).is_true()
	(
		assert_bool(
			write_text_file(
				project_root.path_join("project.godot"),
				(
					'[application]\nrun/main_scene="res://main.tscn"\n'
					+ '[editor_plugins]\nenabled=PackedStringArray('
					+ '"res://addons/gdUnit4/plugin.cfg", '
					+ '"res://addons/gdUnit4/missing.cfg")\n'
				)
			)
		)
		. is_true()
	)
	var checker := PROJECT_CHECKER_SCRIPT.Checker.new(project_root)
	checker.run()
	assert_bool(_issues_contain_code(checker.issues, "path-in-ignored-dir")).is_false()
	assert_bool(_issues_contain_code(checker.issues, "project-path-missing")).is_true()


func test_unreadable_project_file_does_not_report_missing_main_scene() -> void:
	var project_root := temp_path(PROJECT_TEMP_DIR)
	assert_bool(DirAccess.make_dir_absolute(project_root) == OK).is_true()
	(
		assert_bool(write_text_file(project_root.path_join("project.godot"), "[application]\n"))
		. is_true()
	)
	var checker := PROJECT_CHECKER_SCRIPT.Checker.new(
		project_root, Callable(self, "_reject_project_config")
	)
	var report: Variant = checker.run()
	var unreadable_count := 0
	var missing_main_scene := false
	for issue: Dictionary in checker.issues:
		if issue["code"] == "file-unreadable":
			unreadable_count += 1
		elif issue["code"] == "main-scene-not-set":
			missing_main_scene = true
	assert_bool(unreadable_count == 1).is_true()
	assert_bool(missing_main_scene).is_false()
	assert_bool(int(report["warning_count"]) >= 1).is_true()


func test_project_checker_downgrades_missing_paths_when_uid_sidecars_are_unreadable() -> void:
	var project_root := _prepare_project_checker_project()
	assert_bool(
		DirAccess.make_dir_recursive_absolute(project_root.path_join("assets")) == OK
	).is_true()
	assert_bool(
		write_text_file(project_root.path_join("scripts/entry.gd"), "extends Node\n")
	).is_true()
	assert_bool(
		write_text_file(project_root.path_join("scripts/entry.gd.uid"), "uid://script")
	).is_true()
	assert_bool(write_text_file(project_root.path_join("assets/icon.png"), "fixture")).is_true()
	assert_bool(
		write_text_file(
			project_root.path_join("assets/icon.png.import"), 'uid="uid://texture"\n'
		)
	).is_true()
	var scene_text := (
		'[gd_scene load_steps=3 format=3]\n'
		+ '[ext_resource type="Script" uid="uid://script" path="res://missing.gd" id="1_script"]\n'
		+ '[ext_resource type="Texture2D" uid="uid://texture" path="res://missing.png" id="2_texture"]\n'
		+ '[node name="Root" type="Node"]\n'
		+ 'script = ExtResource("1_script")\n'
	)
	assert_bool(write_text_file(project_root.path_join("main.tscn"), scene_text)).is_true()
	var checker := PROJECT_CHECKER_SCRIPT.Checker.new(
		project_root, Callable(self, "_reject_uid_sidecars")
	)
	checker.run()
	assert_bool(_issues_contain_code(checker.issues, "file-unreadable")).is_true()
	assert_bool(_issues_contain_code(checker.issues, "uid-index-incomplete")).is_true()
	assert_bool(_issues_contain_code(checker.issues, "ext-resource-missing")).is_false()
	assert_bool(checker.has_errors()).is_false()


func _run_steam_checker(app_build: String) -> Array[Dictionary]:
	var app_build_path := temp_path("skill_checker_app_build.vdf")
	assert_bool(write_text_file(app_build_path, app_build)).is_true()
	var checker := STEAM_CHECKER_SCRIPT.Checker.new()
	checker.run(app_build_path)
	assert_bool(checker.has_errors()).is_true()
	return checker.issues


func _unreadable_content_size(_path: String) -> int:
	return -1


func _issues_contain_message(issues: Array[Dictionary], expected: String) -> bool:
	for issue: Dictionary in issues:
		if str(issue.get("message", "")).contains(expected):
			return true
	return false


func _issues_contain_code(issues: Array[Dictionary], expected: String) -> bool:
	for issue: Dictionary in issues:
		if str(issue.get("code", "")) == expected:
			return true
	return false


func _prepare_steam_checker_project(content_text: String) -> String:
	var project_root := temp_path(PROJECT_TEMP_DIR)
	assert_bool(DirAccess.make_dir_absolute(project_root) == OK).is_true()
	var content_dir := project_root.path_join("content")
	assert_bool(DirAccess.make_dir_absolute(content_dir) == OK).is_true()
	assert_bool(write_text_file(content_dir.path_join("game.pck"), content_text)).is_true()
	assert_bool(
		write_text_file(
			project_root.path_join("depot_build_67890.vdf"),
			(
				'"DepotBuild" { "DepotID" "67890" "FileMapping" { '
				+ '"LocalPath" "game.pck" "DepotPath" "." "Recursive" "0" } }'
			)
		)
	).is_true()
	assert_bool(
		write_text_file(
			project_root.path_join("app_build.vdf"),
			(
				'"AppBuild" { "AppID" "12345" "Desc" "Test" "Preview" "1" '
				+ '"ContentRoot" "content" "Depots" { '
				+ '"67890" "depot_build_67890.vdf" } }'
			)
		)
	).is_true()
	return project_root


func _prepare_project_checker_project() -> String:
	var project_root := temp_path(PROJECT_TEMP_DIR)
	assert_bool(DirAccess.make_dir_absolute(project_root) == OK).is_true()
	assert_bool(
		DirAccess.make_dir_recursive_absolute(project_root.path_join("scripts")) == OK
	).is_true()
	(
		assert_bool(
			write_text_file(
				project_root.path_join("project.godot"),
				'[application]\nrun/main_scene="res://main.tscn"\n'
			)
		)
		. is_true()
	)
	(
		assert_bool(
			write_text_file(
				project_root.path_join("main.tscn"),
				'[gd_scene format=3]\n\n[node name="Root" type="Node"]\n'
			)
		)
		. is_true()
	)
	return project_root


func _reject_project_config(path: String) -> Variant:
	if path.get_file() == "project.godot":
		return null
	return ""


func _reject_uid_sidecars(path: String) -> Variant:
	if path.ends_with(".uid") or path.ends_with(".import"):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text := file.get_as_text()
	file.close()
	return text


func _clear_checker_temp_files() -> void:
	clear_temp_files(CHECKER_TEMP_FILES)
	var project_dir := temp_path(PROJECT_TEMP_DIR)
	if DirAccess.dir_exists_absolute(project_dir):
		_remove_checker_tree(project_dir)


func _remove_checker_tree(path: String) -> void:
	var directory := DirAccess.open(path)
	assert_bool(directory != null).is_true()
	if directory == null:
		return
	directory.include_hidden = true
	for child_dir: String in directory.get_directories():
		_remove_checker_tree(path.path_join(child_dir))
	for child_file: String in directory.get_files():
		assert_bool(DirAccess.remove_absolute(path.path_join(child_file)) == OK).is_true()
	assert_bool(DirAccess.remove_absolute(path) == OK).is_true()
