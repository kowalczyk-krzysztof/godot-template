#!/usr/bin/env bash
# "third-party links" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_third_party_links; see tools/README.md.
check_third_party_links() {
# Check local targets in THIRD_PARTY_ASSETS.md. Ignore URLs, anchors,
# placeholders, and globs.
links_fail=0
while IFS= read -r link_target; do
	if [ ! -e "$ROOT/$link_target" ]; then
		check_fail "THIRD_PARTY_ASSETS.md links miss $link_target"
		links_fail=1
	fi
done < <(grep -o -E '\]\([^)]+\)' "$ROOT/THIRD_PARTY_ASSETS.md" | sed 's/^](//; s/)$//' | grep -v -E -e '^https?://' -e '^#' -e '<' -e '\*' || true)
if [ "$links_fail" -ne 0 ]; then
	fail_stage "$STAGE_NAME"
else
	check_pass "every asset link hits its target"
fi

}
