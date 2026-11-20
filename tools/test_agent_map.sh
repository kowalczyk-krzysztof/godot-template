#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MAP="$ROOT/tools/agent_map.sh"
REGISTRY="$ROOT/.agents/skills/registry.tsv"
export LC_ALL=C

TEST_TMP_DIR="$(mktemp -d)" || {
	echo "agent_map tests: could not create temporary directory" >&2
	exit 1
}
trap 'rm -rf "$TEST_TMP_DIR"' EXIT

fail() {
	echo "agent_map tests: $*" >&2
	exit 1
}

assert_equal() {
	local actual="$1"
	local expected="$2"
	local description="$3"
	if [ "$actual" != "$expected" ]; then
		fail "$description: expected '$expected', got '$actual'"
	fi
}

assert_contains() {
	local content="$1"
	local expected="$2"
	local description="$3"
	if ! printf '%s\n' "$content" | grep -Fq -- "$expected"; then
		fail "$description: missing '$expected'"
	fi
}

assert_skill_route() {
	local keyword="$1"
	local expected="$2"
	local actual
	actual="$("$MAP" --skill "$keyword")" || fail "skill lookup failed for '$keyword'"
	assert_equal "$actual" "$expected" "skill lookup for '$keyword'"
}

assert_no_skill_route() {
	local keyword="$1"
	local output status
	status=0
	output="$("$MAP" --skill "$keyword" 2>"$TEST_TMP_DIR/stderr")" || status=$?
	assert_equal "$status" "2" "no-match status for '$keyword'"
	assert_contains "$output" "no skill match" "no-match output for '$keyword'"
	assert_contains "$(cat "$TEST_TMP_DIR/stderr")" "hint:" "no-match hint for '$keyword'"
}

while IFS=$'\t' read -r record skill_name rest; do
	[ "$record" = "skill" ] || continue
	assert_skill_route "$skill_name" "$skill_name"
done < "$REGISTRY"

assert_skill_route "movement" "godot-2d-movement"
assert_skill_route "3d movement" "godot-3d-essentials"
assert_skill_route "camera3d" "godot-3d-essentials"
assert_skill_route "controller" "godot-input-handling"
assert_skill_route "2d character controller" "godot-2d-movement"
assert_skill_route "3d character controller" "godot-3d-essentials"
assert_skill_route "interaction" "godot-input-handling"
assert_skill_route "3d scene" "godot-3d-essentials"
assert_skill_route "save resource" "save-systems"
assert_skill_route "load" "godot-resources"
assert_skill_route "ui_panel" "godot-ui-control"
assert_skill_route "check_godot_project" "godot-gdscript"

for keyword in download latest "character controller" transaction satisfaction fraction; do
	assert_no_skill_route "$keyword"
done

areas="$("$MAP" ui)"
assert_contains "$areas" "ui |" "UI area lookup"
assert_contains "$areas" "--- skill ---"$'\n'"godot-ui-control" "UI skill lookup"
area_names="$(printf '%s\n' "$areas" | awk 'index($0, " | ") { print substr($0, 1, index($0, " | ") - 1) }')"
assert_equal "$area_names" "ui" "whole-word UI area lookup"
areas="$("$MAP" settings)"
assert_contains "$areas" "no area match" "unmapped area lookup"
assert_contains "$areas" "godot-ui-control" "unmapped keyword skill lookup"
areas="$("$MAP" console)"
assert_contains "$areas" "debug console |" "console area lookup"
assert_contains "$areas" "res://addons/dev_console/console.gd" "console file lookup"
if printf '%s\n' "$areas" | grep -Fq -- "res://addons/gdUnit4/"; then
	fail "vendored GdUnit files must remain excluded from file lookup"
fi
areas="$("$MAP" "project checker")"
assert_contains "$areas" "tooling |" "area alias lookup"
areas="$("$MAP" suite)"
area_names="$(printf '%s\n' "$areas" | awk 'index($0, " | ") { print substr($0, 1, index($0, " | ") - 1) }')"
assert_equal "$area_names" "tests" "whole-word suite area alias"

special="$("$MAP" review)"
assert_contains "$special" "cross-cutting review workflow" "review special route"
assert_contains "$special" "docs/REVIEW.md" "review guide lookup"
special="$("$MAP" rules)"
assert_contains "$special" "cross-cutting project guidance" "rules special route"
assert_contains "$special" "docs/CONTRIBUTING.md" "contributing guide lookup"

listed_names="$("$MAP" --list | awk -F ' - ' '{ print $1 }')"
registry_names="$(awk -F '\t' '$1 == "skill" { print $2 }' "$REGISTRY")"
assert_equal "$listed_names" "$registry_names" "skill catalog order"
"$MAP" --check-generated || fail "generated agent metadata is stale"
"$MAP" --format json > "$TEST_TMP_DIR/areas.json" || fail "area JSON rendering failed"
if ! cmp -s "$TEST_TMP_DIR/areas.json" "$ROOT/docs/areas.json"; then
	fail "--format json differs from docs/areas.json"
fi
assert_contains "$(cat "$ROOT/.agents/skills/README.md")" \
	"handoffs; original work, no third-party material." \
	"wrapped human-readable skill summary"

fixture_root="$TEST_TMP_DIR/fixture"
mkdir -p "$fixture_root/.agents/skills/fixture-skill" "$fixture_root/docs" "$fixture_root/tools"
cp "$ROOT/tools/agent_map.sh" "$ROOT/tools/new_area.sh" \
	"$ROOT/tools/rename.sh" "$ROOT/tools/lib_docs.sh" "$fixture_root/tools/"
printf 'category\tFixture\nskill\tfixture-skill\tFixture\tFixture skill summary.\tFixture skill description.\nroute\t*fixture*\tfixture-skill\t-\nhint\tUse --list to browse.\narea\tstarter\ttests/TemplateTest.gd\narea_entry\tstarter\ttools/agent_map.sh\n' \
	> "$fixture_root/.agents/skills/registry.tsv"
cat > "$fixture_root/.agents/skills/fixture-skill/SKILL.md" <<'EOF'
---
name: fixture-skill
description: stale fixture frontmatter
---
# Fixture skill
EOF
cat > "$fixture_root/docs/ARCHITECTURE.md" <<'EOF'
# Architecture
<!-- BEGIN GENERATED AREA TABLE -->
<!-- END GENERATED AREA TABLE -->
EOF
printf '# Modules\n' > "$fixture_root/docs/MODULES.md"
git init -q "$fixture_root"
git -C "$fixture_root" add --all

if output="$("$fixture_root/tools/rename.sh" \
	".agents/skills/godot-gdscript/SKILL.md" ".agents/skills/gdscript-renamed.md" \
	2>&1)"; then
	fail "rename.sh must reject direct skill-file moves"
fi
assert_contains "$output" "generated or required" "blocked skill rename"
if [ ! -f "$fixture_root/.agents/skills/fixture-skill/SKILL.md" ] ||
	[ -e "$fixture_root/.agents/skills/gdscript-renamed.md" ]; then
	fail "blocked skill rename changed the skill file"
fi
mkdir -p "$fixture_root/fixture"
printf 'extends RefCounted\n' > "$fixture_root/fixture/not|allowed.gd"
if output="$("$fixture_root/tools/rename.sh" \
	"fixture/not|allowed.gd" "fixture/renamed.gd" 2>&1)"; then
	fail "rename.sh must reject paths that cannot be represented in the registry"
fi
assert_contains "$output" "table delimiters" "rejected unsafe rename path"
if [ ! -f "$fixture_root/fixture/not|allowed.gd" ] ||
	[ -e "$fixture_root/fixture/renamed.gd" ]; then
	fail "rename.sh moved a file before rejecting an unsafe path"
fi

mkdir -p "$fixture_root/fixture" "$fixture_root/tests"
printf 'extends RefCounted\n' > "$fixture_root/fixture/example.gd"
printf 'fixture uid\n' > "$fixture_root/fixture/example.gd.uid"
printf 'extends RefCounted\n' > "$fixture_root/tests/ExampleTest.gd"
git -C "$fixture_root" add -- \
	fixture/example.gd fixture/example.gd.uid tests/ExampleTest.gd

if ! "$fixture_root/tools/new_area.sh" "fixture area" fixture/example.gd \
	--suite tests/ExampleTest.gd > "$TEST_TMP_DIR/new-area.log" 2>&1; then
	cat "$TEST_TMP_DIR/new-area.log" >&2
	fail "new_area.sh could not add a registry area"
fi
fixture_registry="$fixture_root/.agents/skills/registry.tsv"
if ! grep -Fq "$(printf 'area_entry\tfixture area\tfixture/example.gd')" "$fixture_registry"; then
	fail "new_area.sh did not add the area entry to the registry"
fi
assert_contains "$(cat "$fixture_root/docs/ARCHITECTURE.md")" "fixture area" "generated architecture row"
assert_contains "$(cat "$fixture_root/docs/MODULES.md")" '## `fixture/`' "module-map scaffold"

if ! "$fixture_root/tools/rename.sh" fixture/example.gd fixture/renamed-example.gd \
	> "$TEST_TMP_DIR/rename-entry.log" 2>&1; then
	cat "$TEST_TMP_DIR/rename-entry.log" >&2
	fail "rename.sh could not move an area entry"
fi
if [ ! -f "$fixture_root/fixture/renamed-example.gd" ] ||
	[ ! -f "$fixture_root/fixture/renamed-example.gd.uid" ] ||
	[ -e "$fixture_root/fixture/example.gd" ]; then
	fail "rename.sh did not move the entry and its .uid sidecar"
fi
if ! grep -Fq "$(printf 'area_entry\tfixture area\tfixture/renamed-example.gd')" "$fixture_registry"; then
	fail "rename.sh did not update the registry area entry"
fi
assert_contains "$(cat "$fixture_root/docs/areas.json")" "fixture/renamed-example.gd" "generated area index"

if ! "$fixture_root/tools/rename.sh" tests/ExampleTest.gd tests/RenamedExampleTest.gd \
	> "$TEST_TMP_DIR/rename-suite.log" 2>&1; then
	cat "$TEST_TMP_DIR/rename-suite.log" >&2
	fail "rename.sh could not move a suite"
fi
if ! grep -Fq "$(printf 'area\tfixture area\ttests/RenamedExampleTest.gd')" "$fixture_registry"; then
	fail "rename.sh did not update the suite reference"
fi
"$fixture_root/tools/agent_map.sh" --check-generated >/dev/null ||
	fail "fixture generated metadata is stale after entry and suite renames"

linux_stat_bin="$TEST_TMP_DIR/linux-stat-bin"
mkdir -p "$linux_stat_bin"
cat > "$linux_stat_bin/stat" <<'EOF'
#!/bin/sh
[ "$1" = "-c" ] && [ "$2" = "%a" ] && [ -f "$3" ] || exit 1
printf '644\n'
EOF
chmod +x "$linux_stat_bin/stat"
printf 'OSTYPE=linux-gnu\n' > "$TEST_TMP_DIR/linux-bash-env"
if ! PATH="$linux_stat_bin:$PATH" BASH_ENV="$TEST_TMP_DIR/linux-bash-env" \
	"$fixture_root/tools/agent_map.sh" --check-generated >/dev/null; then
	fail "GNU stat mode check rejected generated fixture files"
fi

echo "agent_map tests passed"
