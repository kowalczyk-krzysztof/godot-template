#!/usr/bin/env bash
# "tests" validation stage. Sourced by tools/validate.sh, never executed
# directly. Defines check_tests; see tools/README.md.
check_tests() {
if [ "${GODOT_PIN_VALID:-0}" -ne 1 ]; then
	echo "-- skip tests (Godot pin mismatch)"
elif ! "$ROOT/tools/test.sh" ${TEST_ARGS[@]+"${TEST_ARGS[@]}"}; then
	fail_stage "$STAGE_NAME"
fi
}
