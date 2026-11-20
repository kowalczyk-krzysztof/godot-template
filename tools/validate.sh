#!/usr/bin/env bash
# Run every validation stage by default.
# Add each stage to STAGES; every stage has a matching file under
# tools/validate_stages/.
# Usage: tools/validate.sh [--stage <name>]... [--suite <name>] [--dir <path>]
#   [--list] [--help]
# --stage explicitly selects stages for focused local checks.
# --suite/--dir forward to tools/test.sh when the tests stage runs.
# GODOT_BIN overrides the bootstrap-recorded binary (see tools/godot_bin.sh).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export LC_ALL=C
cd "$ROOT"
# Stage order. Each stem names its stage file and check function.
STAGES=(
	godot_version
	project_sections
	import
	tests
	test_resets
	placeholders
	export_presets
	export_structure
	steam_structure
	skill_index
	skill_refs
	agent_map
	export_typing
	node_lookup
	literal_ownership
	theme_ownership
	translation_coverage
	doc_links
	third_party_links
	container_typing
	tool_contracts
	lint
	script_warnings
)
STAGE_FILTER=""
TEST_ARGS=()
GODOT_PIN_VALID=0
# Source helpers before parsing so --help works without Godot.
failures=0
. "$ROOT/tools/lib_validate.sh"
print_stage_list() {
	echo "Validation stages:"
	for help_stem in "${STAGES[@]}"; do
		printf '  %s\n' "$(stage_label "$help_stem")"
	done
}
while [ "$#" -gt 0 ]; do
	case "$1" in
		--stage)
			if [ "$#" -lt 2 ] || [ -z "$2" ]; then
				echo "--stage needs a name" >&2; exit 1
			fi
			if [ -z "$STAGE_FILTER" ]; then
				STAGE_FILTER="$2"
			else
				STAGE_FILTER="$STAGE_FILTER,$2"
			fi
			shift 2
			;;
		--suite|--dir)
			if [ "$#" -lt 2 ] || [ -z "$2" ]; then
				echo "$1 needs a value" >&2; exit 1
			fi
			TEST_ARGS+=("$1" "$2")
			shift 2
			;;
		--help|-h)
			echo "Usage: tools/validate.sh [--stage <name>]... [--suite <name>] [--dir <path>] [--list] [--help]"
			echo "  Runs all validation stages by default."
			echo "  --stage runs only the named stage(s); repeat it to select more."
			echo "  --suite/--dir forward to tools/test.sh when the tests stage runs."
			echo "  GODOT_BIN overrides the bootstrap-recorded binary (see tools/godot_bin.sh)."
			print_stage_list
			exit 0
			;;
		--list)
			print_stage_list
			exit 0
			;;
		*) echo "unknown argument $1" >&2; exit 1 ;;
	esac
done
# Reject unknown stage names instead of silently skipping validation.
if [ -n "$STAGE_FILTER" ]; then
	known_stages=""
	for stage_stem in "${STAGES[@]}"; do
		known_stages="$known_stages$(stage_label "$stage_stem")
"
	done
	remaining_stages="$STAGE_FILTER,"
	while [ -n "$remaining_stages" ]; do
		wanted_stage="${remaining_stages%%,*}"
		remaining_stages="${remaining_stages#*,}"
		if [ -z "$wanted_stage" ]; then
			continue
		fi
		stage_known=0
		while IFS= read -r known_stage; do
			if [ "$wanted_stage" = "$known_stage" ]; then
				stage_known=1
				break
			fi
		done <<<"$known_stages"
		if [ "$stage_known" -eq 0 ]; then
			echo "unknown stage '$wanted_stage' (stage names match tools/validate.sh exactly)" >&2
			exit 1
		fi
	done
fi
. "$ROOT/tools/godot_bin.sh"
# Resolve Godot only when a requested stage needs it.
godot_stages=",$(stage_label godot_version),$(stage_label import),$(stage_label tests),$(stage_label script_warnings),$(stage_label steam_structure),"
want_godot=1
if [ -n "$STAGE_FILTER" ]; then
	want_godot=0
	filter_rest="$STAGE_FILTER,"
	while [ -n "$filter_rest" ]; do
		filter_want="${filter_rest%%,*}"
		filter_rest="${filter_rest#*,}"
		case "$godot_stages" in
			*",$filter_want,"*) want_godot=1 ;;
		esac
	done
fi
if [ "$want_godot" -eq 1 ]; then
	GODOT="$(godot_bin check)" || exit 1
	export GODOT_BIN="$GODOT"
	GODOT_HOME="$(godot_temp_home)" || exit 1
else
	GODOT="none"
	GODOT_HOME=""
fi
# Environment label: AGENTS.md Verification requires naming the binary and
# checkout a result ran on, so print it once for copy-paste evidence. Git
# reads degrade to nogit outside a checkout; they never fail the run.
env_pin="$(tr -d '[:space:]' < "$ROOT/.godot-version" 2>/dev/null || true)"
env_rev="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo nogit)"
env_root="$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null || echo nogit)"
echo "validate: godot=$GODOT pin=${env_pin:-unknown} rev=$env_rev root=$env_root"
# Each stage has its own file; STAGES sets run order.
validate_stage_dir="$ROOT/tools/validate_stages"
for validate_stage_file in "$validate_stage_dir"/*.sh; do
	if [ ! -e "$validate_stage_file" ]; then
		check_fail "no validation stages found in tools/validate_stages/"
		exit 1
	fi
	. "$validate_stage_file"
done
# Check that every stage stem has a matching file and function.
for stage_stem in "${STAGES[@]}"; do
	if [ ! -f "$validate_stage_dir/$stage_stem.sh" ]; then
		check_fail "STAGES names $stage_stem with no tools/validate_stages/$stage_stem.sh; add the file or drop the stem"
		exit 1
	fi
	if ! command -v "check_$stage_stem" >/dev/null 2>&1; then
		check_fail "tools/validate_stages/$stage_stem.sh defines no check_$stage_stem; add it or drop the stem"
		exit 1
	fi
done
for validate_helper in stage should_run check_pass check_warn check_fail fail_stage stage_label; do
	if ! command -v "$validate_helper" >/dev/null 2>&1; then
		check_fail "$validate_helper is missing; tools/lib_validate.sh did not source correctly"
		exit 1
	fi
done
for validate_stage_file in "$validate_stage_dir"/*.sh; do
	stage_file_stem="$(basename "$validate_stage_file" .sh)"
	stage_listed=0
	for stage_stem in "${STAGES[@]}"; do
		if [ "$stage_file_stem" = "$stage_stem" ]; then
			stage_listed=1
			break
		fi
	done
	if [ "$stage_listed" -eq 0 ]; then
		check_fail "tools/validate_stages/$stage_file_stem.sh has no STAGES entry and never runs; add its stem to tools/validate.sh"
		exit 1
	fi
	defined_checks="$(grep -e '^check_[a-z_][a-z_]* *(' "$validate_stage_file" | grep -o -e '^check_[a-z_][a-z_]*' || true)"
	if [ "$defined_checks" != "check_$stage_file_stem" ]; then
		check_fail "tools/validate_stages/$stage_file_stem.sh must define check_$stage_file_stem and nothing else; keep one check_<stem> per file"
		exit 1
	fi
done

for stage_stem in "${STAGES[@]}"; do
	STAGE_NAME="$(stage_label "$stage_stem")"
	if stage "$STAGE_NAME"; then
		"check_$stage_stem"
	fi
done

if [ "$failures" -ne 0 ]; then
	check_fail "failures present ($failures stage(s))"
	printf '\n%s\n' "${color_stage}RESULT:${color_reset} ${color_red}FAIL${color_reset}"
	exit 1
fi
printf '\n%s\n' "${color_stage}RESULT:${color_reset} ${color_green}PASS${color_reset}"
