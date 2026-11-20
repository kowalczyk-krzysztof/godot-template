#!/usr/bin/env bash
# Add documentation entries for a new architecture area.
# Usage: tools/new_area.sh <area> <entry>... [--suite <suite>] [--owner <dir>]
# <area> names the area; each <entry> is an existing entry-point path.
# --suite selects an existing suite. --owner sets the MODULES folder when
# entries span folders; otherwise the script uses their shared directory.
# Adds a registry area, regenerates its indexes, and appends the MODULES
# skeleton. Create the code and suite first.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export LC_ALL=C
cd "$ROOT"
MODULES="$ROOT/docs/MODULES.md"
SUITE="tests/TemplateTest.gd"
OWNER_OVERRIDE=""

usage() {
	echo "usage: tools/new_area.sh <area> <entry>... [--suite <suite>] [--owner <dir>]" >&2
	exit 1
}

if [ "$#" -lt 2 ]; then
	usage
fi
AREA="$1"
shift
case "$AREA" in
	*'|'*|*'`'*)
		echo "new_area: area must not contain | or backtick (it lands in a markdown table row): $AREA" >&2
		exit 1
		;;
esac
ENTRIES=()
while [ "$#" -gt 0 ]; do
	case "$1" in
		--suite)
			if [ "$#" -lt 2 ]; then
				usage
			fi
			SUITE="$2"
			shift 2
			;;
		--suite=*)
			SUITE="${1#--suite=}"
			shift
			;;
		--owner)
			if [ "$#" -lt 2 ]; then
				usage
			fi
			OWNER_OVERRIDE="$2"
			shift 2
			;;
		--owner=*)
			OWNER_OVERRIDE="${1#--owner=}"
			shift
			;;
		-*)
			echo "new_area: unknown flag $1" >&2
			usage
			;;
		*)
			ENTRIES+=("$1")
			shift
			;;
	esac
done
if [ "${#ENTRIES[@]}" -eq 0 ]; then
	usage
fi
if [ -z "$SUITE" ]; then
	echo "new_area: --suite needs a non-empty value" >&2
	usage
fi
for entry_path in "${ENTRIES[@]}" "$SUITE"; do
	case "$entry_path" in
		/*|*..*)
			echo "new_area: entry must be repository-relative without '..': $entry_path" >&2
			exit 1
			;;
	esac
	if [ ! -e "$ROOT/$entry_path" ]; then
		echo "new_area: missing $entry_path; create the code first, then scaffold" >&2
		exit 1
	fi
done

formatted_entries=""
for entry_path in "${ENTRIES[@]}"; do
	if [ -n "$formatted_entries" ]; then
		formatted_entries="$formatted_entries, \`$entry_path\`"
	else
		formatted_entries="\`$entry_path\`"
	fi
done
if [ -n "$OWNER_OVERRIDE" ]; then
	owner_dir="${OWNER_OVERRIDE%/}/"
else
	owner_dir="$(dirname "${ENTRIES[0]}")/"
	for entry_path in "${ENTRIES[@]}"; do
		while :; do
			case "$entry_path" in
				"$owner_dir"*) break ;;
			esac
			if [ "$owner_dir" = "./" ] || [ "$owner_dir" = "/" ]; then
				break
			fi
			owner_dir="$(dirname "${owner_dir%/}")/"
		done
	done
fi
if [ "$owner_dir" = "./" ] || [ "$owner_dir" = "/" ]; then
	echo "new_area: entries span folders with no common directory; pass --owner <dir> to name the owner" >&2
	exit 1
fi

area_args=(--add-area "$AREA" --suite "$SUITE")
for entry_path in "${ENTRIES[@]}"; do
	area_args+=(--entry "$entry_path")
done
"$ROOT/tools/agent_map.sh" "${area_args[@]}"

if grep -q -F "## \`$owner_dir\`" "$MODULES"; then
	echo "new_area: $MODULES already names $owner_dir; update its file list by hand"
else
	{
		echo ""
		echo "## \`$owner_dir\`"
		echo ""
		echo "Area \`$AREA\` entry points and suite hook."
		echo ""
		echo "- Key files: $formatted_entries."
		echo "- Tests: \`$SUITE\` (add \`func test_*()\` cases extending the shared base, then run tools/validate.sh)."
	} >> "$MODULES"
	echo "new_area: appended $owner_dir skeleton to docs/MODULES.md"
fi

"$ROOT/tools/agent_map.sh" --sync
echo "new_area: refreshed generated skill catalog and area indexes"
echo "new_area: next: add tests, widen dir-scoped validate scans, then run tools/validate.sh"
