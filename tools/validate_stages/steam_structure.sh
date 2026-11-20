#!/usr/bin/env bash
# "steam structure" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_steam_structure; see tools/README.md.
check_steam_structure() {
# Check that each depot named by the app build exists and has required fields.
# The GDScript checker validates values after Steam IDs and content are set.
steam_fail=0
app_build="$ROOT/steam/app_build.vdf"
for app_token in '"AppID"' '"Depots"' '"ContentRoot"' '"BuildOutput"' '"Preview"'; do
	if ! grep -q -F "$app_token" "$app_build"; then
		check_fail "steam/app_build.vdf misses $app_token"
		steam_fail=1
	fi
done
while IFS= read -r depot_script; do
	if [ ! -f "$ROOT/steam/$depot_script" ]; then
		check_fail "steam/app_build.vdf names a missing depot script: $depot_script"
		steam_fail=1
	fi
done < <(grep -o -E '"depot_build_[A-Za-z0-9_]+\.vdf"' "$app_build" | tr -d '"' || true)
# Avoid a literal glob when no depot scripts exist; restore the option below.
shopt -s nullglob
for depot_script in "$ROOT"/steam/depot_build_*.vdf; do
	for depot_token in '"DepotID"' '"ContentRoot"' '"FileMapping"'; do
		if ! grep -q -F "$depot_token" "$depot_script"; then
			check_fail "${depot_script#$ROOT/} misses $depot_token"
			steam_fail=1
		fi
	done
done
shopt -u nullglob
if grep -q -F '<STEAM_APP_ID>' "$app_build"; then
	printf '%s\n' "SKIP steam values (Steam IDs unfilled)"
elif [ -z "$(find "$ROOT/steam/content" -type f 2>/dev/null | head -n 1)" ]; then
	check_warn "steam values unchecked (content unstaged)"
elif [ "${GODOT_PIN_VALID:-0}" -ne 1 ]; then
	printf '%s\n' "SKIP steam values (Godot pin mismatch)"
else
	steam_timeout_bin=""
	if command -v timeout >/dev/null 2>&1; then
		steam_timeout_bin="timeout"
	elif command -v gtimeout >/dev/null 2>&1; then
		steam_timeout_bin="gtimeout"
	fi
	if [ -z "$steam_timeout_bin" ]; then
		echo "steam structure: no timeout binary; cannot run the checker safely" >&2
		check_fail "a timeout binary is required to run the Steam checker"
		steam_fail=1
	else
		if HOME="$GODOT_HOME" "$steam_timeout_bin" -k 5 60 "$GODOT" --headless --path "$ROOT" --script "res://tools/check_steam_vdf.gd" -- "$app_build" --strict; then
			steam_check_status=0
		else
			steam_check_status=$?
		fi
		if [ "$steam_check_status" -eq 0 ]; then
			check_pass "steam values pass check_steam_vdf.gd --strict"
		else
			if [ "$steam_check_status" -eq 124 ]; then
				echo "steam structure: checker timed out after 60s" >&2
			fi
			check_fail "steam values fail check_steam_vdf.gd --strict (see errors above)"
			steam_fail=1
		fi
	fi
fi
if [ "$steam_fail" -ne 0 ]; then
	fail_stage "$STAGE_NAME"
else
	check_pass "app and depot scripts agree on their tokens"
fi

}
