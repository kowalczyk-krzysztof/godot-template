#!/usr/bin/env bash
# "theme ownership" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_theme_ownership; see tools/README.md.
check_theme_ownership() {
# The standalone debug console owns its own theme and is intentionally excluded.
local scan_roots=(scenes tests ui game audio .agents tools)
local scan_paths=()
local palette_paths=("$ROOT/ui" "$ROOT/scenes" "$ROOT/game" "$ROOT/audio")
local scan_root
local scan_path
local color_hits
local override_output
local override_hits
local scan_status
local offtheme
local stage_failed=0

for scan_root in "${scan_roots[@]}"; do
	scan_path="$ROOT/$scan_root"
	if [ ! -d "$scan_path" ] || [ ! -r "$scan_path" ] || [ ! -x "$scan_path" ]; then
		check_fail "cannot scan missing or unreadable path: ${scan_path#$ROOT/}"
		fail_stage "$STAGE_NAME"
		return
	fi
	scan_paths+=("$scan_path")
done

# Keep palette literals in UiTheme or the owning gameplay tuning file.
if color_hits="$(grep -rn -e 'Color(' -- "${palette_paths[@]}" 2>&1)"; then
	scan_status=0
else
	scan_status=$?
fi
case "$scan_status" in
	0) ;;
	1) color_hits="" ;;
	*)
		echo "$color_hits" >&2
		check_fail "could not scan source paths for palette literals"
		fail_stage "$STAGE_NAME"
		return
		;;
esac
offtheme="$(printf '%s\n' "$color_hits" | grep -v -e "$ROOT/ui/theme/" -e 'tuning\.gd' -e '/tests/' | sed -e 's/#.*$//' -e 's/;.*$//' | grep -e 'Color(' || true)"
if [ -n "$offtheme" ]; then
	echo "$offtheme" >&2
	check_fail "a Color literal sits outside its owner; move it to UiTheme or a tuning file"
	stage_failed=1
fi

if [ "${THEME_OWNERSHIP_FIXTURES:-0}" != "1" ] &&
	! "$ROOT/tools/test_theme_ownership.sh" >/dev/null; then
	check_fail "theme ownership regression fixtures failed"
	fail_stage "$STAGE_NAME"
	return
fi

# Shared game UI overrides are applied through UiTheme. Strip comments before
# checking GDScript API calls and serialized theme_override properties.
if override_output="$(grep -rnE --include='*.gd' --include='*.tscn' \
	-e '(add|remove)_theme_[[:alnum:]_]*_override[[:space:]]*\(' \
	-e 'theme_override_[[:alnum:]_]+' -- "${scan_paths[@]}")"; then
	scan_status=0
else
	scan_status=$?
fi
if [ "$scan_status" -gt 1 ]; then
	echo "$override_output" >&2
	check_fail "could not scan source paths for theme overrides"
	fail_stage "$STAGE_NAME"
	return
fi
if ! override_hits="$(printf '%s\n' "$override_output" | awk -F: -v owner_prefix="$ROOT/ui/theme/" '
	NF < 3 { next }
	{
		source_path = $1
		if (index(source_path, owner_prefix) == 1) {
			next
		}
		source = substr($0, length($1) + length($2) + 3)
		if (source_path ~ /\.tscn$/) {
			sub(/;.*/, "", source)
		} else {
			sub(/#.*/, "", source)
		}
		if (source ~ /(add|remove)_theme_[[:alnum:]_]*_override[[:space:]]*\(/ ||
			source ~ /theme_override_[[:alnum:]_]+/) {
			print $0
		}
	}
')"; then
	check_fail "could not filter source paths for theme overrides"
	fail_stage "$STAGE_NAME"
	return
fi
if [ -n "$override_hits" ]; then
	echo "$override_hits" >&2
	check_fail "theme override APIs and properties must be owned by ui/theme"
	stage_failed=1
fi

if [ "$stage_failed" -ne 0 ]; then
	fail_stage "$STAGE_NAME"
else
	check_pass "palette literals and theme overrides live in their owners"
fi
}
