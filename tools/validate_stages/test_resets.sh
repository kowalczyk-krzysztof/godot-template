#!/usr/bin/env bash
# "test resets" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_test_resets; see tools/README.md.
check_test_resets() {
# Static state and autoloads must be reset by game_suite.before_test.
# Test hooks call super first, and each temp_path() file must be listed
# for cleanup. Scans include first-party tools and the console, not vendored addons.
resets_fail=0
while IFS= read -r source_file; do
	if ! grep -q -E '^[[:space:]]*static var ' "$source_file"; then
		continue
	fi
	if ! grep -q -E '^[[:space:]]*static func reset_test_state\(' "$source_file"; then
		check_fail "${source_file#$ROOT/} holds static state with no reset_test_state(); add one (empty with a why-doc only if reset is impossible)"
		resets_fail=1
		continue
	fi
	class_owner="$(grep -o -E '^[[:space:]]*class_name [A-Za-z0-9_]+' "$source_file" | head -n 1 | awk '{print $NF}' || true)"
	if [ -z "$class_owner" ]; then
		class_owner="$(basename "$source_file" .gd)"
	fi
	if ! grep -q -F -- "${class_owner}.reset_test_state(" "$ROOT/tests/game_suite.gd"; then
		check_fail "$class_owner defines reset_test_state() but tests/game_suite.gd never calls it; wire it into before_test"
		resets_fail=1
	fi
done < <(find "$ROOT/game" "$ROOT/audio" "$ROOT/ui" "$ROOT/scenes" "$ROOT/.agents" "$ROOT/tools" "$ROOT/addons/dev_console" -name '*.gd' -not -path '*/tests/*' -type f 2>/dev/null | sort || true)
if grep -q '^\[autoload\]' "$ROOT/project.godot"; then
	while IFS= read -r autoload_name; do
		if [ -z "$autoload_name" ]; then
			continue
		fi
		if ! grep -q -F -- "$autoload_name" "$ROOT/tests/game_suite.gd"; then
			check_fail "autoload $autoload_name is not named in tests/game_suite.gd; wire its test reset"
			resets_fail=1
		fi
	done < <(awk '/^\[autoload\]/{flag=1;next}/^\[/{flag=0}flag' "$ROOT/project.godot" | sed -n 's/^\([A-Za-z0-9_][A-Za-z0-9_]*\)=.*/\1/p' || true)
fi
# Suites resolve through find like tools/test.sh, so nested suites scan too.
while IFS= read -r suite_file; do
	if ! grep -q -E '^extends GameSuite([[:space:]]*#.*)?[[:space:]]*$' "$suite_file"; then
		check_fail "${suite_file#$ROOT/} does not extend GameSuite; suites share the base so resets run"
		resets_fail=1
	fi
done < <(find "$ROOT/tests" -name '*Test.gd' -type f | sort || true)
while IFS= read -r suite_file; do
	hook_missing="$(awk '
		{ sub(/#.*/, "") }
		/^func[[:space:]]+(before_test|after_test)[[:space:]]*\(/ {
			if (in_hook && (!hook_seen || !hook_ok)) { print hook_name }
			hook_name = $2
			sub(/\(.*/, "", hook_name)
			in_hook = 1
			hook_seen = 0
			hook_ok = 0
			next
		}
		/^[[:space:]]*$/ { next }
		/^[^[:space:]]/ {
			if (in_hook && (!hook_seen || !hook_ok)) { print hook_name }
			in_hook = 0
			next
		}
		in_hook && !hook_seen { hook_seen = 1; if (index($0, "super." hook_name "(") > 0) { hook_ok = 1 } }
		END { if (in_hook && (!hook_seen || !hook_ok)) { print hook_name } }
	' "$suite_file" || true)"
	if [ -n "$hook_missing" ]; then
		check_fail "${suite_file#$ROOT/} overrides $hook_missing without calling super.$hook_missing() first; shared resets would silently not run"
		resets_fail=1
	fi
done < <(find "$ROOT/tests" -name '*Test.gd' -type f | sort || true)
while IFS= read -r suite_file; do
	array_names="$(sed -n '/TEMP_FILES.*=.*\[/,/\]/p' "$suite_file" | tr "'" '"' | grep -o -E '"[^"]+"' | tr -d '"' || true)"
	while IFS= read -r temp_name; do
		if [ -z "$temp_name" ]; then
			continue
		fi
		if ! printf '%s\n' "$array_names" | grep -q -x -F -- "$temp_name"; then
			check_fail "${suite_file#$ROOT/} uses temp file $temp_name with no TEMP_FILES entry; add it so aborted runs clean up"
			resets_fail=1
		fi
	done < <({ grep -o -E 'temp_path\("[^"]+"\)' "$suite_file" | sed 's/temp_path("//; s/")$//'; grep -o -E "temp_path\('[^)]*'\)" "$suite_file" | sed "s/temp_path('//; s/')$//"; } || true)
done < <(find "$ROOT/tests" -name '*.gd' -type f | sort || true)
if [ "$resets_fail" -ne 0 ]; then
	fail_stage "$STAGE_NAME"
else
	check_pass "static state stays covered by test resets"
	check_pass "suites extend the shared base with wired hooks and covered temp lists"
fi

}
