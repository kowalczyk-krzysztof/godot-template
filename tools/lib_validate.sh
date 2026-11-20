#!/usr/bin/env bash
# Shared stage selection and validation output. Sourced by tools/validate.sh.
# Enable colors when either output stream is a terminal, unless NO_COLOR is set.
if { [ -t 1 ] || [ -t 2 ]; } 2>/dev/null && [ -z "${NO_COLOR:-}" ]; then
	color_red=$'\033[1;31m'
	color_green=$'\033[32m'
	color_yellow=$'\033[1;93m'
	color_stage=$'\033[1;36m'
	color_reset=$'\033[0m'
else
	color_red=''
	color_green=''
	color_yellow=''
	color_stage=''
	color_reset=''
fi
# Stage labels use file stems, except "third-party links" keeps its hyphen.
stage_label() {
	case "$1" in
		third_party_links) printf 'third-party links' ;;
		*) printf '%s' "$1" | tr '_' ' ' ;;
	esac
}
# should_run reports whether a named validation stage runs under --stage.
# With no filter, every stage runs.
should_run() {
	if [ -z "$STAGE_FILTER" ]; then
		return 0
	fi
	case ",$STAGE_FILTER," in
		*",$1,"*) return 0 ;;
	esac
	# Engine-dependent stages must always verify the pin first, even when
	# --stage selected only the dependent check.
	if [ "$1" = "godot version" ]; then
		case ",$STAGE_FILTER," in
			*",import,"*|*",tests,"*|*",script warnings,"*|*",steam structure,"*)
				return 0
				;;
		esac
	fi
	return 1
}
stage() {
	if ! should_run "$1"; then
		echo "-- skip $1 (--stage filter)"
		return 1
	fi
	stage_first="$(printf '%s' "$1" | cut -c1 | tr '[:lower:]' '[:upper:]')"
	stage_rest="$(printf '%s' "$1" | cut -c2-)"
	printf '\n%s\n' "${color_stage}[ ${stage_first}${stage_rest} ]${color_reset}"
	return 0
}
# One verdict shape for every status line: the verdict word carries the
# color, the message stays plain.
check_pass() { echo "${color_green}PASS${color_reset} $1"; }
check_warn() { echo "${color_yellow}WARNING${color_reset} $1"; }
check_fail() { echo "${color_red}FAIL${color_reset} $1" >&2; }
fail_stage() { check_fail "$1"; failures=$((failures + 1)); }
