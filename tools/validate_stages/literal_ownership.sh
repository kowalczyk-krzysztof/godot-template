#!/usr/bin/env bash
# "literal ownership" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_literal_ownership; see tools/README.md.
check_literal_ownership() {
# Own repeated shipped node names with *_NAME constants. One-off lookups stay
# readable as literals. Strip comments before matching.
name_pat='(\.name|(^|[^A-Za-z0-9_.])name)[[:space:]]*!?==?[[:space:]]*"[^"*]*"|find_child[[:space:]]*\([[:space:]]*"[^"*]*"|get_node_or_null[[:space:]]*\([[:space:]]*"[^"*]*"'
scan_paths=("$ROOT/scenes" "$ROOT/ui" "$ROOT/game" "$ROOT/audio")
for scan_path in "${scan_paths[@]}"; do
	if [ ! -d "$scan_path" ] || [ ! -r "$scan_path" ]; then
		check_fail "cannot scan missing or unreadable path: ${scan_path#$ROOT/}"
		fail_stage "$STAGE_NAME"
		return
	fi
done
if candidate_names="$(grep -rnoE --include='*.gd' -e "$name_pat" -- "${scan_paths[@]}" 2>&1)"; then
	scan_status=0
else
	scan_status=$?
fi
case "$scan_status" in
	0) ;;
	1) candidate_names="" ;;
	*)
		echo "$candidate_names" >&2
		check_fail "could not scan source paths for node-name literals"
		fail_stage "$STAGE_NAME"
		return
		;;
esac
candidate_names="$(printf '%s\n' "$candidate_names" | sed -e 's/#.*$//' | grep -E -e "$name_pat" || true)"
unowned_names=""
while IFS= read -r candidate; do
	[ -n "$candidate" ] || continue
	node_name="$(printf '%s\n' "$candidate" | sed -n -E 's/.*"([^"]*)".*/\1/p')"
	[ -n "$node_name" ] || continue
	repeated_count="$(printf '%s\n' "$candidate_names" | grep -F -e "\"$node_name\"" | wc -l | tr -d '[:space:]')"
	if [ "$repeated_count" -gt 1 ]; then
		unowned_names="${unowned_names}${candidate}
"
	fi
done <<< "$candidate_names"
if [ -n "$unowned_names" ]; then
	echo "$unowned_names" >&2
	check_fail "a repeated shipped node name is a raw literal; own it with a *_NAME const"
	fail_stage "$STAGE_NAME"
else
	check_pass "repeated shipped node names live in consts"
fi
}
