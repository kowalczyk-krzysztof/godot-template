#!/usr/bin/env bash
# Files that carry project values. Source this file:
#   . "$ROOT/tools/lib_targets.sh"
# bootstrap.sh and scaffold.sh use this list. Documentation and tests that
# mention tokens are intentionally excluded.
TARGET_FILES=(
	"project.godot"
	"export_presets.cfg"
	"i18n/game.pot"
	"i18n/game_pl.po"
	"README.md"
	"COPYRIGHT.md"
	"THIRD_PARTY_ASSETS.md"
	"GAME_LICENSE"
)

validate_target_files() {
	local caller="$1"
	local project_root="$2"
	local relative_path
	for relative_path in "${TARGET_FILES[@]}"; do
		if [ ! -f "$project_root/$relative_path" ]; then
			echo "$caller: missing carrier $relative_path; fresh copies must have every TARGET_FILES entry" >&2
			return 1
		fi
	done
}
