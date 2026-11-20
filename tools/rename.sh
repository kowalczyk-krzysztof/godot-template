#!/usr/bin/env bash
# Move or rename a project path and update documentation references.
# Usage: tools/rename.sh <old> <new> (run from the project root).
# Both paths are repository-relative. File moves include the .uid companion.
# The script updates registry paths, scanned docs, and generated indexes.
# It does not update code references; check those after the move and run
# tools/validate.sh.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export LC_ALL=C
cd "$ROOT"
. "$ROOT/tools/lib_docs.sh"

usage() {
	echo "usage: tools/rename.sh <old> <new>" >&2
	exit 1
}

if [ "$#" -ne 2 ]; then
	usage
fi
OLD="$1"
NEW="$2"
if [ -z "$OLD" ] || [ -z "$NEW" ]; then
	usage
fi
for path in "$OLD" "$NEW"; do
	case "$path" in
		/*|*..*|*'|'*|*'`'*|*$'\t'*|*$'\n'*)
			echo "rename: paths must be repository-relative without '..', table delimiters, tabs, or newlines: $path" >&2
			exit 1
			;;
	esac
done
case "$OLD" in
	docs/ARCHITECTURE.md|docs/areas.json|.agents/skills|.agents/skills/*|.agents/skills/*/SKILL.md|.agents/skills/registry.tsv|tools/agent_map.sh)
		echo "rename: $OLD is generated or required by the registry workflow; update its source instead" >&2
		exit 1
		;;
esac
if [ ! -e "$OLD" ]; then
	echo "rename: missing $OLD; nothing to move" >&2
	exit 1
fi
if [ -e "$NEW" ]; then
	echo "rename: $NEW already exists; pick another target" >&2
	exit 1
fi
MAP_HELPER="$ROOT/tools/agent_map.sh"
"$MAP_HELPER" --check-registry

move_path() {
	if git ls-files --error-unmatch "$1" >/dev/null 2>&1; then
		mkdir -p "$(dirname "$2")"
		git mv -- "$1" "$2"
	elif [ -d "$1" ] && [ -n "$(git ls-files -- "$1" | head -n 1)" ]; then
		# Move tracked contents with git so the new path stays tracked.
		mkdir -p "$(dirname "$2")"
		git mv -- "$1" "$2"
	else
		# Move untracked paths with mv; Git detects the rename at commit.
		mkdir -p "$(dirname "$2")"
		mv -- "$1" "$2"
	fi
}

move_path "$OLD" "$NEW"
echo "rename: moved $OLD -> $NEW"

# Move Godot's .uid sidecar with the scene or script.
if [ -f "$OLD.uid" ]; then
	move_path "$OLD.uid" "$NEW.uid"
	echo "rename: moved $OLD.uid -> $NEW.uid"
fi

if ! "$MAP_HELPER" --rename-path "$OLD" "$NEW"; then
	echo "rename: failed to update registry paths after moving $OLD" >&2
	exit 1
fi

# Replace complete path tokens literally, including res:// paths and .uid
# sidecars.
rename_token_in_file() {
	local target_path="$1"
	local rename_tmp="$target_path.tmp"
	# Remove the temporary rewrite if interrupted.
	trap 'rm -f "$rename_tmp"' EXIT
	OLD_PATH="$OLD" NEW_PATH="$NEW" awk '
		{
			line = $0
			out = ""
			token = ENVIRON["OLD_PATH"]
			value = ENVIRON["NEW_PATH"]
			name_before = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.-"
			name_after = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-"
			pos = 1
			while ((found = index(substr(line, pos), token)) > 0) {
				abs = pos + found - 1
				before_ok = (abs == 1) || (index(name_before, substr(line, abs - 1, 1)) == 0)
				after_ch = substr(line, abs + length(token), 1)
				after_ok = (after_ch == "") || (index(name_after, after_ch) == 0)
				if (before_ok && after_ok) {
					out = out substr(line, pos, abs - pos) value
					pos = abs + length(token)
				} else {
					out = out substr(line, pos, abs - pos + 1)
					pos = abs + 1
				}
			}
			print out substr(line, pos)
		}
	' "$target_path" > "$rename_tmp" && mv "$rename_tmp" "$target_path" || {
		trap - EXIT
		rm -f "$rename_tmp"
		echo "rename: failed to rewrite $target_path" >&2
		return 1
	}
	trap - EXIT
}

touched_docs=0
repair_failed=0
while IFS= read -r doc_file; do
	if grep -q -F -- "$OLD" "$doc_file"; then
		if rename_token_in_file "$doc_file"; then
			echo "rename: repaired ${doc_file#$ROOT/}"
			touched_docs=$((touched_docs + 1))
		else
			repair_failed=1
		fi
	fi
done < <(list_doc_files)
if [ "$repair_failed" -ne 0 ]; then
	echo "rename: one or more doc repairs failed; areas.json left alone" >&2
	exit 1
fi
if [ "$touched_docs" -eq 0 ]; then
	echo "rename: no doc mentions $OLD"
fi
"$MAP_HELPER" --sync
echo "rename: refreshed generated skill catalog and area indexes"
echo "rename: next: grep code for '$OLD', then run tools/validate.sh --stage \"doc links\" --stage \"agent map\""
