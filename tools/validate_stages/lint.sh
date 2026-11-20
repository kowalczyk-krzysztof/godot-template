#!/usr/bin/env bash
# "lint" validation stage. Sourced by tools/validate.sh, never executed
# directly. Defines check_lint; see tools/README.md.
check_lint() {
# Require a readable, non-empty version pin before checking gdlint.
if [ ! -r "$ROOT/.gdtoolkit-version" ]; then
	check_fail ".gdtoolkit-version is missing or unreadable; cannot verify gdlint"
	fail_stage "$STAGE_NAME"
	return 0
fi
PINNED_TOOLKIT="$(tr -d '[:space:]' < "$ROOT/.gdtoolkit-version")"
if [ -z "$PINNED_TOOLKIT" ]; then
	check_fail ".gdtoolkit-version is empty; cannot verify gdlint"
	fail_stage "$STAGE_NAME"
	return 0
fi
if command -v gdlint >/dev/null 2>&1; then
	# gdlint prints its name before the version; the pin stores only the version.
	INSTALLED_LINT="$(gdlint --version 2>/dev/null | head -n 1)"
	case "$INSTALLED_LINT" in
		"gdlint $PINNED_TOOLKIT"*)
			lint_key_tmp="$(mktemp -d)"
			trap '[ -n "${lint_key_tmp:-}" ] && rm -rf "$lint_key_tmp"' EXIT
			if (cd "$lint_key_tmp" && gdlint -d >/dev/null 2>&1); then
				lint_default_keys="$(grep -o -E '^[a-z-]+:' "$lint_key_tmp/gdlintrc" || true)"
				lint_repo_keys="$(grep -o -E '^[a-z-]+:' "$ROOT/gdlintrc" || true)"
				for lint_repo_key in $lint_repo_keys; do
					if ! printf '%s\n' "$lint_default_keys" | grep -q -x -F -- "$lint_repo_key"; then
						check_fail "gdlintrc names unknown key ${lint_repo_key%:}; compare with gdlint -d output"
						lint_keys_fail=1
					fi
				done
			else
				check_fail "cannot dump gdlint defaults; gdlint install looks broken"
				lint_keys_fail=1
			fi
			if [ -n "${lint_key_tmp:-}" ]; then rm -rf "$lint_key_tmp"; fi
			# The EXIT trap guarded only this temp dir; release it so the rest of
			# the run never inherits a stale cleanup.
			trap - EXIT
			if [ "${lint_keys_fail:-0}" -ne 0 ]; then
				fail_stage "$STAGE_NAME"
			fi
			if lint_out="$(gdlint .agents addons/dev_console audio game scenes tests tools ui 2>&1)"; then
				printf '%s\n' "${color_green}PASS${color_reset} sources pass lint with no problems"
			else
				printf '%s\n' "$lint_out" >&2
				fail_stage "$STAGE_NAME"
			fi
			;;
		*)
			check_fail "gdlint disagrees with the pin: running '$INSTALLED_LINT', pinned 'gdlint $PINNED_TOOLKIT'"
			check_fail "run: pip install \"gdtoolkit==$PINNED_TOOLKIT\""
			fail_stage "$STAGE_NAME"
			;;
	esac
else
	check_fail "gdlint not installed; run: pip install \"gdtoolkit==$PINNED_TOOLKIT\""
	fail_stage "$STAGE_NAME"
fi

}
