#!/usr/bin/env bash
# Critical safety contracts for maintained project tools.
# Sourced by tools/validate.sh; defines check_tool_contracts.
tool_contract_snapshot_carriers() {
	local project_root="$1"
	local relative_path
	for relative_path in "${TARGET_FILES[@]}"; do
		if [ -f "$project_root/$relative_path" ]; then
			cksum "$project_root/$relative_path"
		else
			printf 'missing %s\n' "$relative_path"
		fi
	done
}

check_tool_contracts() {
tool_contract_fail=0
. "$ROOT/tools/lib_targets.sh"

if (
	. "$ROOT/tools/lib_validate.sh"
	STAGE_FILTER=""
	should_run "godot version" && should_run "lint" && should_run "steam structure" \
		&& should_run "doc links"
	STAGE_FILTER="lint"
	should_run "lint" && ! should_run "steam structure"
); then
	:
else
	check_fail "validation must run all stages by default and honor --stage filters"
	tool_contract_fail=1
fi

TOOL_CONTRACT_TMP_DIR="$(mktemp -d)" || {
	check_fail "could not create the tool-contract temp directory"
	fail_stage "$STAGE_NAME"
	return 0
}
trap 'rm -rf "$TOOL_CONTRACT_TMP_DIR"' EXIT

hook_probe="$TOOL_CONTRACT_TMP_DIR/hook_probe"
hook_global_config="$hook_probe/global-config"
custom_hooks="$hook_probe/custom-hooks"
mkdir -p "$hook_probe/tools/githooks" "$custom_hooks"
if ! cp "$ROOT/tools/install-hooks.sh" "$ROOT/tools/lib_color.sh" "$hook_probe/tools/" \
	|| ! cp "$ROOT/tools/githooks/pre-push" "$hook_probe/tools/githooks/pre-push" \
	|| ! chmod +x "$hook_probe/tools/install-hooks.sh"; then
	check_fail "could not prepare an isolated hook-installation probe"
	tool_contract_fail=1
elif ! GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$hook_global_config" git -C "$hook_probe" init -q; then
	check_fail "could not initialize the hook-installation probe repository"
	tool_contract_fail=1
else
	custom_hook="$custom_hooks/pre-push"
	printf '#!/bin/sh\nexit 0\n' > "$custom_hook"
	chmod +x "$custom_hook"
	if ! GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$hook_global_config" \
		git -C "$hook_probe" config core.hooksPath "$custom_hooks"; then
		check_fail "could not configure the existing hook path probe"
		tool_contract_fail=1
	elif hook_output="$(GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$hook_global_config" \
		"$hook_probe/tools/install-hooks.sh" 2>&1)"; then
		check_fail "hook installer replaced an unrelated core.hooksPath"
		tool_contract_fail=1
	elif printf '%s\n' "$hook_output" | grep -Fq 'refusing to replace core.hooksPath' \
		&& [ "$(GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$hook_global_config" \
			git -C "$hook_probe" config core.hooksPath)" = "$custom_hooks" ] \
		&& [ -x "$custom_hook" ] && grep -Fq 'exit 0' "$custom_hook"; then
		:
	else
		check_fail "hook installer must explain and preserve an existing hook path"
		tool_contract_fail=1
	fi
fi

wrong_pin_godot="$TOOL_CONTRACT_TMP_DIR/wrong-pin-godot"
import_marker="$TOOL_CONTRACT_TMP_DIR/import-ran"
cat > "$wrong_pin_godot" <<'EOF'
#!/bin/sh
if [ "$1" = "--version" ]; then
	printf '%s\n' '99.0.0.stable.mock'
	exit 0
fi
for argument do
	if [ "$argument" = "--import" ]; then
		: > "$IMPORT_MARKER"
		exit 0
	fi
done
exit 0
EOF
if ! chmod +x "$wrong_pin_godot"; then
	check_fail "could not prepare the wrong-pin Godot probe"
	tool_contract_fail=1
elif wrong_pin_output="$(GODOT_BIN="$wrong_pin_godot" IMPORT_MARKER="$import_marker" "$ROOT/tools/validate.sh" --stage import 2>&1)"; then
	check_fail "validation accepted a Godot binary that disagrees with the pin"
	tool_contract_fail=1
elif printf '%s\n' "$wrong_pin_output" | grep -Fq 'binary disagrees with the pin' \
	&& printf '%s\n' "$wrong_pin_output" | grep -Fq -- '-- skip import (Godot pin mismatch)' \
	&& [ ! -e "$import_marker" ]; then
	:
else
	check_fail "selected import must check the pin and must not run --import on a mismatch"
	tool_contract_fail=1
fi

no_timeout_bin="$TOOL_CONTRACT_TMP_DIR/no-timeout-bin"
timeout_probe_godot="$TOOL_CONTRACT_TMP_DIR/timeout-probe-godot"
timeout_probe_marker="$TOOL_CONTRACT_TMP_DIR/timeout-probe-ran"
mkdir -p "$no_timeout_bin"
cat > "$timeout_probe_godot" <<'EOF'
#!/bin/sh
: > "$GODOT_PROBE_MARKER"
printf '%s\n' '4.7.2.stable.official.mock'
EOF
if ! chmod +x "$timeout_probe_godot"; then
	check_fail "could not prepare the timeout probe binary"
	tool_contract_fail=1
else
	timeout_bin_ready=1
	for timeout_command in bash dirname tr sed mktemp; do
		timeout_command_path="$(command -v "$timeout_command" || true)"
		if [ -z "$timeout_command_path" ] \
			|| ! ln -s "$timeout_command_path" "$no_timeout_bin/$timeout_command"; then
			check_fail "could not prepare the no-timeout PATH"
			tool_contract_fail=1
			timeout_bin_ready=0
			break
		fi
	done
	if [ "$timeout_bin_ready" -eq 1 ]; then
		if timeout_probe_output="$(GODOT_BIN="$timeout_probe_godot" GODOT_PROBE_MARKER="$timeout_probe_marker" PATH="$no_timeout_bin" "$ROOT/tools/bootstrap.sh" --godot-bin 2>&1)"; then
			check_fail "bootstrap ran Godot without a timeout utility"
			tool_contract_fail=1
		elif printf '%s\n' "$timeout_probe_output" | grep -Fq 'timeout or gtimeout is required' \
			&& [ ! -e "$timeout_probe_marker" ]; then
			:
		else
			check_fail "bootstrap must explain missing timeout support without running Godot"
			tool_contract_fail=1
		fi
		if timeout_probe_output="$(GODOT_BIN="$timeout_probe_godot" GODOT_PROBE_MARKER="$timeout_probe_marker" TMPDIR="$TOOL_CONTRACT_TMP_DIR" PATH="$no_timeout_bin" "$ROOT/tools/test.sh" --suite DebugProviderTest 2>&1)"; then
			check_fail "test runner ran Godot without a timeout utility"
			tool_contract_fail=1
		elif printf '%s\n' "$timeout_probe_output" | grep -Fq 'timeout or gtimeout is required' \
			&& [ ! -e "$timeout_probe_marker" ]; then
			:
		else
			check_fail "test runner must explain missing timeout support without running Godot"
			tool_contract_fail=1
		fi
	fi
fi

tool_contract_base="$TOOL_CONTRACT_TMP_DIR/base"
mkdir -p "$tool_contract_base/tools" "$tool_contract_base/i18n"
if ! cp "$ROOT/tools/bootstrap.sh" "$ROOT/tools/scaffold.sh" "$ROOT/tools/lib_fill.sh" "$ROOT/tools/lib_targets.sh" "$ROOT/tools/lib_tokens.sh" "$ROOT/tools/lib_color.sh" "$tool_contract_base/tools/" \
	|| ! cp "$ROOT/project.godot" "$ROOT/export_presets.cfg" "$ROOT/README.md" "$ROOT/COPYRIGHT.md" "$ROOT/THIRD_PARTY_ASSETS.md" "$ROOT/GAME_LICENSE" "$tool_contract_base/" \
	|| ! cp "$ROOT/i18n/game.pot" "$ROOT/i18n/game_pl.po" "$tool_contract_base/i18n/"; then
	check_fail "could not prepare an isolated bootstrap probe"
	tool_contract_fail=1
else
	invalid_name="$(printf 'Invalid\nName')"
	if "$tool_contract_base/tools/bootstrap.sh" "$invalid_name" com.example.demo Author author@example.com 2026 >/dev/null 2>&1 \
		|| ! grep -q -F '<PROJECT_NAME>' "$tool_contract_base/project.godot"; then
		check_fail "bootstrap must reject control characters before writing"
		tool_contract_fail=1
	fi

	missing_index=$((${#TARGET_FILES[@]} - 1))
	missing_carrier="${TARGET_FILES[$missing_index]}"
	bootstrap_missing="$TOOL_CONTRACT_TMP_DIR/bootstrap_missing"
	scaffold_missing="$TOOL_CONTRACT_TMP_DIR/scaffold_missing"
	if ! cp -R "$tool_contract_base" "$bootstrap_missing" \
		|| ! cp -R "$tool_contract_base" "$scaffold_missing"; then
		check_fail "could not prepare missing-carrier probes"
		tool_contract_fail=1
	else
		if ! rm "$bootstrap_missing/$missing_carrier"; then
			check_fail "could not remove a carrier for the bootstrap probe"
			tool_contract_fail=1
		else
			before_snapshot="$(tool_contract_snapshot_carriers "$bootstrap_missing")"
			if bootstrap_missing_output="$("$bootstrap_missing/tools/bootstrap.sh" 'Demo Game' com.example.demo Author author@example.com 2026 2>&1)"; then
				check_fail "bootstrap accepted a project with a missing carrier"
				tool_contract_fail=1
			elif ! printf '%s\n' "$bootstrap_missing_output" | grep -F "bootstrap: missing carrier $missing_carrier" >/dev/null \
				|| [ "$before_snapshot" != "$(tool_contract_snapshot_carriers "$bootstrap_missing")" ]; then
				check_fail "bootstrap must report a missing carrier before writing"
				tool_contract_fail=1
			fi
		fi

		if ! rm "$scaffold_missing/$missing_carrier"; then
			check_fail "could not remove a carrier for the scaffold probe"
			tool_contract_fail=1
		else
			before_snapshot="$(tool_contract_snapshot_carriers "$scaffold_missing")"
			if scaffold_missing_output="$("$scaffold_missing/tools/scaffold.sh" </dev/null 2>&1)"; then
				check_fail "scaffold accepted a project with a missing carrier"
				tool_contract_fail=1
			elif ! printf '%s\n' "$scaffold_missing_output" | grep -F "scaffold: missing carrier $missing_carrier" >/dev/null \
				|| [ "$before_snapshot" != "$(tool_contract_snapshot_carriers "$scaffold_missing")" ]; then
				check_fail "scaffold must report a missing carrier before prompting or writing"
				tool_contract_fail=1
			fi
		fi
	fi

	if ! "$tool_contract_base/tools/bootstrap.sh" 'Demo "quoted" \path' com.example.demo Author author@example.com 2026 >/dev/null 2>&1 \
		|| ! grep -Fqx 'config/name="Demo \"quoted\" \\path"' "$tool_contract_base/project.godot"; then
		check_fail "bootstrap must escape quoted metadata in Godot config carriers"
		tool_contract_fail=1
	fi
fi

fill_probe="$TOOL_CONTRACT_TMP_DIR/fill_probe.cfg"
printf 'config/name="<TOKEN>"\n' > "$fill_probe"
. "$ROOT/tools/lib_fill.sh"
exit_trap_before="$(trap -p EXIT)"
if ! fill_token_in_file '<TOKEN>' 'A "quoted" value' "$fill_probe" godot_config_string \
	|| [ "$(trap -p EXIT)" != "$exit_trap_before" ] \
	|| ! grep -Fqx 'config/name="A \"quoted\" value"' "$fill_probe"; then
	check_fail "fill helper must preserve cleanup traps and escape config strings"
	tool_contract_fail=1
fi

setup_probe="$TOOL_CONTRACT_TMP_DIR/setup_probe"
setup_mock_bin="$setup_probe/mock-bin"
mkdir -p "$setup_probe/tools" "$setup_mock_bin"
if ! cp "$ROOT/setup.sh" "$setup_probe/setup.sh" \
	|| ! cp "$ROOT/tools/lib_color.sh" "$setup_probe/tools/lib_color.sh"; then
	check_fail "could not prepare an isolated setup probe"
	tool_contract_fail=1
else
	printf '4.7.2\n' > "$setup_probe/.gdtoolkit-version"
	cat > "$setup_probe/tools/bootstrap.sh" <<'EOF'
#!/bin/sh
echo "simulated bootstrap warning" >&2
exit 9
EOF
	cat > "$setup_probe/tools/install-hooks.sh" <<'EOF'
#!/bin/sh
echo "simulated hook warning" >&2
exit 8
EOF
	cat > "$setup_probe/tools/scaffold.sh" <<'EOF'
#!/bin/sh
echo "simulated scaffold complete"
exit 0
EOF
	cat > "$setup_mock_bin/gdlint" <<'EOF'
#!/bin/sh
: > "$GDLINT_MARKER"
printf 'gdlint 0.0.0\n'
EOF
	if ! chmod +x "$setup_probe/setup.sh" "$setup_probe/tools/bootstrap.sh" \
		"$setup_probe/tools/install-hooks.sh" "$setup_probe/tools/scaffold.sh" \
		"$setup_mock_bin/gdlint"; then
		check_fail "could not prepare executable setup-probe scripts"
		tool_contract_fail=1
	else
		gdlint_marker="$setup_probe/gdlint-called"
		if ! setup_output="$(GDLINT_MARKER="$gdlint_marker" PATH="$setup_mock_bin:$PATH" "$setup_probe/setup.sh" 2>&1)" \
			|| ! printf '%s\n' "$setup_output" | grep -Fq 'simulated bootstrap warning' \
			|| ! printf '%s\n' "$setup_output" | grep -Fq 'simulated hook warning' \
			|| ! printf '%s\n' "$setup_output" | grep -Fq 'Setup flow finished; review any warnings above.' \
			|| printf '%s\n' "$setup_output" | grep -Fq 'Full validation needs Python' \
			|| [ -e "$gdlint_marker" ]; then
			check_fail "setup must report optional warnings without claiming unconditional success or probing gdlint"
			tool_contract_fail=1
		fi

		cat > "$setup_probe/tools/scaffold.sh" <<'EOF'
#!/bin/sh
echo "simulated scaffold failure" >&2
exit 23
EOF
		chmod +x "$setup_probe/tools/scaffold.sh"
		setup_status=0
		if setup_failure_output="$(GDLINT_MARKER="$gdlint_marker" PATH="$setup_mock_bin:$PATH" "$setup_probe/setup.sh" 2>&1)"; then
			setup_status=0
		else
			setup_status=$?
		fi
		if [ "$setup_status" -ne 23 ] \
			|| ! printf '%s\n' "$setup_failure_output" | grep -Fq 'Setup incomplete. Fix the metadata error above and run again.'; then
			check_fail "setup must preserve scaffold failure status"
			tool_contract_fail=1
		fi
	fi
fi

if ! rm -rf "$TOOL_CONTRACT_TMP_DIR"; then
	check_fail "could not clean the tool-contract temp directory"
	tool_contract_fail=1
fi
trap - EXIT
TOOL_CONTRACT_TMP_DIR=""

if [ "$tool_contract_fail" -ne 0 ]; then
	fail_stage "$STAGE_NAME"
else
	check_pass "critical tool safety contracts hold"
fi
}
