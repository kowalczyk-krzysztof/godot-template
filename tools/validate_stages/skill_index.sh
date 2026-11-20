#!/usr/bin/env bash
# "skill index" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_skill_index; see tools/README.md.
check_skill_index() {
# The registry and on-disk skill directories must agree. Generated catalog
# and frontmatter content are checked in the agent-map stage.
skills_fail=0
if registry_check_output="$("$ROOT/tools/agent_map.sh" --check-registry 2>&1)"; then
	:
else
	if [ -n "$registry_check_output" ]; then
		printf '%s\n' "$registry_check_output" >&2
	fi
	check_fail ".agents/skills/registry.tsv is invalid or out of sync with skill directories"
	skills_fail=1
fi
for skill_dir in "$ROOT"/.agents/skills/*/; do
	skill_name="$(basename "$skill_dir")"
	if [ ! -f "$skill_dir/SKILL.md" ]; then
		check_fail "skill $skill_name lacks SKILL.md"
		skills_fail=1
	elif ! grep -q "^name: $skill_name\$" "$skill_dir/SKILL.md"; then
		check_fail "skill $skill_name frontmatter name does not match its directory"
		skills_fail=1
	fi
done
if [ "$skills_fail" -ne 0 ]; then
	fail_stage "$STAGE_NAME"
else
	check_pass "every skill joins the index"
fi

}
