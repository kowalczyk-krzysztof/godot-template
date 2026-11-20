#!/usr/bin/env bash
# "skill refs" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_skill_refs; see tools/README.md.
check_skill_refs() {
# Skill names in code spans must resolve to a local skill directory.
# Slash paths point to sibling files; approved non-skill terms use the
# allowlist below.
refs_fail=0
# Keep approved non-skill terms in one list.
local -r skill_non_skill_terms="timeout-minutes blender-critic-loop"
for skill_doc in "$ROOT"/.agents/skills/*/SKILL.md; do
	while IFS= read -r span_token; do
		case "$span_token" in
			*/*) ;;
			[a-z]*-*[a-z0-9])
				if [ -d "$ROOT/.agents/skills/$span_token" ]; then
					:
				elif [[ " $skill_non_skill_terms " == *" $span_token "* ]]; then
					:
				else
					check_fail "${skill_doc#$ROOT/} points at a missing skill: '$span_token'; add non-skill terms to the allowlist in this file"
					refs_fail=1
				fi
				;;
		esac
	done < <(grep -o -E '`[A-Za-z0-9_./-]+`' "$skill_doc" | tr -d '`' || true)
done
if [ "$refs_fail" -ne 0 ]; then
	fail_stage "$STAGE_NAME"
else
	check_pass "cross-skill pointers resolve their targets"
fi

}
