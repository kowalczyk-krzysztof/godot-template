#!/usr/bin/env bash
# "doc links" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_doc_links; see tools/README.md.
check_doc_links() {
# Check that documented paths exist, resolving relative paths from the doc
# first and then the repo root. Skip placeholders, globs, and ignored files.
# Bare legal filenames resolve from the root. tools/rename.sh shares this
# file list through tools/lib_docs.sh.
. "$ROOT/tools/lib_docs.sh"
refs_fail=0
while IFS= read -r doc_file; do
	doc_dir="$(dirname "$doc_file")"
	while IFS= read -r path_token; do
		case "$path_token" in
			res://*) candidate="${path_token#res://}" ;;
			*/*.*|*/) candidate="$path_token" ;;
			*) continue ;;
		esac
		if [ -e "$doc_dir/$candidate" ] || [ -e "$ROOT/$candidate" ]; then
			continue
		fi
		if git -C "$ROOT" check-ignore -q "$candidate" 2>/dev/null || git -C "$ROOT" check-ignore -q "$doc_dir/$candidate" 2>/dev/null; then
			continue
		fi
		check_fail "${doc_file#$ROOT/} names a missing $path_token"
		refs_fail=1
	done < <({ grep -o -E 'res://[A-Za-z0-9_./-]+' "$doc_file"; grep -o -E '`[A-Za-z0-9_.-]+/[A-Za-z0-9_./-]+`' "$doc_file" | tr -d '`'; } | sort -u || true)
done < <(list_doc_files)
while IFS= read -r bare_token; do
	if [ ! -e "$ROOT/$bare_token" ]; then
		check_fail "docs name a missing $bare_token"
		refs_fail=1
	fi
done < <({ while IFS= read -r doc_file; do grep -h -o -E '`((LICENSE|GAME_LICENSE|COPYRIGHT|THIRD_PARTY_ASSETS)[A-Za-z0-9_.-]*)`' "$doc_file" 2>/dev/null || true; done < <(list_doc_files); } | tr -d '`' | sort -u || true)
if [ "$refs_fail" -ne 0 ]; then
	fail_stage "$STAGE_NAME"
else
	check_pass "referenced files exist"
fi

}
