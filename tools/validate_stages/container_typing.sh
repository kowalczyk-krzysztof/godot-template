#!/usr/bin/env bash
# "container typing" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_container_typing; see tools/README.md.
check_container_typing() {
# Prefer typed containers for parameters and local variables. Dynamic
# boundaries need a reasoned `# typed-container-exception:` comment.
# The scan covers functions and lambdas, strips comments, and includes
# embedded scripts in scenes.
filter_container_exceptions() {
	local candidates="$1"
	local hit file location line previous
	while IFS= read -r hit; do
		if [ -z "$hit" ]; then
			continue
		fi
		file="${hit%%:*}"
		location="${hit#*:}"
		line="${location%%:*}"
		if ! previous="$(sed -n "$((line - 1))p" "$file")"; then
			printf '%s\n' "$hit"
			continue
		fi
		if printf '%s\n' "$previous" | grep -Eq '^[[:space:]]*#[[:space:]]*typed-container-exception:[[:space:]]+[^[:space:]].*$'; then
			continue
		fi
		printf '%s\n' "$hit"
	done <<<"$candidates"
}
signature_candidates="$(grep -rnE --include='*.gd' --include='*.tscn' -e 'func' -- scenes tests ui game audio i18n .agents tools | sed 's/#.*$//' | grep -E -e 'func.*[(: ]Array([^[]|$)' -e 'func.*[(: ]Dictionary([^[]|$)' || true)"
local_candidates="$(grep -rnE --include='*.gd' --include='*.tscn' -e 'var ' -- scenes tests ui game audio i18n .agents tools | sed 's/#.*$//' | grep -E -e '^[^:]*:[0-9]+:[[:space:]]+(static )?var ' | grep -E -e ': ?Array([^[]|$)' -e ': ?Dictionary([^[]|$)' -e ':=[[:space:]]*[[]' -e ':=[[:space:]]*[{]' || true)"
bare_signature_hits="$(filter_container_exceptions "$signature_candidates")"
bare_local_hits="$(filter_container_exceptions "$local_candidates")"
if [ -n "$bare_signature_hits$bare_local_hits" ]; then
	if [ -n "$bare_signature_hits" ]; then
		echo "$bare_signature_hits" >&2
	fi
	if [ -n "$bare_local_hits" ]; then
		echo "$bare_local_hits" >&2
	fi
	check_fail "a signature or local carries a bare container without a typed-container-exception rationale"
	fail_stage "$STAGE_NAME"
else
	check_pass "containers are typed or have a dynamic-boundary exception"
fi
}
