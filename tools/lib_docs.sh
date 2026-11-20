#!/usr/bin/env bash
# Markdown files scanned by the doc-links stage and tools/rename.sh.
# Source this file:
#   . "$ROOT/tools/lib_docs.sh"
#   list_doc_files  # prints one absolute path per line
# Skill guides are excluded because their examples use illustrative paths.
# Keep the search depth in sync if documentation moves deeper.
list_doc_files() {
	find "$ROOT/AGENTS.md" "$ROOT/README.md" "$ROOT/COPYRIGHT.md" "$ROOT/THIRD_PARTY_ASSETS.md" "$ROOT/steam/README.md" "$ROOT/tools/README.md" "$ROOT/docs" -maxdepth 3 -name '*.md' -type f 2>/dev/null || true
}
