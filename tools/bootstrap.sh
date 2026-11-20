#!/usr/bin/env bash
# Fill the project metadata placeholders.
# Usage: tools/bootstrap.sh <project_name> <bundle_id> <author_name> <author_email> [year]
# Use --godot-bin to record the pinned Godot binary instead.
# Replaces tokens in the project-value files; fails if any remain.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export LC_ALL=C
if [ "${1:-}" = "--godot-bin" ]; then
	# Record the pinned binary for project tools.
	# setup.sh continues to later steps if this command fails.
	. "$ROOT/tools/godot_bin.sh"
	. "$ROOT/tools/lib_color.sh"
	# Report a missing pin before reading it.
	if [ ! -r "$ROOT/.godot-version" ]; then
		echo "bootstrap: .godot-version is missing or unreadable; cannot find the pinned binary" >&2
		exit 1
	fi
	PINNED="$(tr -d '[:space:]' < "$ROOT/.godot-version")"
	if [ -z "$PINNED" ]; then
		echo "bootstrap: .godot-version is empty; cannot find the pinned binary" >&2
		exit 1
	fi
	# Same normalization as tools/validate_stages/godot_version.sh: every dash
	# becomes a dot, so multi-dash pins compare the same in both entry points.
	PINNED_DOTTED="$(printf '%s' "$PINNED" | sed 's/-/./g')"
	# Both version probes require a timeout so a hung binary cannot wedge setup.
	godot_probe_version() {
		if command -v timeout >/dev/null 2>&1; then
			timeout -k 5 30 "$1" --version 2>/dev/null | head -n 1
		elif command -v gtimeout >/dev/null 2>&1; then
			gtimeout -k 5 30 "$1" --version 2>/dev/null | head -n 1
		else
			echo "bootstrap: timeout or gtimeout is required; install GNU coreutils if needed" >&2
			return 1
		fi
	}
	if [ -n "${GODOT_BIN:-}" ]; then
		candidate="$GODOT_BIN"
	else
		candidate="$(godot_detect)" || {
			print_error "Make sure you have Godot installed"
			echo "bootstrap: no Godot binary found (install one or set GODOT_BIN)" >&2
			exit 1
		}
		if [ -f "$ROOT/.godot-bin" ]; then
			recorded="$(sed 's/^[[:space:]]*//;s/[[:space:]]*$//' "$ROOT/.godot-bin")"
			if [ -n "$recorded" ] && [ "$recorded" = "$candidate" ] && [ -x "$recorded" ]; then
				if ! record_version="$(godot_probe_version "$recorded")"; then
					echo "bootstrap: version probe failed for recorded binary: $recorded" >&2
					exit 1
				fi
				case "$record_version" in
					"$PINNED_DOTTED"*)
						print_success "Godot binary is already set to: $recorded ($PINNED)"
						exit 0 ;;
				esac
			fi
		fi
	fi
	if [ ! -x "$candidate" ]; then
		print_error "Make sure you have Godot installed"
		echo "bootstrap: not executable: $candidate" >&2
		exit 1
	fi
	if ! ACTUAL_VERSION="$(godot_probe_version "$candidate")"; then
		echo "bootstrap: version probe failed for candidate binary: $candidate" >&2
		exit 1
	fi
	case "$ACTUAL_VERSION" in
		"$PINNED_DOTTED"*)
			printf '%s\n' "$candidate" > "$ROOT/.godot-bin"
			print_success "Godot binary set to: $candidate ($PINNED)" ;;
		*)
			print_error "Make sure you have Godot installed"
			echo "bootstrap: version mismatch: running '$ACTUAL_VERSION', pinned '$PINNED' (.godot-version)" >&2
			echo "bootstrap: install Godot $PINNED or point GODOT_BIN at it" >&2
			exit 1 ;;
	esac
	exit 0
fi
if [ "$#" -lt 4 ] || [ "$#" -gt 5 ]; then
	echo "usage: tools/bootstrap.sh <project_name> <bundle_id> <author_name> <author_email> [year]" >&2
	exit 1
fi
PROJECT_NAME="$1"
BUNDLE_ID="$2"
AUTHOR_NAME="$3"
AUTHOR_EMAIL="$4"
YEAR="${5:-$(date +%Y)}"
. "$ROOT/tools/lib_tokens.sh"
. "$ROOT/tools/lib_fill.sh"
# Positional with TOKEN_NAMES: keep both orders frozen, extend together.
TOKEN_VALUES=("$PROJECT_NAME" "$BUNDLE_ID" "$AUTHOR_NAME" "$AUTHOR_EMAIL" "$YEAR")
if [ "${#TOKEN_NAMES[@]}" -ne "${#TOKEN_VALUES[@]}" ]; then
	echo "bootstrap: token names and values disagree; fix tools/lib_tokens.sh" >&2
	exit 1
fi
for value in "${TOKEN_VALUES[@]}"; do
	if [ -z "$value" ]; then
		echo "bootstrap: arguments must not be empty" >&2
		exit 1
	fi
	if ! validate_token_value "$value" "bootstrap"; then
		exit 1
	fi
done
# The replacement below is fully literal (see tools/lib_fill.sh), so
# values may contain slashes but never braces.
for value in "${TOKEN_VALUES[@]}"; do
	case "$value" in
		*\{*|\}*)
			echo "bootstrap: arguments must not contain { or }" >&2
			exit 1 ;;
	esac
done
. "$ROOT/tools/lib_targets.sh"
if ! validate_target_files "bootstrap" "$ROOT"; then
	exit 1
fi
for relative_path in "${TARGET_FILES[@]}"; do
	target_path="$ROOT/$relative_path"
	if [ ! -f "$target_path" ]; then
		echo "bootstrap: missing carrier $relative_path; fresh copies must have every TARGET_FILES entry" >&2
		exit 1
	fi
	for token_index in "${!TOKEN_NAMES[@]}"; do
		fill_token_in_target "${TOKEN_NAMES[$token_index]}" "${TOKEN_VALUES[$token_index]}" "$relative_path" "$target_path" || exit 1
	done
done
remaining=0
for relative_path in "${TARGET_FILES[@]}"; do
	target_path="$ROOT/$relative_path"
	if [ ! -f "$target_path" ]; then
		echo "bootstrap: missing carrier $relative_path; fresh copies must have every TARGET_FILES entry" >&2
		exit 1
	fi
	for token_name in "${TOKEN_NAMES[@]}"; do
		if grep -q -F -e "$token_name" -- "$target_path"; then
			echo "bootstrap: placeholder remains in $relative_path ($token_name)" >&2
			remaining=1
		fi
	done
done
if [ "$remaining" -ne 0 ]; then
	exit 1
fi
echo "bootstrap: filled placeholders for $PROJECT_NAME ($BUNDLE_ID)"
if [ "$#" -lt 5 ]; then
	echo "bootstrap: note: <YEAR> defaulted to $YEAR (pass a year to override)"
fi
