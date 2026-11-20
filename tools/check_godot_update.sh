#!/usr/bin/env bash
# Report whether a newer Godot stable exists than .godot-version pins.
# Usage: tools/check_godot_update.sh
# Read-only and network-dependent: exits 0 when current or ahead of the
# latest stable, 1 when a newer stable is available (or the pin diverges
# on the same line), 2 when the check itself could not run (offline).
# It never edits .godot-version; upgrading stays a deliberate one-line bump.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PIN_FILE="$ROOT/.godot-version"
if [ ! -f "$PIN_FILE" ]; then
	echo "godot-update: no .godot-version file" >&2
	exit 2
fi
if ! command -v curl >/dev/null 2>&1; then
	echo "godot-update: curl is not installed; check the latest stable manually" >&2
	exit 2
fi
PINNED="$(tr -d '[:space:]' < "$PIN_FILE")"
# A failed query must reach the empty-tag check below (exit 2, offline hint),
# not trip errexit here: curl fails under pipefail when offline.
LATEST_TAG="$(curl -fsSL --max-time 30 https://api.github.com/repos/godotengine/godot/releases/latest 2>/dev/null | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)" || true
if [ -z "$LATEST_TAG" ]; then
	echo "godot-update: could not query the latest Godot release (offline?)" >&2
	exit 2
fi
# GitHub tags look like 4.7.2-stable; .godot-version uses the same spelling.
# Compares the dotted numeric prefixes with POSIX awk (macOS sort lacks
# -V): prints -1 when the pin trails, 1 when it leads, 0 on the same line.
compare_versions() {
	awk -v pin="$1" -v latest="$2" 'BEGIN {
		sub(/[^0-9.].*$/, "", pin); sub(/[^0-9.].*$/, "", latest);
		pin_parts_n = split(pin, pin_parts, ".");
		latest_parts_n = split(latest, latest_parts, ".");
		part_count = (pin_parts_n > latest_parts_n ? pin_parts_n : latest_parts_n);
		for (part_index = 1; part_index <= part_count; part_index++) {
			pin_part = (part_index <= pin_parts_n ? pin_parts[part_index] + 0 : 0);
			latest_part = (part_index <= latest_parts_n ? latest_parts[part_index] + 0 : 0);
			if (pin_part < latest_part) { print -1; exit; }
			if (pin_part > latest_part) { print 1; exit; }
		}
		print 0;
	}'
}
case "$(compare_versions "$PINNED" "$LATEST_TAG")" in
	-1)
		echo "godot-update: pinned $PINNED, latest stable is $LATEST_TAG"
		echo "godot-update: to upgrade, set .godot-version to $LATEST_TAG and run tools/validate.sh"
		exit 1
		;;
	1)
		echo "godot-update: pinned $PINNED is ahead of latest stable $LATEST_TAG (nothing to do)"
		exit 0
		;;
	*)
		if [ "$LATEST_TAG" = "$PINNED" ]; then
			echo "godot-update: pinned $PINNED is the latest stable"
			exit 0
		fi
		echo "godot-update: pinned $PINNED differs from latest stable $LATEST_TAG on the same version line"
		echo "godot-update: to align, set .godot-version to $LATEST_TAG and run tools/validate.sh"
		exit 1
		;;
esac
