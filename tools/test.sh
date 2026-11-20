#!/usr/bin/env bash
# Run each GdUnit4 suite in its own Godot process.
# Usage: tools/test.sh [--suite <Name>] [--dir <path>] [--help]
# Discovery includes subdirectories. --suite selects one file by stem;
# --dir sets the discovery root (default: tests/).
# Reports go to res://reports/. Runs use the pinned Godot binary and a
# temporary HOME; failures return a nonzero exit code.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SUITE=""
SUITE_DIR="tests"
SUITE_DIR_EXPLICIT=0
while [ "$#" -gt 0 ]; do
	case "$1" in
		--suite)
			if [ "$#" -lt 2 ] || [ -z "$2" ]; then
				echo "test: --suite needs a name" >&2
				exit 1
			fi
			SUITE="$2"
			shift 2
			;;
		--suite=*)
			SUITE="${1#--suite=}"
			if [ -z "$SUITE" ]; then
				echo "test: --suite needs a name" >&2
				exit 1
			fi
			shift
			;;
		--dir)
			if [ "$#" -lt 2 ] || [ -z "$2" ]; then
				echo "test: --dir needs a path" >&2
				exit 1
			fi
			SUITE_DIR="$2"
			SUITE_DIR_EXPLICIT=1
			shift 2
			;;
		--dir=*)
			SUITE_DIR="${1#--dir=}"
			if [ -z "$SUITE_DIR" ]; then
				echo "test: --dir needs a path" >&2
				exit 1
			fi
			SUITE_DIR_EXPLICIT=1
			shift
			;;
		--help|-h)
			echo "Usage: tools/test.sh [--suite <Name>] [--dir <path>] [--help] (--flag=value works too)"
			echo "Runs each *Test.gd file as its own Godot process; --suite runs one strict file by stem."
			exit 0
			;;
		*)
			echo "test: unknown argument $1 (see tools/test.sh header)" >&2
			exit 1
			;;
	esac
done
. "$ROOT/tools/godot_bin.sh"
GODOT="$(godot_bin test)" || exit 1
GODOT_HOME="$(godot_temp_home)" || exit 1
godot_assert_pin "$GODOT" "$GODOT_HOME" test || exit 1
normalize_suite_dir() {
	# Maps --dir to an absolute in-project path; absolute out-of-root
	# dirs and .. escapes fail loudly instead of producing res:///tmp/...
	# paths no Godot process can resolve.
	dir_path="$1"
	case "$dir_path" in
		/*) ;;
		*) dir_path="$ROOT/$dir_path" ;;
	esac
	if [ -d "$dir_path" ]; then
		dir_path="$(cd "$dir_path" && pwd)"
	fi
	case "$dir_path" in
		"$ROOT" | "$ROOT"/*) printf '%s' "$dir_path" ;;
		*)
			echo "test: --dir must name a folder inside the project: $1" >&2
			return 1
			;;
	esac
}
resolve_suite() {
	suite_base="$(basename "$1" .gd)"
	if [ "$SUITE_DIR_EXPLICIT" -eq 1 ]; then
		suite_dir_path="$(normalize_suite_dir "$SUITE_DIR")" || return 1
	else
		suite_dir_path="$ROOT/tests"
	fi
	for candidate_name in "$suite_base.gd" "${suite_base}Test.gd"; do
		candidate_hits="$(find "$suite_dir_path" -name "$candidate_name" -type f | sort)"
		if [ -n "$candidate_hits" ]; then
			candidate_count="$(printf '%s\n' "$candidate_hits" | wc -l)"
			if [ "$candidate_count" -gt 1 ]; then
				echo "test: duplicate suite name '$candidate_name' under $suite_dir_path; running the first of $candidate_count:" >&2
				printf '%s\n' "$candidate_hits" >&2
			fi
			candidate_hit="$(printf '%s\n' "$candidate_hits" | head -n 1)"
			printf '%s' "${candidate_hit#"$ROOT"/}"
			return 0
		fi
	done
	return 1
}
run_gdunit() {
	local suite_status
	if command -v timeout >/dev/null 2>&1; then
		HOME="$GODOT_HOME" timeout -k 10 120 "$GODOT" --headless --path "$ROOT" -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a "res://$1" -c --ignoreHeadlessMode 2>&1
		suite_status=$?
	elif command -v gtimeout >/dev/null 2>&1; then
		HOME="$GODOT_HOME" gtimeout -k 10 120 "$GODOT" --headless --path "$ROOT" -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a "res://$1" -c --ignoreHeadlessMode 2>&1
		suite_status=$?
	else
		echo "test: timeout or gtimeout is required; install GNU coreutils if needed" >&2
		return 1
	fi
	if [ "$suite_status" -eq 124 ]; then
		echo "test: suite timed out after 120s: $1" >&2
	fi
	return "$suite_status"
}
strip_gdunit_banner() {
	# Remove known GdUnit4 boilerplate; keep unexpected output visible.
	# Include both spellings because the current tool uses a typo.
	sed \
		-e '/^--*$/d' \
		-e '/^GdUnit4 Comandline Tool$/d' \
		-e '/^GdUnit4 Commandline Tool$/d' \
		-e '/^Disabled fail fast!$/d' \
		-e $'/^Headless mode is ignored by option \'--ignoreHeadlessMode\'"$/d' \
		-e '/^Please note that tests that use UI interaction do not work correctly in headless mode\.$/d' \
		-e $'/^Godot \'InputEvents\' are not transported by the Godot engine in headless mode and therefore$/d' \
		-e '/^have no effect in the test!$/d' \
		-e '/^Installing GdUnit4 session system hooks\.$/d' \
		-e $'/^Session hook \'GdUnitHtmlTestReporter\' installed\.$/d' \
		-e $'/^Session hook \'GdUnitXMLTestReporter\' installed\.$/d' \
		-e '/^Run dispose test resources$/d' | cat -s
}
replay_output() {
	# Strip ANSI codes from piped output so CI logs stay readable.
	if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
		strip_gdunit_banner
	else
		sed $'s/\x1b\\[[0-9;?]*[A-Za-z]//g' | strip_gdunit_banner
	fi
}
# Validate --dir here so its error reaches the caller.
if [ "$SUITE_DIR_EXPLICIT" -eq 1 ]; then
	normalize_suite_dir "$SUITE_DIR" >/dev/null || exit 1
fi
# Print the binary and checkout used for this test run.
env_pin="$(tr -d '[:space:]' < "$ROOT/.godot-version" 2>/dev/null || true)"
env_rev="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo nogit)"
env_root="$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null || echo nogit)"
echo "test: godot=$GODOT pin=${env_pin:-unknown} rev=$env_rev root=$env_root"
echo "test: GdUnit4 suites (-c, --ignoreHeadlessMode), one process per suite"
if [ ! -f "$ROOT/.godot/global_script_class_cache.cfg" ]; then
	echo "test: no import cache; run tools/validate.sh --stage import first (class_name changes need --import)" >&2
fi
if [ -n "$SUITE" ]; then
	suite_file="$(resolve_suite "$SUITE")" || {
		echo "test: no suite named $SUITE" >&2
		exit 1
	}
	run_gdunit "$suite_file" | replay_output
	exit "${PIPESTATUS[0]}"
fi
suite_fail=0
suite_glob_dir="$(normalize_suite_dir "$SUITE_DIR")" || exit 1
suite_list="$(find "$suite_glob_dir" -name '*Test.gd' -type f | sort)"
if [ -z "$suite_list" ]; then
	echo "test: no suites matched in $SUITE_DIR (nothing ran)" >&2
	exit 1
fi
while IFS= read -r suite_path; do
	suite_rel="${suite_path#"$ROOT"/}"
	run_gdunit "$suite_rel" | replay_output
	if [ "${PIPESTATUS[0]}" -ne 0 ]; then
		suite_fail=1
	fi
done < <(printf '%s\n' "$suite_list")
exit "$suite_fail"
