#!/usr/bin/env bash
# "node lookup" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_node_lookup; see tools/README.md.
check_node_lookup() {
# Scan shipped game directories; tools inspect projects without building
# the game tree. Match get_node( so get_node_or_null() is not flagged.
if grep -rn -e 'get_node[[:space:]]*(' -- scenes ui game audio; then
	check_fail "a shipped lookup uses get_node(); use get_node_or_null and handle null"
	fail_stage "$STAGE_NAME"
else
	check_pass "shipped lookups use get_node_or_null"
fi
}
