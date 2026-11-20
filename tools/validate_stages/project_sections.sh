#!/usr/bin/env bash
# "project sections" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_project_sections; see tools/README.md.
check_project_sections() {
section_fail=0
if ! grep -q -x -F 'gdscript/warnings/int_as_enum_without_cast=2' "$ROOT/project.godot"; then
	check_fail "project.godot lost the enum warning-as-error pin (exact uncommented line required)"
	section_fail=1
fi
if ! grep -q -x -F 'enabled=PackedStringArray("res://addons/gdUnit4/plugin.cfg")' "$ROOT/project.godot"; then
	check_fail "project.godot lost the GdUnit4 plugin entry (exact uncommented line required)"
	section_fail=1
fi
for section_pin in unused_variable unused_parameter shadowed_variable shadowed_variable_base_class untyped_declaration incompatible_ternary; do
	if ! grep -q -x -F "gdscript/warnings/$section_pin=2" "$ROOT/project.godot"; then
		check_fail "project.godot lost the $section_pin warning-as-error pin (exact uncommented line required)"
		section_fail=1
	fi
done
if [ "$section_fail" -ne 0 ]; then
	fail_stage "$STAGE_NAME"
else
	check_pass "project.godot warning and test-plugin pins hold"
fi

}
