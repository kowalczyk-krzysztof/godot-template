#!/usr/bin/env bash
# "godot version" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_godot_version; see tools/README.md.
check_godot_version() {
# Dependent stages read this result and refuse to invoke an unpinned engine.
GODOT_PIN_VALID=0
# An unreadable or empty pin file must fail fast: without this the case
# below matches everything against an empty pin and prints a bogus PASS.
if [ ! -r "$ROOT/.godot-version" ]; then
	check_fail ".godot-version is missing or unreadable; cannot verify the binary"
	fail_stage "$STAGE_NAME"
	return 0
fi
PINNED="$(tr -d '[:space:]' < "$ROOT/.godot-version")"
if [ -z "$PINNED" ]; then
	check_fail ".godot-version is empty; cannot verify the binary"
	fail_stage "$STAGE_NAME"
	return 0
fi
# godot --version prints e.g. 4.7.2.stable.official.<hash>; the pin file
# spells the same release 4.7.2-stable (every dash becomes a dot).
PINNED_DOTTED="$(printf '%s' "$PINNED" | sed 's/-/./g')"
# The version check requires a short timeout, so a hung binary cannot wedge
# validation.
if command -v timeout >/dev/null 2>&1; then
	ACTUAL_VERSION="$(HOME="$GODOT_HOME" timeout -k 5 30 "$GODOT" --version 2>/dev/null | head -n 1)"
elif command -v gtimeout >/dev/null 2>&1; then
	ACTUAL_VERSION="$(HOME="$GODOT_HOME" gtimeout -k 5 30 "$GODOT" --version 2>/dev/null | head -n 1)"
else
	echo "godot version: timeout or gtimeout is required; install GNU coreutils if needed" >&2
	check_fail "a timeout binary is required"
	fail_stage "$STAGE_NAME"
	return 0
fi
case "$ACTUAL_VERSION" in
	"$PINNED_DOTTED"*)
		GODOT_PIN_VALID=1
		check_pass "binary $ACTUAL_VERSION matches pinned $PINNED"
		;;
	*)
		check_fail "binary disagrees with the pin: running '$ACTUAL_VERSION', pinned '$PINNED'"
		check_fail "install Godot $PINNED or point GODOT_BIN at it"
		fail_stage "$STAGE_NAME"
		;;
esac
# project.godot stores only the minor line in config/features.
PINNED_MINOR="$(printf '%s' "$PINNED" | sed -E 's/^([0-9]+\.[0-9]+).*/\1/')"
if grep -q "config/features=.*\"$PINNED_MINOR\"" "$ROOT/project.godot"; then
	check_pass "project.godot feature line matches $PINNED_MINOR"
else
	check_fail "project.godot config/features does not list $PINNED_MINOR"
	fail_stage "$STAGE_NAME (project.godot)"
fi
}
