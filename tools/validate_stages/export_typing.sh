#!/usr/bin/env bash
# "export typing" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_export_typing; see tools/README.md.
check_export_typing() {
# Explicit @export types keep translation extraction reliable. Scan GDScript
# and embedded scene scripts, not catalog or asset files.
if grep -rn --include='*.gd' --include='*.tscn' -e '@export.*:=' -e '@export.*var[[:space:]][[:space:]]*[A-Za-z_0-9][A-Za-z_0-9]*[[:space:]][[:space:]]*=[^=]' -- scenes tests ui game audio i18n .agents tools; then
	check_fail "an @export infers its type; declare it explicitly"
	fail_stage "$STAGE_NAME"
else
	check_pass "every @export states its type"
fi

}
