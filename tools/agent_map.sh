#!/usr/bin/env bash
# Registry-backed skill and area lookup. The registry uses tab-separated records.
# Usage: tools/agent_map.sh <keyword> | --skill <keyword> | --list
#        tools/agent_map.sh --format json | --sync | --check-generated
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REGISTRY="$ROOT/.agents/skills/registry.tsv"
export LC_ALL=C
TEMP_FILE=""

cleanup_temp() {
	if [ -n "$TEMP_FILE" ]; then
		rm -f -- "$TEMP_FILE"
	fi
}
trap cleanup_temp EXIT

usage() {
	echo "usage: tools/agent_map.sh <keyword>" >&2
	echo "       tools/agent_map.sh --skill <keyword>" >&2
	echo "       tools/agent_map.sh --list" >&2
	echo "       tools/agent_map.sh --format json | --sync | --check-generated" >&2
	return 1
}

registry_error() {
	echo "agent_map: $*" >&2
	exit 1
}

validate_registry_structure() {
	if [ ! -f "$REGISTRY" ]; then
		registry_error "missing .agents/skills/registry.tsv"
	fi
	awk -F '\t' '
		function invalid(message) {
			print "agent_map: registry line " NR ": " message > "/dev/stderr"
			errors = 1
		}
		/^#/ || NF == 0 { next }
		$1 == "category" {
			if (NF != 2 || $2 == "") invalid("invalid category record")
			else if (categories[$2]++) invalid("duplicate category " $2)
			else category_count++
			next
		}
		$1 == "skill" {
			if (NF != 5 || $2 !~ /^[a-z0-9]+(-[a-z0-9]+)*$/ || $3 == "" || $4 == "" || $5 == "") {
				invalid("skill needs name, category, summary, and description")
			} else if (skills[$2]++) {
				invalid("duplicate skill " $2)
			} else {
				skill_category[$2] = $3
				skill_count++
			}
			next
		}
		$1 == "route" {
			if (NF != 4 || $2 == "" || $3 == "" || $4 == "") {
				invalid("invalid route record")
			} else {
				routes++
				if ($3 != "-") routed_skills[$3] = 1
			}
			next
		}
		$1 == "hint" {
			if (NF != 2 || $2 == "" || hints++) invalid("invalid or duplicate hint record")
			next
		}
		$1 == "special_route" {
			if (NF != 4 || $2 == "" || $3 == "" || $4 == "") {
				invalid("invalid special route record")
			} else if (special_routes[$2]++) {
				invalid("duplicate special route " $2)
			}
			next
		}
		$1 == "special_alias" {
			if (NF != 3 || $2 == "" || $3 == "") invalid("invalid special alias record")
			else special_aliases[$2] = 1
			next
		}
		$1 == "special_file" {
			if (NF != 3 || $2 == "" || $3 == "") invalid("invalid special file record")
			else special_files[$2] = 1
			next
		}
		$1 == "area" {
			if (NF != 3 || $2 == "" || $3 == "") {
				invalid("area needs a name and suite")
			} else if (index($2, "|") || index($2, "`") || index($3, "|") || index($3, "`")) {
				invalid("area name or suite is unsafe for the generated Markdown table")
			} else if (areas[tolower($2)]++) {
				invalid("duplicate area " $2)
			} else {
				area_names[tolower($2)] = $2
				area_count++
			}
			next
		}
		$1 == "area_entry" {
			if (NF != 3 || $2 == "" || $3 == "" || index($3, "|") || index($3, "`")) {
				invalid("invalid area entry record")
			} else {
				area_key = tolower($2)
				area_entry_names[area_key] = $2
				area_entries[area_key]++
				if (index($3, "\r")) invalid("area paths cannot contain carriage returns")
			}
			next
		}
		$1 == "area_alias" {
			if (NF != 3 || $2 == "" || $3 == "") {
				invalid("invalid area alias record")
			} else {
				area_alias_names[tolower($2)] = $2
			}
			next
		}
		{
			invalid("unknown record type " $1)
		}
		END {
			if (!category_count || !skill_count || !routes || !area_count || hints != 1) {
				print "agent_map: registry is missing required records" > "/dev/stderr"
				errors = 1
			}
			for (skill in skill_category) {
				if (!categories[skill_category[skill]]) {
					print "agent_map: " skill " has an unknown category" > "/dev/stderr"
					errors = 1
				}
			}
			for (skill in routed_skills) {
				if (!skills[skill]) {
					print "agent_map: route points at unknown skill " skill > "/dev/stderr"
					errors = 1
				}
			}
			for (route in special_aliases) {
				if (!special_routes[route]) {
					print "agent_map: alias points at unknown special route " route > "/dev/stderr"
					errors = 1
				}
			}
			for (route in special_files) {
				if (!special_routes[route]) {
					print "agent_map: file points at unknown special route " route > "/dev/stderr"
					errors = 1
				}
			}
			for (area in area_names) {
				if (!area_entries[area]) {
					print "agent_map: area " area_names[area] " has no entries" > "/dev/stderr"
					errors = 1
				}
			}
			for (area in area_entry_names) {
				if (!(area in area_names)) {
					print "agent_map: entry points at unknown area " area_entry_names[area] > "/dev/stderr"
					errors = 1
				}
			}
			for (area in area_alias_names) {
				if (!(area in area_names)) {
					print "agent_map: alias points at unknown area " area_alias_names[area] > "/dev/stderr"
					errors = 1
				}
			}
			exit errors ? 1 : 0
		}
	' "$REGISTRY" || return 1

}

validate_skill_file() {
	local skill_name="$1"
	local skill_dir="$ROOT/.agents/skills/$skill_name"
	if [ ! -f "$skill_dir/SKILL.md" ]; then
		echo "agent_map: skill $skill_name lacks SKILL.md" >&2
		return 1
	fi
	if ! grep -q "^name: $skill_name\$" "$skill_dir/SKILL.md"; then
		echo "agent_map: $skill_name frontmatter name does not match its registry entry" >&2
		return 1
	fi
}

validate_skill_files() {
	local record skill_name rest skill_dir
	while IFS=$'\t' read -r record skill_name rest; do
		[ "$record" = "skill" ] || continue
		validate_skill_file "$skill_name" || return 1
	done < "$REGISTRY"
	for skill_dir in "$ROOT"/.agents/skills/*/; do
		[ -d "$skill_dir" ] || continue
		skill_name="$(basename "$skill_dir")"
		if ! awk -F '\t' -v wanted="$skill_name" '$1 == "skill" && $2 == wanted { found = 1 } END { exit !found }' "$REGISTRY"; then
			echo "agent_map: skill directory $skill_name is missing from the registry" >&2
			return 1
		fi
	done
}

validate_registry() {
	validate_registry_structure && validate_skill_files
}

normalize_keyword() {
	printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr ' _' '--'
}

read_hint() {
	awk -F '\t' '$1 == "hint" { print $2; exit }' "$REGISTRY"
}

no_skill_match() {
	echo "no skill match for '$1'; see AGENTS.md Skill router"
	echo "hint: $(read_hint); --list browses every skill" >&2
	exit 2
}

resolve_skill() {
	local normalized="$1"
	local record pattern skill note
	RESOLVED_SKILL=""
	while IFS=$'\t' read -r record pattern skill note; do
		[ "$record" = "route" ] || continue
		case "$normalized" in
			$pattern)
				if [ "$skill" = "-" ]; then
					RESOLVED_SKILL="__NO_MATCH__"
				else
					RESOLVED_SKILL="$skill"
				fi
				return 0
				;;
		esac
	done < "$REGISTRY"
	RESOLVED_SKILL="__NO_MATCH__"
}

resolve_special_route() {
	local normalized="$1"
	local record route_id pattern
	SPECIAL_ROUTE_ID=""
	while IFS=$'\t' read -r record route_id pattern; do
		[ "$record" = "special_alias" ] || continue
		case "$normalized" in
			$pattern)
				SPECIAL_ROUTE_ID="$route_id"
				return 0
				;;
		esac
	done < "$REGISTRY"
}

render_special_route() {
	local route_id="$1"
	awk -F '\t' -v wanted="$route_id" '
		$1 == "special_route" && $2 == wanted {
			print $3
			print "--- skill ---"
			print $4
			print "--- files ---"
		}
		$1 == "special_file" && $2 == wanted { print "- " $3 }
	' "$REGISTRY"
}

render_area_rows() {
	local keyword="${1:-}"
	awk -F '\t' -v keyword="$keyword" '
		function whole_word_match(value, target, folded_value, folded_target, position, relative, absolute, after_position, before, after) {
			if (target == "") return 0
			folded_value = tolower(value)
			folded_target = tolower(target)
			position = 1
			while ((relative = index(substr(folded_value, position), folded_target)) > 0) {
				absolute = position + relative - 1
				after_position = absolute + length(folded_target)
				before = (absolute > 1 ? substr(folded_value, absolute - 1, 1) : "")
				after = (after_position <= length(folded_value) ? substr(folded_value, after_position, 1) : "")
				if (before !~ /[A-Za-z0-9_]/ && after !~ /[A-Za-z0-9_]/) return 1
				position = absolute + 1
			}
			return 0
		}
		$1 == "area" {
			area_index = ++area_count
			area_name[area_index] = $2
			area_suite[$2] = $3
		}
		$1 == "area_entry" {
			entry_index = ++entry_count[$2]
			entry[$2, entry_index] = $3
		}
		$1 == "area_alias" {
			alias_index = ++alias_count[$2]
			alias[$2, alias_index] = $3
		}
		END {
			for (area_index = 1; area_index <= area_count; area_index++) {
				name = area_name[area_index]
				entries = ""
				for (entry_index = 1; entry_index <= entry_count[name]; entry_index++) {
					if (entry_index > 1) entries = entries ", "
					entries = entries entry[name, entry_index]
				}
				row = name " | " entries " | " area_suite[name]
				matched = (keyword == "")
				if (!matched) matched = whole_word_match(row, keyword)
				for (alias_index = 1; !matched && alias_index <= alias_count[name]; alias_index++) {
					matched = whole_word_match(alias[name, alias_index], keyword)
				}
				if (matched) print row
			}
		}
	' "$REGISTRY"
}

render_areas_json() {
	awk -F '\t' '
		function json_escape(value, result, char_index, character) {
			result = ""
			for (char_index = 1; char_index <= length(value); char_index++) {
				character = substr(value, char_index, 1)
				if (character == "\\") result = result "\\\\"
				else if (character == "\"") result = result "\\\""
				else if (character == "\t") result = result "\\t"
				else if (character == "\r") result = result "\\r"
				else result = result character
			}
			return result
		}
		$1 == "area" {
			area_index = ++area_count
			area_name[area_index] = $2
			area_suite[$2] = $3
		}
		$1 == "area_entry" {
			entry_index = ++entry_count[$2]
			entry[$2, entry_index] = $3
		}
		$1 == "area_alias" {
			alias_index = ++alias_count[$2]
			alias[$2, alias_index] = $3
		}
		END {
			print "{"
			print "  \"source\": \".agents/skills/registry.tsv\","
			print "  \"generated_by\": \"tools/agent_map.sh --format json\","
			print "  \"areas\": ["
			for (area_index = 1; area_index <= area_count; area_index++) {
				name = area_name[area_index]
				printf "    {\"area\": \"%s\", \"entries\": [", json_escape(name)
				for (entry_index = 1; entry_index <= entry_count[name]; entry_index++) {
					if (entry_index > 1) printf ", "
					printf "\"%s\"", json_escape(entry[name, entry_index])
				}
				printf "], \"suite\": \"%s\", \"aliases\": [", json_escape(area_suite[name])
				for (alias_index = 1; alias_index <= alias_count[name]; alias_index++) {
					if (alias_index > 1) printf ", "
					printf "\"%s\"", json_escape(alias[name, alias_index])
				}
				printf "]}"
				if (area_index < area_count) printf ","
				printf "\n"
			}
			print "  ]"
			print "}"
		}
	' "$REGISTRY"
}

render_catalog() {
	awk -F '\t' '
		function wrapped_summary(name, summary, prefix, line, count, words, word_index, word, has_word) {
			prefix = "- `" name "`: "
			line = prefix
			has_word = 0
			count = split(summary, words, / +/)
			for (word_index = 1; word_index <= count; word_index++) {
				word = words[word_index]
				if (word == "") continue
				if (has_word && length(line) + 1 + length(word) > 78) {
					print line
					line = "  " word
				} else {
					if (has_word) line = line " "
					line = line word
				}
				has_word = 1
			}
			print line
		}
		$1 == "category" {
			category_count++
			categories[category_count] = $2
		}
		$1 == "skill" {
			skill_count++
			skill_name[skill_count] = $2
			skill_category[$2] = $3
			skill_summary[$2] = $4
		}
		END {
			print "# Agent skills"
			print ""
			print "<!-- Generated from registry.tsv. Edit the registry, then run tools/agent_map.sh --sync. -->"
			print ""
			print "Project skills, auto-discovered by agent hosts from `.agents/skills/`."
			print "Each subdirectory holds one skill: a `SKILL.md` file, optionally with its own"
			print "`references/` or `scripts/`."
			print ""
			print "Use `tools/agent_map.sh <keyword>` to select the relevant skill for a task;"
			print "load that skill only instead of reading the full catalog of guides."
			for (category_index = 1; category_index <= category_count; category_index++) {
				category = categories[category_index]
				print ""
				print "## " category
				print ""
				for (skill_index = 1; skill_index <= skill_count; skill_index++) {
					name = skill_name[skill_index]
					if (skill_category[name] == category) {
						wrapped_summary(name, skill_summary[name])
					}
				}
			}
		}
	' "$REGISTRY"
}

get_skill_description() {
	local wanted="$1"
	SKILL_DESCRIPTION=""
	while IFS=$'\t' read -r record skill_name category summary description; do
		if [ "$record" = "skill" ] && [ "$skill_name" = "$wanted" ]; then
			SKILL_DESCRIPTION="$description"
			return 0
		fi
	done < "$REGISTRY"
	return 1
}

render_skill_frontmatter() {
	local skill_name="$1"
	get_skill_description "$skill_name" || return 1
	printf '%s\n' '---' "name: $skill_name" 'description: >'
	printf '%s\n' "$SKILL_DESCRIPTION" | fold -s -w 76 | sed -e 's/[[:space:]]*$//' -e 's/^/  /'
	printf '%s\n' '---'
}

render_skill_file() {
	local skill_name="$1"
	local skill_file="$ROOT/.agents/skills/$skill_name/SKILL.md"
	render_skill_frontmatter "$skill_name" || return 1
	awk '
		BEGIN { delimiters = 0 }
		delimiters < 2 && $0 == "---" { delimiters++; next }
		delimiters >= 2 { print }
		END { if (delimiters != 2) exit 1 }
	' "$skill_file"
}

render_architecture() {
	awk -F '\t' -v registry_path="$REGISTRY" \
		-v start_marker="<!-- BEGIN GENERATED AREA TABLE -->" \
		-v end_marker="<!-- END GENERATED AREA TABLE -->" '
		BEGIN {
			while ((getline line < registry_path) > 0) {
				split(line, field, "\t")
				if (field[1] == "area") {
					area_index = ++area_count
					area_name[area_index] = field[2]
					area_suite[field[2]] = field[3]
				} else if (field[1] == "area_entry") {
					entry_index = ++entry_count[field[2]]
					entry[field[2], entry_index] = field[3]
				}
			}
			close(registry_path)
		}
		$0 == start_marker {
			print
			for (area_index = 1; area_index <= area_count; area_index++) {
				name = area_name[area_index]
				entries = ""
				for (entry_index = 1; entry_index <= entry_count[name]; entry_index++) {
					if (entry_index > 1) entries = entries ", "
					entries = entries "`" entry[name, entry_index] "`"
				}
				printf "| %s | %s | `%s` |\n", name, entries, area_suite[name]
			}
			starts++
			inside = 1
			next
		}
		$0 == end_marker {
			inside = 0
			ends++
			print
			next
		}
		!inside { print }
		END {
			if (starts != 1 || ends != 1) {
				print "agent_map: docs/ARCHITECTURE.md needs one generated-area marker pair" > "/dev/stderr"
				exit 1
			}
		}
	' "$ROOT/docs/ARCHITECTURE.md"
}

render_output() {
	local kind="$1"
	local name="${2:-}"
	case "$kind" in
		catalog) render_catalog ;;
		areas) render_areas_json ;;
		architecture) render_architecture ;;
		skill) render_skill_file "$name" ;;
		*) registry_error "unknown generated output kind $kind" ;;
	esac
}

file_mode() {
	case "$OSTYPE" in
		darwin*|freebsd*|netbsd*|openbsd*|dragonfly*)
			stat -f '%Lp' "$1" 2>/dev/null || true
			;;
		*)
			stat -c '%a' "$1" 2>/dev/null || true
			;;
	esac
}

write_output() {
	local target="$1"
	local kind="$2"
	local name="${3:-}"
	local relative_path="${target#"$ROOT"/}"
	TEMP_FILE="$(mktemp "$target.tmp.XXXXXX")" || registry_error "could not create temporary file for $relative_path"
	if ! render_output "$kind" "$name" > "$TEMP_FILE"; then
		registry_error "could not generate $relative_path"
	fi
	chmod 644 "$TEMP_FILE" || registry_error "could not set permissions for $relative_path"
	if [ ! -f "$target" ] || ! cmp -s "$TEMP_FILE" "$target" || [ "$(file_mode "$target")" != "644" ]; then
		mv -f -- "$TEMP_FILE" "$target" || registry_error "could not replace $relative_path"
		TEMP_FILE=""
		echo "agent_map: generated $relative_path"
	else
		chmod 644 "$target" || registry_error "could not set permissions for $relative_path"
		rm -f -- "$TEMP_FILE"
		TEMP_FILE=""
	fi
}

check_output() {
	local target="$1"
	local kind="$2"
	local name="${3:-}"
	local relative_path="${target#"$ROOT"/}"
	TEMP_FILE="$(mktemp "$target.tmp.XXXXXX")" || registry_error "could not create temporary file for $relative_path"
	if ! render_output "$kind" "$name" > "$TEMP_FILE"; then
		registry_error "could not generate $relative_path"
	fi
	if [ ! -f "$target" ] || ! cmp -s "$TEMP_FILE" "$target" || [ "$(file_mode "$target")" != "644" ]; then
		echo "agent_map: stale generated file $relative_path; run tools/agent_map.sh --sync" >&2
		CHECK_STALE=1
	fi
	rm -f -- "$TEMP_FILE"
	TEMP_FILE=""
}

sync_generated() {
	local skill_name record category summary description
	validate_skill_files || registry_error "skill files are invalid"
	write_output "$ROOT/.agents/skills/README.md" catalog
	write_output "$ROOT/docs/ARCHITECTURE.md" architecture
	write_output "$ROOT/docs/areas.json" areas
	while IFS=$'\t' read -r record skill_name category summary description; do
		[ "$record" = "skill" ] || continue
		write_output "$ROOT/.agents/skills/$skill_name/SKILL.md" skill "$skill_name"
	done < "$REGISTRY"
}

check_generated() {
	local skill_name record category summary description
	validate_skill_files || registry_error "skill files are invalid"
	CHECK_STALE=0
	check_output "$ROOT/.agents/skills/README.md" catalog
	check_output "$ROOT/docs/ARCHITECTURE.md" architecture
	check_output "$ROOT/docs/areas.json" areas
	while IFS=$'\t' read -r record skill_name category summary description; do
		[ "$record" = "skill" ] || continue
		check_output "$ROOT/.agents/skills/$skill_name/SKILL.md" skill "$skill_name"
	done < "$REGISTRY"
	if [ "$CHECK_STALE" -ne 0 ]; then
		return 1
	fi
	echo "agent_map: generated files are up to date"
}

add_area() {
	local area="$1"
	local suite="$2"
	shift 2
	local entry_path
	[ -n "$area" ] || registry_error "area name cannot be empty"
	case "$area$suite" in
		*'|'*|*'`'*|*$'\t'*|*$'\n'*)
			registry_error "area name and suite cannot contain table delimiters or tabs/newlines"
			;;
	esac
	if awk -F '\t' -v wanted="$area" '$1 == "area" && tolower($2) == tolower(wanted) { found = 1 } END { exit !found }' "$REGISTRY"; then
		echo "agent_map: area '$area' already exists"
		return 0
	fi
	if [ "$#" -eq 0 ]; then
		registry_error "--add-area needs at least one --entry"
	fi
	for entry_path in "$@"; do
		case "$entry_path" in
			""|/*|*..*|*'|'*|*'`'*|*$'\t'*|*$'\n'*)
				registry_error "invalid repository-relative area entry: $entry_path"
				;;
		esac
	done
	case "$suite" in
		""|/*|*..*)
			registry_error "suite must be repository-relative without '..': $suite"
			;;
	esac
	TEMP_FILE="$(mktemp "$REGISTRY.tmp.XXXXXX")" || registry_error "could not create registry temporary file"
	cat "$REGISTRY" > "$TEMP_FILE"
	printf 'area\t%s\t%s\n' "$area" "$suite" >> "$TEMP_FILE"
	for entry_path in "$@"; do
		printf 'area_entry\t%s\t%s\n' "$area" "$entry_path" >> "$TEMP_FILE"
	done
	chmod 644 "$TEMP_FILE" || registry_error "could not set registry permissions"
	mv -f -- "$TEMP_FILE" "$REGISTRY" || registry_error "could not update the registry"
	TEMP_FILE=""
	echo "agent_map: added area '$area' to registry"
	validate_registry || registry_error "updated registry is invalid"
}

rename_registry_path() {
	local old="$1"
	local new="$2"
	local path
	for path in "$old" "$new"; do
		case "$path" in
			""|/*|*..*|*'|'*|*'`'*|*$'\t'*|*$'\n'*)
				registry_error "rename paths must be repository-relative and contain no '..', table delimiters, tabs, or newlines"
				;;
		esac
	done
	TEMP_FILE="$(mktemp "$REGISTRY.tmp.XXXXXX")" || registry_error "could not create registry temporary file"
	OLD_PATH="$old" NEW_PATH="$new" awk -F '\t' -v OFS='\t' '
		function replace_prefix(value, old, new) {
			if (value == old) return new
			if (index(value, old "/") == 1) return new substr(value, length(old) + 1)
			return value
		}
		function replace_references(value, old, new, output, position, found, absolute, before, after, before_ok, after_ok, old_length) {
			output = ""
			position = 1
			old_length = length(old)
			while ((found = index(substr(value, position), old)) > 0) {
				absolute = position + found - 1
				before = (absolute > 1 ? substr(value, absolute - 1, 1) : "")
				after = substr(value, absolute + old_length, 1)
				before_ok = (absolute == 1 || before !~ /[A-Za-z0-9_.-]/)
				after_ok = (after == "" || after !~ /[A-Za-z0-9_-]/)
				if (before_ok && after_ok) {
					output = output substr(value, position, absolute - position) new
					position = absolute + old_length
				} else {
					output = output substr(value, position, absolute - position + 1)
					position = absolute + 1
				}
			}
			return output substr(value, position)
		}
		BEGIN {
			old_path = ENVIRON["OLD_PATH"]
			new_path = ENVIRON["NEW_PATH"]
		}
		$1 == "area_entry" || $1 == "special_file" {
			$3 = replace_prefix($3, old_path, new_path)
		}
		$1 == "area" {
			$3 = replace_references($3, old_path, new_path)
		}
		{ print }
	' "$REGISTRY" > "$TEMP_FILE" || registry_error "could not rewrite registry paths"
	if cmp -s "$TEMP_FILE" "$REGISTRY"; then
		rm -f -- "$TEMP_FILE"
		TEMP_FILE=""
		echo "agent_map: no registry paths needed updating"
		return 0
	fi
	chmod 644 "$TEMP_FILE" || registry_error "could not set registry permissions"
	mv -f -- "$TEMP_FILE" "$REGISTRY" || registry_error "could not update registry paths"
	TEMP_FILE=""
	echo "agent_map: updated registry paths"
	validate_registry || registry_error "updated registry is invalid"
}

run_file_index() {
	local keyword="$1"
	local file_hits file_count
	file_hits="$(
		git -C "$ROOT" ls-files --cached --others --exclude-standard \
			'*.gd' '*.tscn' '*.tres' '*.gdshader' '*.sh' '*.yml' '*.yaml' '*.cfg' \
			'*.vdf' '*.lock' '*.pot' '*.po' '*.wav' 'project.godot' \
			'docs/areas.json' '.godot-version' '.gdtoolkit-version' 'gdlintrc' \
			'tools/githooks/pre-push' ':!addons/gdUnit4/**' 2>/dev/null \
			| { grep -iwF -- "$keyword" || true; } \
			| while IFS= read -r file_path; do
				if [ -f "$ROOT/$file_path" ]; then
					printf '%s\n' "$file_path"
				fi
			done \
			| LC_ALL=C sort \
			| sed 's/^/- res:\/\//'
	)"
	if [ -z "$file_hits" ]; then
		echo "no file match for $keyword (skills, *.md, *.py, and vendored addons/gdUnit4/ are excluded by design; browse skills with tools/agent_map.sh --list)"
		return
	fi
	file_count="$(printf '%s\n' "$file_hits" | wc -l | tr -d ' ')"
	printf '%s\n' "$file_hits" | head -n 20
	if [ "$file_count" -gt 20 ]; then
		echo "... and $((file_count - 20)) more file matches; narrow the keyword"
	fi
}

validate_registry_structure

if [ "$#" -ge 1 ] && [ "$1" = "--skill" ]; then
	if [ "$#" -ne 2 ] || [ -z "$2" ]; then
		echo "usage: tools/agent_map.sh --skill <keyword>" >&2
		exit 1
	fi
	KEYWORD="$2"
	RESOLVED_SKILL=""
	resolve_skill "$(normalize_keyword "$KEYWORD")"
	if [ "$RESOLVED_SKILL" = "__NO_MATCH__" ]; then
		no_skill_match "$KEYWORD"
	fi
	validate_skill_file "$RESOLVED_SKILL" || exit 1
	echo "$RESOLVED_SKILL"
	exit 0
fi

if [ "$#" -eq 1 ] && [ "$1" = "--list" ]; then
	awk -F '\t' '$1 == "skill" { print $2 " - " $4 }' "$REGISTRY"
	exit 0
fi

if [ "$#" -ge 1 ] && [ "$1" = "--format" ]; then
	if [ "$#" -ne 2 ] || [ "$2" != "json" ]; then
		echo "usage: tools/agent_map.sh --format json" >&2
		exit 1
	fi
	render_areas_json
	exit 0
fi

if [ "$#" -ge 1 ] && [ "$1" = "--sync" ]; then
	[ "$#" -eq 1 ] || { usage; exit 1; }
	sync_generated
	exit 0
fi

if [ "$#" -ge 1 ] && [ "$1" = "--check-generated" ]; then
	[ "$#" -eq 1 ] || { usage; exit 1; }
	check_generated
	exit $?
fi

if [ "$#" -ge 1 ] && [ "$1" = "--check-registry" ]; then
	[ "$#" -eq 1 ] || { usage; exit 1; }
	validate_skill_files || registry_error "skill files are invalid"
	echo "agent_map: registry is valid"
	exit 0
fi

if [ "$#" -ge 1 ] && [ "$1" = "--add-area" ]; then
	[ "$#" -ge 2 ] || registry_error "usage: tools/agent_map.sh --add-area <area> --entry <path>... --suite <suite>"
	AREA_NAME="$2"
	shift 2
	AREA_SUITE=""
	AREA_ENTRIES=()
	while [ "$#" -gt 0 ]; do
		case "$1" in
			--entry)
				[ "$#" -ge 2 ] || registry_error "--entry needs a path"
				AREA_ENTRIES+=("$2")
				shift 2
				;;
			--suite)
				[ "$#" -ge 2 ] || registry_error "--suite needs a path"
				AREA_SUITE="$2"
				shift 2
				;;
			*)
				registry_error "unknown --add-area argument: $1"
				;;
		esac
	done
	[ -n "$AREA_SUITE" ] || registry_error "--add-area needs a non-empty --suite"
	validate_skill_files || registry_error "skill files are invalid"
	add_area "$AREA_NAME" "$AREA_SUITE" "${AREA_ENTRIES[@]}"
	exit 0
fi

if [ "$#" -ge 1 ] && [ "$1" = "--rename-path" ]; then
	[ "$#" -eq 3 ] || registry_error "usage: tools/agent_map.sh --rename-path <old> <new>"
	validate_skill_files || registry_error "skill files are invalid"
	rename_registry_path "$2" "$3"
	exit 0
fi

if [ "$#" -ne 1 ] || [ -z "$1" ]; then
	usage
	exit 1
fi

KEYWORD="$1"
NORMALIZED_KEYWORD="$(normalize_keyword "$KEYWORD")"
resolve_special_route "$NORMALIZED_KEYWORD"
if [ -n "$SPECIAL_ROUTE_ID" ]; then
	render_special_route "$SPECIAL_ROUTE_ID"
	exit 0
fi

MATCHED="$(render_area_rows "$KEYWORD")"
if [ -z "$MATCHED" ]; then
	echo "agent_map: no area match for '$KEYWORD'; available areas:"
	AREAS="$(render_area_rows)"
	printf '%s\n' "$AREAS" | awk -F ' \\| ' '{print "- " $1}'
	case "$KEYWORD" in
		*suite*)
			echo "hint: search the full suite file name (e.g. DebugProviderTest), not the bare word 'suite'"
			;;
	esac
else
	printf '%s\n' "$MATCHED"
fi

RESOLVED_SKILL=""
resolve_skill "$NORMALIZED_KEYWORD"
if [ "$RESOLVED_SKILL" != "__NO_MATCH__" ] && [ -n "$RESOLVED_SKILL" ]; then
	validate_skill_file "$RESOLVED_SKILL" || exit 1
fi
echo "--- skill ---"
if [ "$RESOLVED_SKILL" = "__NO_MATCH__" ]; then
	echo "no skill match for '$KEYWORD'; see AGENTS.md Skill router"
	echo "try tools/agent_map.sh --list to browse every skill ($(read_hint))"
elif [ -z "$MATCHED" ]; then
	echo "$RESOLVED_SKILL"
	echo "load the skill above first; this template has no matching implementation area for that keyword"
else
	echo "$RESOLVED_SKILL"
	echo "load the skill above first, then open the area row above"
fi

echo "--- files ---"
run_file_index "$KEYWORD"
