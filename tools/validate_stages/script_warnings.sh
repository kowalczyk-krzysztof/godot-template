#!/usr/bin/env bash
# "script warnings" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_script_warnings; see tools/README.md.
check_script_warnings() {
if [ "${GODOT_PIN_VALID:-0}" -ne 1 ]; then
	echo "-- skip script warnings (Godot pin mismatch)"
	return 0
fi
# Check each shipped, test, tool, and debug-console script directly; import
# does not report unloaded scripts. Use a timeout and temporary HOME, and
# exclude vendored GdUnit4. The import cache is required to resolve classes.
warnings_fail=0
if [ ! -f "$ROOT/.godot/global_script_class_cache.cfg" ]; then
	check_fail "no import cache; run the import stage first (full runs import before this stage)"
	warnings_fail=1
elif ! command -v timeout >/dev/null 2>&1 && ! command -v gtimeout >/dev/null 2>&1; then
	echo "script warnings: timeout or gtimeout is required; install GNU coreutils if needed" >&2
	check_fail "a timeout binary is required"
	warnings_fail=1
else
	# Time out the batch so one hung engine cannot block validation.
	warn_timeout_bin=""
	if command -v timeout >/dev/null 2>&1; then
		warn_timeout_bin="timeout"
	elif command -v gtimeout >/dev/null 2>&1; then
		warn_timeout_bin="gtimeout"
	fi
	if warn_files="$(cd "$ROOT" && find .agents addons/dev_console audio game scenes tests tools ui -type f -name '*.gd' | sort)"; then
		warn_paths=()
		while IFS= read -r warn_file; do
			[ -n "$warn_file" ] && warn_paths+=("res://$warn_file")
		done <<< "$warn_files"
		if warn_output="$(
			(
				warn_tmp_dir="$(mktemp -d)" || exit 1
				trap 'rm -rf "$warn_tmp_dir"' EXIT
				if ! cat > "$warn_tmp_dir/check_scripts.gd" <<'GDSCRIPT'
extends SceneTree

func _initialize() -> void:
	var script_paths: PackedStringArray = OS.get_cmdline_user_args()
	var failed_scripts := false
	for script_path: String in script_paths:
		var loaded_script: Resource = ResourceLoader.load(script_path)
		if loaded_script == null:
			push_error("Unable to load script: " + script_path)
			failed_scripts = true
	quit(1 if failed_scripts else 0)
GDSCRIPT
				then
					exit 1
				fi
				HOME="$GODOT_HOME" "$warn_timeout_bin" -k 5 60 "$GODOT" --headless --path "$ROOT" --script "$warn_tmp_dir/check_scripts.gd" -- "${warn_paths[@]}" 2>&1
			)
		)"; then
			warn_status=0
		else
			warn_status=$?
		fi
		warn_hits="$(printf '%s\n' "$warn_output" | grep -a 'SCRIPT ERROR' -A1 | grep -a -o -E 'res://[A-Za-z0-9_/]+\.gd' | sort -u || true)"
		if [ "$warn_status" -eq 124 ] || [ "$warn_status" -eq 137 ]; then
			check_fail "engine analysis timed out after 60s while loading scripts"
			warnings_fail=1
		elif [ "$warn_status" -ne 0 ] || printf '%s\n' "$warn_output" | grep -a -q 'SCRIPT ERROR'; then
			if [ -n "$warn_hits" ]; then
				echo "$warn_hits" >&2
			else
				printf '%s\n' "$warn_output" | grep -a -E 'SCRIPT ERROR|ERROR:' >&2 || true
			fi
			check_fail "engine analysis fails on the listed scripts; fix the code instead of silencing it"
			warnings_fail=1
		fi
	else
		check_fail "could not enumerate GDScript source files"
		warnings_fail=1
	fi
fi
if [ "$warnings_fail" -ne 0 ]; then
	fail_stage "$STAGE_NAME"
else
	check_pass "scripts compile warning-free under pinned warnings"
fi

}
