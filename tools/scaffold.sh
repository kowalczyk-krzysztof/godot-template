#!/usr/bin/env bash
# Prompt people to fill project metadata.
# Usage: tools/scaffold.sh (run from the project root; safe to re-run).
# Prompts only for values that are still tokens. Empty input skips a value.
# Non-terminal runs exit successfully; missing carriers or invalid arguments
# report an error.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export LC_ALL=C

# Shared carrier and token lists are in lib_targets.sh and lib_tokens.sh.
. "$ROOT/tools/lib_targets.sh"
. "$ROOT/tools/lib_tokens.sh"

token_remaining() {
	local token_name="$1"
	local relative_path
	local target_path
	for relative_path in "${TARGET_FILES[@]}"; do
		target_path="$ROOT/$relative_path"
		if [ -f "$target_path" ] && grep -q -F -- "$token_name" "$target_path"; then
			return 0
		fi
	done
	return 1
}

. "$ROOT/tools/lib_fill.sh"
. "$ROOT/tools/lib_color.sh"

fill_token() {
	local token_name="$1"
	local token_value="$2"
	local relative_path
	local target_path
	if ! validate_token_value "$token_value" "scaffold"; then
		return 1
	fi
	if ! validate_target_files "scaffold" "$ROOT"; then
		return 1
	fi
	for relative_path in "${TARGET_FILES[@]}"; do
		target_path="$ROOT/$relative_path"
		fill_token_in_target "$token_name" "$token_value" "$relative_path" "$target_path" || return 1
	done
}

# Redraw codes only reach a terminal; pipes and logs get plain lines
# with no cursor movement.
if [ -t 1 ]; then
	tty_out=1
else
	tty_out=0
fi

term_clear_line() {
	if [ "$tty_out" -eq 1 ]; then
		printf '\r\033[K'
	fi
}
term_show_cursor() {
	if [ "$tty_out" -eq 1 ]; then
		printf '\033[?25h'
	fi
}
term_left() {
	if [ "$tty_out" -eq 1 ]; then
		printf '\033[%dD' "$1"
	fi
}

# Direct value entry with a dim placeholder: the caret sits on the
# placeholder's first character until the first keystroke replaces it,
# Enter submits, empty Enter skips.
# Backspace erases one UTF-8 char (trailing continuation bytes go with
# it); arrow keys are swallowed. Sets FIELD_VALUE; returns 0 on submit,
# 2 on EOF. Without a terminal on stdout, falls back to a plain prompt
# so pipes stay clean.
field_value=""
read_field_value() {
	local field_label="$1"
	local placeholder="$2"
	local input_char last_byte rest_of_sequence
	field_value=""
	if [ "$tty_out" -eq 0 ]; then
		printf '│  %s [%s]: ' "$field_label" "$placeholder"
		if ! IFS= read -r field_value; then
			printf '\n'
			return 2
		fi
		return 0
	fi
	printf '│  %s%s%s' "$color_dim" "$placeholder" "$color_reset"
	# Park the caret on the first placeholder character instead of after
	# it. Placeholders are ASCII, so character count equals columns.
	if [ "${#placeholder}" -gt 0 ]; then
		term_left "${#placeholder}"
	fi
	while IFS= read -rsn1 input_char; do
		case "$input_char" in
			"")
				term_clear_line
				return 0 ;;
			$'\004')
				printf '\n'
				return 2 ;;
			$'\177'|$'\b')
				if [ -n "$field_value" ]; then
					last_byte="${field_value: -1}"
					field_value="${field_value%?}"
					if [[ "$last_byte" == [$'\200'-$'\277'] ]]; then
						while [[ "$field_value" == *[$'\200'-$'\277'] ]]; do
							field_value="${field_value%?}"
						done
						field_value="${field_value%?}"
					fi
					term_clear_line
					printf '│  %s' "$field_value"
				fi ;;
			$'\033')
				IFS= read -rsn2 -t 1 rest_of_sequence || true ;;
			[$'\001'-$'\010'$'\013'$'\014'$'\016'-$'\037'])
				: ;; # ignore other control bytes
			*)
				if [ -z "$field_value" ]; then
					term_clear_line
					printf '│  '
				fi
				field_value="${field_value}${input_char}"
				printf '%s' "$input_char" ;;
		esac
	done
	printf '\n'
	return 2
}

FIELD_LABELS=("Project name" "Bundle ID" "Author name" "Author email" "Year")
FIELD_PLACEHOLDERS=("Demo Game" "com.example.demo" "A U Thor" "a@example.com" "$(date +%Y)")
# Arity guard: a token without label and placeholder is a template bug,
# so fail loudly (setup.sh survives via || true).
if [ "${#TOKEN_NAMES[@]}" -ne "${#FIELD_LABELS[@]}" ] || [ "${#TOKEN_NAMES[@]}" -ne "${#FIELD_PLACEHOLDERS[@]}" ]; then
	echo "scaffold: token lists disagree; fix tools/lib_tokens.sh" >&2
	exit 1
fi
FIELDS="$(for field_index in "${!TOKEN_NAMES[@]}"; do printf '%s:%s:%s\n' "${TOKEN_NAMES[$field_index]}" "${FIELD_LABELS[$field_index]}" "${FIELD_PLACEHOLDERS[$field_index]}"; done)"

remaining_count=0
while IFS= read -r field_row; do
	field_token="${field_row%%:*}"
	if token_remaining "$field_token"; then
		remaining_count=$((remaining_count + 1))
	fi
done <<<"$FIELDS"
if [ "$remaining_count" -eq 0 ]; then
	echo "Project metadata is set already."
	exit 0
fi
if ! validate_target_files "scaffold" "$ROOT"; then
	exit 1
fi
rail_open "project metadata"

if [ ! -t 0 ]; then
	echo "scaffold: not interactive; run tools/scaffold.sh in a terminal to set project metadata."
	rail_close "project metadata left as-is"
	exit 0
fi

# The trap restores the cursor if an interrupt lands mid-prompt.
trap 'term_show_cursor; exit 130' INT TERM
# The field list arrives on fd 3 so the prompts below can keep reading
# answers from stdin; sharing one descriptor would eat the list.
while IFS= read -r field_row <&3; do
	field_token="${field_row%%:*}"
	field_rest="${field_row#*:}"
	field_label="${field_rest%%:*}"
	field_placeholder="${field_rest#*:}"
	if ! token_remaining "$field_token"; then
		continue
	fi
	rail_gap
	rail_step "$field_label:"
	if read_field_value "$field_label" "$field_placeholder"; then
		if [ -z "$field_value" ]; then
			rail_done "(skipped)"
			continue
		fi
		case "$field_value" in
			*\{*|\}*)
				rail_done "(skipped)"
				echo "scaffold: skipped $field_label (values must not contain { or })"
				continue
				;;
		esac
		if fill_token "$field_token" "$field_value"; then
			rail_done "$field_value"
		else
			echo "scaffold: could not set $field_label; leaving the token." >&2
		fi
	else
		continue
	fi
done 3<<<"$FIELDS"
trap - INT TERM

# A skipped run exits 0 like a completed one (see header), so name what is
# left instead of printing a bare Done.
remaining_tokens=""
while IFS= read -r field_row; do
	field_token="${field_row%%:*}"
	if token_remaining "$field_token"; then
		if [ -n "$remaining_tokens" ]; then
			remaining_tokens="$remaining_tokens, $field_token"
		else
			remaining_tokens="$field_token"
		fi
	fi
done <<<"$FIELDS"
if [ -n "$remaining_tokens" ]; then
	metadata_summary="Done; still tokens: $remaining_tokens."
else
	metadata_summary="Done; all project tokens filled."
fi
if [ "${GODOT_RAIL_DEPTH:-0}" -gt 1 ]; then
	rail_done "$metadata_summary"
fi
rail_close "$metadata_summary"
exit 0
