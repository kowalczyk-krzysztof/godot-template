#!/usr/bin/env bash
# "export structure" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_export_structure; see tools/README.md.
check_export_structure() {
# Each preset needs a name, platform, and export path. The Steam macOS
# preset must export a zip containing the .app bundle.
structure_fail=0
for preset_field in 'name=' 'platform=' 'export_path='; do
	fieldless_preset="$(awk -v field="$preset_field" '/^\[preset\.[0-9]+\]$/{if (block != "" && !has_field) print block; block=$0; has_field=0; next} index($0, field) == 1{has_field=1} END{if (block != "" && !has_field) print block}' "$ROOT/export_presets.cfg" || true)"
	if [ -n "$fieldless_preset" ]; then
		check_fail "a preset block carries no $preset_field line: $fieldless_preset"
		structure_fail=1
	fi
done
while IFS= read -r steam_name; do
	if [ -z "$steam_name" ]; then
		continue
	fi
	steam_path="$(awk -v preset_name="$steam_name" '$0 == preset_name {found=1; next} found && /^\[preset\./{exit} found && /^export_path=/{print; exit}' "$ROOT/export_presets.cfg" || true)"
	case "$steam_path" in
		*.zip*) check_pass "$steam_name exports a zip" ;;
		*)
			check_fail "$steam_name must export a zip holding the .app bundle, got: $steam_path"
			structure_fail=1
			;;
	esac
done < <(grep -o '^name="[^"]*macOS[^"]*Steam[^"]*"$' "$ROOT/export_presets.cfg" || true)
if [ "$structure_fail" -ne 0 ]; then
	fail_stage "$STAGE_NAME"
else
	check_pass "every preset block carries its fields"
fi

}
