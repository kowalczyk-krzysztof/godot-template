#!/usr/bin/env bash
# "placeholders" validation stage. Sourced by tools/validate.sh, never
# executed directly. Defines check_placeholders; see tools/README.md.
check_placeholders() {
# The fresh template keeps its tokens; a filled project must not.
# Scan from the project root so reports use relative paths.
. "$ROOT/tools/lib_tokens.sh"
. "$ROOT/tools/lib_targets.sh"
# Fail if a required carrier is missing.
for relative_path in "${TARGET_FILES[@]}"; do
	if [ ! -f "$ROOT/$relative_path" ]; then
		check_fail "placeholder carrier is missing: $relative_path"
		fail_stage "$STAGE_NAME"
		return 0
	fi
done
token_grep_args=()
for token_name in "${TOKEN_NAMES[@]}"; do
	token_grep_args+=(-e "$token_name")
done
token_hits="$({ cd "$ROOT" && grep -rn -s "${token_grep_args[@]}" -- "${TARGET_FILES[@]}" || true; } | TOKEN_LIST="${TOKEN_NAMES[*]}" awk '{
	sep = index($0, ":")
	file = substr($0, 1, sep - 1)
	rest = substr($0, sep + 1)
	sep = index(rest, ":")
	line = substr(rest, 1, sep - 1)
	content = substr(rest, sep + 1)
	n = split(ENVIRON["TOKEN_LIST"], tokens, " ")
	for (i = 1; i <= n; i++) {
		if (index(content, tokens[i]) > 0) {
			print file ":" line " " tokens[i]
		}
	}
}')"
strip_args=()
for token_name in "${TOKEN_NAMES[@]}"; do
	strip_args+=(-e "s/$token_name//g")
done
variant_args=()
for bare_variant in "${BARE_VARIANTS[@]}"; do
	variant_args+=(-e "$bare_variant")
done
if grep -q 'config/name="<PROJECT_NAME>"' "$ROOT/project.godot"; then
	check_warn "shipped files still carry placeholders"
else
	if [ -n "$token_hits" ]; then
		echo "$token_hits" >&2
		check_fail "placeholders remain; run tools/bootstrap.sh"
		fail_stage "$STAGE_NAME"
	else
		check_pass "shipped files carry no placeholders"
	fi
	# Exact spelling only: strip the real tokens first, so whatever
	# uppercase or hyphenated variant remains is a true misspelling.
	# YEAR matches token-shaped only, so ordinary uppercase prose
	# never trips the sweep.
	bare_fail=0
	for relative_path in "${TARGET_FILES[@]}"; do
		shipped_file="$ROOT/$relative_path"
		if sed "${strip_args[@]}" "$shipped_file" | grep -q "${variant_args[@]}"; then
			check_fail "${shipped_file#$ROOT/} carries a bare token variant; keep exact <TOKEN> spelling"
			bare_fail=1
		fi
	done
	if [ "$bare_fail" -ne 0 ]; then
		fail_stage "$STAGE_NAME"
	else
		check_pass "tokens keep exact spelling"
	fi
fi
}
