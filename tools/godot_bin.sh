#!/usr/bin/env bash
# Find the pinned Godot binary. Source this file, then call:
#   GODOT="$(godot_bin <tag>)" || exit 1
# Resolution order: GODOT_BIN, the .godot-bin record, then PATH and common
# install locations. A missing or invalid binary reports the setup command.
# godot_temp_home creates a temporary HOME under TMPDIR for isolated runs.
# Call it once after godot_bin:
#   GODOT_HOME="$(godot_temp_home)" || exit 1
godot_detect() {
	if command -v godot >/dev/null 2>&1; then
		command -v godot
		return 0
	fi
	# CI-shaped layout (see .github/workflows/validation.yml): a versioned
	# binary unpacked under ~/godot-bin. The pin check still applies, so a
	# stale copy fails loudly with guidance instead of running.
	if [ -n "${HOME:-}" ] && [ -d "$HOME/godot-bin" ]; then
		for home_candidate in "$HOME"/godot-bin/Godot*; do
			if [ -f "$home_candidate" ] && [ -x "$home_candidate" ]; then
				printf '%s' "$home_candidate"
				return 0
			fi
		done
	fi
	if [ -x "/Applications/Godot.app/Contents/MacOS/Godot" ]; then
		printf '%s' "/Applications/Godot.app/Contents/MacOS/Godot"
		return 0
	fi
	return 1
}
godot_bin() {
	local tag="${1:-godot}"
	local from_env="${GODOT_BIN:-}"
	if [ -n "$from_env" ]; then
		if [ ! -x "$from_env" ]; then
			if [ "$tag" = "check" ]; then
				echo "${color_red:-}FAIL${color_reset:-} GODOT_BIN is not executable: $from_env (run tools/bootstrap.sh --godot-bin or fix the path)" >&2
			else
				echo "$tag: GODOT_BIN is not executable: $from_env (run tools/bootstrap.sh --godot-bin or fix the path)" >&2
			fi
			return 1
		fi
		printf '%s' "$from_env"
		return 0
	fi
	local script_root
	script_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
	local record="$script_root/.godot-bin"
	if [ -f "$record" ]; then
		local recorded
		recorded="$(sed 's/^[[:space:]]*//;s/[[:space:]]*$//' "$record")"
		if [ -n "$recorded" ] && [ -x "$recorded" ]; then
			printf '%s' "$recorded"
			return 0
		fi
		if [ "$tag" = "check" ]; then
			echo "${color_red:-}FAIL${color_reset:-} .godot-bin record is unusable: ${recorded:-<empty>} (run tools/bootstrap.sh --godot-bin to refresh); falling back to detection" >&2
		else
			echo "$tag: .godot-bin record is unusable: ${recorded:-<empty>} (run tools/bootstrap.sh --godot-bin to refresh); falling back to detection" >&2
		fi
	fi
	local detected
	if detected="$(godot_detect)"; then
		printf '%s' "$detected"
		return 0
	fi
	# The validation speaks PASS/FAIL while the test entries keep their
	# own prefixes, so shape this error to the caller. The colors may be
	# unset under test.sh, hence the guarded expansion.
	if [ "$tag" = "check" ]; then
		echo "${color_red:-}FAIL${color_reset:-} no Godot binary (run tools/bootstrap.sh --godot-bin or set GODOT_BIN)" >&2
	else
		echo "$tag: no Godot binary (run tools/bootstrap.sh --godot-bin or set GODOT_BIN)" >&2
	fi
	return 1
}

# Verify a resolved binary against .godot-version. Usage:
#   godot_assert_pin "$GODOT" "$GODOT_HOME" <tag> || exit 1
godot_assert_pin() {
	local pin_godot="$1"
	local pin_home="$2"
	local tag="${3:-godot}"
	local script_root
	script_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
	if [ ! -r "$script_root/.godot-version" ]; then
		echo "$tag: .godot-version is missing or unreadable; cannot verify the binary" >&2
		return 1
	fi
	local pinned
	pinned="$(tr -d '[:space:]' < "$script_root/.godot-version")"
	if [ -z "$pinned" ]; then
		echo "$tag: .godot-version is empty; cannot verify the binary" >&2
		return 1
	fi
	# godot --version prints e.g. 4.7.2.stable.official.<hash>; the pin
	# spells the same release 4.7.2-stable (every dash becomes a dot).
	local pinned_dotted
	pinned_dotted="$(printf '%s' "$pinned" | sed 's/-/./g')"
	local actual_version
	if command -v timeout >/dev/null 2>&1; then
		actual_version="$(HOME="$pin_home" timeout -k 5 30 "$pin_godot" --version 2>/dev/null | head -n 1)"
	elif command -v gtimeout >/dev/null 2>&1; then
		actual_version="$(HOME="$pin_home" gtimeout -k 5 30 "$pin_godot" --version 2>/dev/null | head -n 1)"
	else
		echo "$tag: timeout or gtimeout is required; install GNU coreutils if needed" >&2
		return 1
	fi
	case "$actual_version" in
		"$pinned_dotted"*)
			return 0
			;;
		*)
			echo "$tag: binary disagrees with the pin: running '${actual_version:-<empty>}', pinned '$pinned' (install Godot $pinned or point GODOT_BIN at it)" >&2
			return 1
			;;
	esac
}

godot_temp_home() {
	local tmp_root="${TMPDIR:-/tmp}"
	# Strip one trailing slash: macOS TMPDIR carries one, and a doubled
	# slash in HOME confuses Godot's dir handling (spurious ObjectDB
	# snapshots error on an otherwise clean import).
	tmp_root="${tmp_root%/}"
	mktemp -d "$tmp_root/godot-home.XXXXXX"
}
