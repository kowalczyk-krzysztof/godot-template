#!/usr/bin/env bash
# Replace a token literally with POSIX awk. Source this file:
#   . "$ROOT/tools/lib_fill.sh"
#   fill_token_in_file "<PROJECT_NAME>" "My Game" "$target_path"
# Token and value bypass regex processing, so they stay literal. The rewrite
# preserves files without a final newline.
validate_token_value() {
	local token_value="$1"
	local caller="${2:-fill}"
	if [[ "$token_value" == *$'\n'* ]] || printf '%s' "$token_value" | LC_ALL=C grep -q '[[:cntrl:]]'; then
		echo "$caller: values must not contain newlines or control characters" >&2
		return 1
	fi
}

# Escape values written into quoted Godot config fields.
godot_config_string_value() {
	printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

fill_token_in_file() {
	(
	local token_name="$1"
	local token_value="$2"
	local target_path="$3"
	local value_format="${4:-literal}"
	if [ -z "$token_name" ]; then
		echo "fill: refusing empty token for $target_path" >&2
		return 1
	fi
	if ! validate_token_value "$token_value"; then
		return 1
	fi
	case "$value_format" in
		literal) ;;
		godot_config_string)
			if ! token_value="$(godot_config_string_value "$token_value")"; then
				echo "fill: could not escape a Godot config value for $target_path" >&2
				return 1
			fi
			;;
		*)
			echo "fill: unknown value format '$value_format' for $target_path" >&2
			return 1
			;;
	esac
	# When the file lacks a trailing newline, chop the added byte back
	# off with dd so the rewrite stays byte-identical apart from the
	# replacement.
	local needs_chop=0
	if [ -n "$(tail -c 1 "$target_path")" ]; then
		needs_chop=1
	fi
	local fill_tmp="$target_path.tmp"
	# A signal between the .tmp write and the move must not litter. EXIT
	# (not INT/TERM) so this never clobbers the caller's own signal traps;
	# released below on every path out of this function.
	trap 'rm -f "$fill_tmp"' EXIT
	TOKEN_NAME="$token_name" TOKEN_VALUE="$token_value" awk '
		{
			line = $0
			out = ""
			while ((found = index(line, ENVIRON["TOKEN_NAME"])) > 0) {
				out = out substr(line, 1, found - 1) ENVIRON["TOKEN_VALUE"]
				line = substr(line, found + length(ENVIRON["TOKEN_NAME"]))
			}
			print out line
		}
	' "$target_path" > "$fill_tmp" && mv "$fill_tmp" "$target_path" || {
		trap - EXIT
		rm -f "$fill_tmp"
		echo "fill: failed to rewrite $target_path" >&2
		return 1
	}
	if [ "$needs_chop" -eq 1 ]; then
		local kept_bytes=$(( $(wc -c < "$target_path") - 1 ))
		dd bs=1 count="$kept_bytes" if="$target_path" of="$fill_tmp" 2>/dev/null \
			&& mv "$fill_tmp" "$target_path" || {
			trap - EXIT
			rm -f "$fill_tmp"
			echo "fill: failed to rewrite $target_path" >&2
			return 1
		}
	fi
	trap - EXIT
	)
}

fill_token_in_target() {
	local token_name="$1"
	local token_value="$2"
	local relative_path="$3"
	local target_path="$4"
	local value_format=literal
	case "$relative_path" in
		project.godot|export_presets.cfg) value_format=godot_config_string ;;
	esac
	fill_token_in_file "$token_name" "$token_value" "$target_path" "$value_format"
}
