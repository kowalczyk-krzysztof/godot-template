#!/usr/bin/env bash
# "import" validation stage. Sourced by tools/validate.sh, never executed
# directly. Defines check_import; see tools/README.md.
check_import() {
if [ "${GODOT_PIN_VALID:-0}" -ne 1 ]; then
	echo "-- skip import (Godot pin mismatch)"
else
	if command -v timeout >/dev/null 2>&1; then
		HOME="$GODOT_HOME" timeout -k 10 120 "$GODOT" --headless --path "$ROOT" --import
		import_status=$?
	elif command -v gtimeout >/dev/null 2>&1; then
		HOME="$GODOT_HOME" gtimeout -k 10 120 "$GODOT" --headless --path "$ROOT" --import
		import_status=$?
	else
		echo "import: timeout or gtimeout is required; install GNU coreutils if needed" >&2
		import_status=1
	fi
	if [ "$import_status" -eq 124 ]; then
		echo "import: timed out after 120s" >&2
		fail_stage "$STAGE_NAME"
	elif [ "$import_status" -ne 0 ]; then
		fail_stage "$STAGE_NAME"
	fi
fi
}
