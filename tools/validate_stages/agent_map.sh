#!/usr/bin/env bash
# "agent map" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_agent_map; see tools/README.md.
check_agent_map() {
	local map_fail=0

	if ! "$ROOT/tools/test_agent_map.sh" >/dev/null; then
		check_fail "registry routing and metadata regression tests failed"
		map_fail=1
	fi
	if ! grep -q -F 'tools/agent_map.sh <keyword>' "$ROOT/AGENTS.md"; then
		check_fail "AGENTS.md must route task keywords through tools/agent_map.sh"
		map_fail=1
	fi

	if [ "$map_fail" -ne 0 ]; then
		fail_stage "$STAGE_NAME"
	else
		check_pass "registry routing and generated indexes are consistent"
	fi
}
