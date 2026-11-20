#!/usr/bin/env bash
# "translation coverage" validation stage. Sourced by tools/validate.sh,
# never executed directly. Defines check_translation_coverage; see tools/README.md.
check_translation_coverage() {
# Translation coverage checks source defaults, literal tr() calls, the .pot
# file, and every locale catalog against each other.
pot_fail=0
# tests/, .agents/, and tools/ stay out of every scan below: suites and
# checker diagnostics carry no shipped game copy.
# Keep @export String defaults on one line so the extractor can check them.
split_defaults="$(grep -rn -E "@export[^=]*var[[:space:]]+[A-Za-z_0-9]+[[:space:]]*:[[:space:]]*String[[:space:]]*=[^\"']*$" "$ROOT/ui" "$ROOT/scenes" "$ROOT/game" "$ROOT/audio" || true)"
while IFS= read -r split_default; do
	[ -n "$split_default" ] || continue
	check_fail "an @export String default spans lines; keep it on one line: $split_default"
	pot_fail=1
done <<< "$split_defaults"
if translation_tr_literals="$(find "$ROOT/ui" "$ROOT/scenes" "$ROOT/game" "$ROOT/audio" -type f -name '*.gd' -exec awk '
	function token(value, kind) {
		if (token_state == 0) {
			if (kind == "identifier" && value == "tr")
				token_state = 1
		} else if (token_state == 1) {
			if (kind == "punctuation" && value == "(")
				token_state = 2
			else if (kind == "identifier" && value == "tr")
				token_state = 1
			else
				token_state = 0
		} else {
			if (kind == "string")
				print value
			token_state = 0
		}
	}
	function decode_string(raw, output, i, character, escaped) {
		output = ""
		for (i = 1; i <= length(raw); i++) {
			character = substr(raw, i, 1)
			if (character != "\\") {
				output = output character
				continue
			}
			if (i == length(raw)) {
				output = output "\\"
				continue
			}
			escaped = substr(raw, ++i, 1)
			if (escaped == "n")
				output = output "\n"
			else if (escaped == "t")
				output = output "\t"
			else if (escaped == "r")
				output = output "\r"
			else if (escaped == "b")
				output = output sprintf("%c", 8)
			else if (escaped == "f")
				output = output sprintf("%c", 12)
			else if (escaped == "v")
				output = output sprintf("%c", 11)
			else if (escaped == "a")
				output = output sprintf("%c", 7)
			else if (escaped == "u" || escaped == "U") {
				printf "%s:%d: Unicode escapes in tr() literals are unsupported by this extractor\n", FILENAME, string_line > "/dev/stderr"
				extraction_failed = 1
				output = output "\\" escaped
			} else
				output = output escaped
		}
		return output
	}
	function encode_po(value, output, i, character) {
		output = ""
		for (i = 1; i <= length(value); i++) {
			character = substr(value, i, 1)
			if (character == "\\")
				output = output "\\\\"
			else if (character == "\"")
				output = output "\\\""
			else if (character == "\n")
				output = output "\\n"
			else if (character == "\t")
				output = output "\\t"
			else if (character == "\r")
				output = output "\\r"
			else
				output = output character
		}
		return output
	}
	function finish_string() {
		if (string_for_tr)
			token(encode_po(decode_string(string_value)), "string")
		else
			token("", "string")
		string_value = ""
		string_for_tr = 0
		in_string = 0
		string_triple = 0
	}
	FNR == 1 {
		token_state = 0
		in_string = 0
		string_value = ""
		string_for_tr = 0
		string_triple = 0
	}
	{
		line = $0
		for (i = 1; i <= length(line);) {
			character = substr(line, i, 1)
			if (in_string) {
				if (string_triple && substr(line, i, 3) == (string_quote string_quote string_quote)) {
					i += 3
					finish_string()
				} else if (!string_triple && character == string_quote) {
					i++
					finish_string()
				} else if (character == "\\") {
					if (i == length(line)) {
						string_value = string_value "\\"
						i++
					} else {
						string_value = string_value character substr(line, i + 1, 1)
						i += 2
					}
				} else {
					string_value = string_value character
					i++
				}
				continue
			}
			if (character == "#")
				break
			if (character ~ /[[:space:]]/) {
				i++
				continue
			}
			if (character == "\"" || character == "\047") {
				string_quote = character
				string_triple = substr(line, i, 3) == (character character character)
				i += string_triple ? 3 : 1
				string_value = ""
				string_line = FNR
				string_for_tr = token_state == 2
				in_string = 1
				continue
			}
			if (character ~ /[[:alpha:]_]/) {
				start = i
				while (i <= length(line) && substr(line, i, 1) ~ /[[:alnum:]_]/)
					i++
				token(substr(line, start, i - start), "identifier")
				continue
			}
			token(character, "punctuation")
			i++
		}
		if (in_string && string_triple)
			string_value = string_value "\n"
		else if (in_string) {
			printf "%s:%d: unterminated string in source scan\n", FILENAME, string_line > "/dev/stderr"
			extraction_failed = 1
			in_string = 0
			token_state = 0
		}
	}
	END {
		if (in_string) {
			printf "%s:%d: unterminated string in source scan\n", FILENAME, string_line > "/dev/stderr"
			extraction_failed = 1
		}
		if (extraction_failed)
			exit 1
	}
' {} +)"; then
	:
else
	check_fail "could not extract literal tr() strings from game sources"
	pot_fail=1
	translation_tr_literals=""
fi
while IFS= read -r pot_line; do
	if ! grep -rq -F -- "$pot_line" "$ROOT/ui" "$ROOT/scenes" "$ROOT/game" "$ROOT/audio" \
		&& ! printf '%s\n' "$translation_tr_literals" | grep -Fqx -- "$pot_line"; then
		check_fail "game sources miss a pot entry: $pot_line"
		pot_fail=1
	fi
done < <(sed -n 's/^msgid "\(.*\)"$/\1/p' "$ROOT/i18n/game.pot" | grep -v '^$' || true)
while IFS= read -r default_line; do
	if ! grep -rq -F -- "$default_line" "$ROOT/i18n/game.pot"; then
		check_fail "game.pot misses an @export default: $default_line"
		pot_fail=1
	fi
done < <({ grep -rho -E '@export[^=]*var[[:space:]]+[A-Za-z_0-9]+[[:space:]]*:[[:space:]]*String[[:space:]]*=[[:space:]]*"[^"]*"' "$ROOT/ui" "$ROOT/scenes" "$ROOT/game" "$ROOT/audio" | sed -E 's/.*=[[:space:]]*"(.*)"/\1/'; grep -rho -E "@export[^=]*var[[:space:]]+[A-Za-z_0-9]+[[:space:]]*:[[:space:]]*String[[:space:]]*=[[:space:]]*'[^']*'" "$ROOT/ui" "$ROOT/scenes" "$ROOT/game" "$ROOT/audio" | sed -E "s/.*=[[:space:]]*'(.*)'/\1/"; } || true)
# Reject String exports the extractor cannot parse; StringName and packed
# arrays are not translatable copy.
while IFS= read -r skipped_export; do
	check_fail "translation coverage cannot parse this @export String default: $skipped_export"
	pot_fail=1
done < <(grep -rn -E '@export.*:[[:space:]]*String[[:space:]]*=' "$ROOT/ui" "$ROOT/scenes" "$ROOT/game" "$ROOT/audio" | grep -v -E "@export[^=]*var[[:space:]]+[A-Za-z_0-9]+[[:space:]]*:[[:space:]]*String[[:space:]]*=[[:space:]]*['\"]" || true)
while IFS= read -r translation_literal; do
	[ -n "$translation_literal" ] || continue
	if ! grep -q -F -x -- "msgid \"$translation_literal\"" "$ROOT/i18n/game.pot"; then
		check_fail "game.pot misses a literal tr() string: $translation_literal"
		pot_fail=1
	fi
done <<< "$translation_tr_literals"
locale_table="$(sed -n '/LOCALES := {/,/^[[:space:]]*}/p' "$ROOT/game/locale_loader.gd" || true)"
if [ -z "$locale_table" ]; then
	check_fail "LOCALES table not found in game/locale_loader.gd; update the translation coverage extraction"
	pot_fail=1
fi
while IFS= read -r catalog_path; do
	if [ ! -f "$ROOT/$catalog_path" ]; then
		check_fail "LOCALES names a missing catalog: $catalog_path"
		pot_fail=1
	fi
done < <(printf '%s\n' "$locale_table" | grep -o -E 'res://[^"]*' | sed 's|^res://||' || true)
while IFS= read -r catalog_file; do
	while IFS= read -r pot_msgid; do
		if ! grep -q -F -- "msgid \"$pot_msgid\"" "$catalog_file"; then
			check_fail "${catalog_file#$ROOT/} misses a pot entry: $pot_msgid"
			pot_fail=1
		fi
	done < <(sed -n 's/^msgid "\(.*\)"$/\1/p' "$ROOT/i18n/game.pot" | grep -v '^$' || true)
done < <(find "$ROOT/i18n" -name 'game_*.po' -type f | sort || true)
if [ "$pot_fail" -ne 0 ]; then
	fail_stage "$STAGE_NAME"
else
	check_pass "pot and source strings agree"
	check_pass "locale catalogs exist"
	check_pass "catalogs carry every pot entry"
fi

}
