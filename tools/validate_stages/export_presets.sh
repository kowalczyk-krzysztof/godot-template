#!/usr/bin/env bash
# "export presets" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_export_presets; see tools/README.md.
check_export_presets() {
preset_fail=0
for preset_file in "$ROOT/export_presets.cfg"; do
	if ! grep -q '^name=' "$preset_file"; then
		check_fail "export_presets.cfg holds no presets"
		preset_fail=1
	fi
	# Check each preset separately; a file-wide check can miss one preset.
	# Every preset block carries its own exclude_filter: split the file
	# on preset headers and require the line in each block, so a doubled
	# filter in one preset cannot mask a missing one in another.
	filterless_preset="$(awk '/^\[preset\.[0-9]+\]$/{if (block != "" && !has_filter) print block; block=$0; has_filter=0; next} /^exclude_filter=/{has_filter=1} END{if (block != "" && !has_filter) print block}' "$preset_file" || true)"
	if [ -n "$filterless_preset" ]; then
		check_fail "a preset block carries no exclude_filter: $filterless_preset"
		preset_fail=1
	fi
	# Every preset's own exclude_filter must drop every dev entry: a
	# whole-file grep passes while a single preset still ships one.
	# This list is the single owner of the required tokens; module
	# READMEs excerpt it with "..." (see addons/dev_console/README.md).
	while IFS= read -r preset_line; do
		for required_token in 'addons/dev_console/*' 'tests/*' 'reports/*' 'addons/gdUnit4/*' '.agents/*' 'i18n/game.pot' '*.blend' '*.blend1' 'scenes/console_commands.gd' 'scenes/console_commands.gd.uid' 'tools/*' 'docs/*' 'steam/*' '.github/*' '.godot-bin' '.godot-version' '.gdtoolkit-version' 'AGENTS.md' 'gdlintrc' 'setup.sh' '.gitignore' 'README.md' '.gitattributes'; do
			if ! printf '%s' "$preset_line" | grep -q -F "$required_token"; then
				check_fail "a preset exclude_filter misses $required_token: $preset_line"
				preset_fail=1
			fi
		done
	done < <(grep '^exclude_filter=' "$preset_file")
	# The macOS twins (preset.0 and preset.4) stay identical outside
	# comments: they ship the same signing, privacy, and bundle surface.
	# Comment lines (^;) are excluded so notes never trip the check.
	twin_base="$(awk '/^\[preset\.0\.options\]/{in_block=1; next} /^\[/{in_block=0} in_block' "$preset_file" | grep -v '^;' || true)"
	twin_steam="$(awk '/^\[preset\.4\.options\]/{in_block=1; next} /^\[/{in_block=0} in_block' "$preset_file" | grep -v '^;' || true)"
	twin_diff="$(diff <(printf '%s\n' "$twin_base") <(printf '%s\n' "$twin_steam") || true)"
	if [ -n "$twin_diff" ]; then
		echo "$twin_diff" >&2
		check_fail "macOS twin option blocks drifted; change preset.0 and preset.4 together"
		preset_fail=1
	fi
done
if [ "$preset_fail" -ne 0 ]; then
	fail_stage "$STAGE_NAME"
else
	check_pass "dev modules stay out of every preset"
fi

}
