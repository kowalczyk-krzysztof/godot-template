#!/usr/bin/env bash
# Shared colors and setup output helpers. Source this file:
#   . "$ROOT/tools/lib_color.sh"
# Enable colors when either output stream is a terminal, unless NO_COLOR is set.
if { [ -t 1 ] || [ -t 2 ]; } 2>/dev/null && [ -z "${NO_COLOR:-}" ]; then
	color_green=$'\033[32m'
	color_red=$'\033[1;31m'
	color_cyan=$'\033[36m'
	color_bold=$'\033[1m'
	color_dim=$'\033[2m'
	color_reset=$'\033[0m'
else
	color_green=''
	color_red=''
	color_cyan=''
	color_bold=''
	color_dim=''
	color_reset=''
fi
# Color only the verdict; keep the message plain.
print_success() {
	printf '%s\n' "${color_green}Success${color_reset} $1"
}
print_error() {
	printf '%s\n' "${color_red}Error${color_reset} $1" >&2
}
# The setup rail uses ◆ for the current step and ◇ for completed steps.
# GODOT_RAIL_DEPTH lets child scripts continue the same rail.
rail_open() {
	local depth="${GODOT_RAIL_DEPTH:-0}"
	if [ "$depth" -eq 0 ]; then
		printf '%s\n' "${color_bold}┌  $1${color_reset}"
	fi
	export GODOT_RAIL_DEPTH=$((depth + 1))
}
rail_gap() {
	printf '│\n'
}
rail_step() {
	printf '%s\n' "${color_cyan}◆  $1${color_reset}"
}
rail_done() {
	printf '%s\n' "${color_green}◇  $1${color_reset}"
}
rail_close() {
	local depth="${GODOT_RAIL_DEPTH:-1}"
	depth=$((depth - 1))
	if [ "$depth" -lt 0 ]; then
		depth=0
	fi
	export GODOT_RAIL_DEPTH="$depth"
	if [ "$depth" -eq 0 ]; then
		printf '%s\n' "${color_bold}└  $1${color_reset}"
	fi
}
