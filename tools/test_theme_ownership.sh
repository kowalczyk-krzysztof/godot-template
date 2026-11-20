#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STAGE_FILE="$ROOT/tools/validate_stages/theme_ownership.sh"
TEST_TMP_DIR="$(mktemp -d)" || {
	echo "theme ownership tests: could not create temporary directory" >&2
	exit 1
}
trap 'rm -rf "$TEST_TMP_DIR"' EXIT

fail() {
	echo "theme ownership tests: $*" >&2
	exit 1
}

create_fixture() {
	local fixture_root="$1"
	mkdir -p "$fixture_root/scenes" "$fixture_root/tests" \
		"$fixture_root/ui/theme" "$fixture_root/ui/components" \
		"$fixture_root/game" "$fixture_root/audio" \
		"$fixture_root/.agents" "$fixture_root/tools" \
		"$fixture_root/addons/dev_console"
	cat > "$fixture_root/ui/theme/theme.gd" <<'EOF'
extends RefCounted
const PALETTE_COLOR := Color(0.1, 0.2, 0.3)
static func apply(control: Control, style: StyleBox) -> void:
	control.add_theme_color_override("font_color", PALETTE_COLOR)
	control.add_theme_font_override("font", null)
	control.add_theme_font_size_override("font_size", 24)
	control.add_theme_icon_override("icon", null)
	control.add_theme_stylebox_override("panel", style)
	control.add_theme_constant_override("separation", 16)
	control.remove_theme_color_override("font_color")
EOF
	cat > "$fixture_root/ui/components/layout.gd" <<'EOF'
extends Control
# add_theme_font_size_override("font_size", 18)
# theme_override_font_sizes/font_size = 18
func set_layout() -> void:
	custom_minimum_size = Vector2(120, 32)
EOF
	cat > "$fixture_root/ui/components/layout.tscn" <<'EOF'
[node name="Layout" type="Control"]
; theme_override_styles/panel = ExtResource("1")
EOF
	cat > "$fixture_root/ui/theme/theme.tscn" <<'EOF'
[node name="Theme" type="Control"]
theme_override_styles/panel = SubResource("StyleBoxEmpty_example")
EOF
	cat > "$fixture_root/addons/dev_console/console.gd" <<'EOF'
extends Control
func apply_console_theme(style: StyleBox) -> void:
	add_theme_stylebox_override("panel", style)
EOF
}

run_stage() (
	local fixture_root="$1"
	local observed_failure=0
	ROOT="$fixture_root"
	STAGE_NAME="theme ownership"
	THEME_OWNERSHIP_FIXTURES=1
	check_fail() {
		printf 'FAIL: %s\n' "$*" >&2
	}
	fail_stage() {
		observed_failure=1
	}
	check_pass() {
		:
	}
	. "$STAGE_FILE"
	check_theme_ownership
	return "$observed_failure"
)

valid_root="$TEST_TMP_DIR/valid"
create_fixture "$valid_root"
if ! run_stage "$valid_root" > "$TEST_TMP_DIR/valid.stdout" 2> "$TEST_TMP_DIR/valid.stderr"; then
	cat "$TEST_TMP_DIR/valid.stderr" >&2
	fail "owned overrides or ordinary layout values were rejected"
fi
if [ -s "$TEST_TMP_DIR/valid.stderr" ]; then
	cat "$TEST_TMP_DIR/valid.stderr" >&2
	fail "valid fixture produced diagnostics"
fi

invalid_root="$TEST_TMP_DIR/invalid"
cp -R "$valid_root" "$invalid_root"
cat > "$invalid_root/ui/components/panel.gd" <<'EOF'
extends Control
const PANEL_COLOR := Color(0.3, 0.4, 0.5)
func apply_theme(style: StyleBox) -> void:
	add_theme_color_override("font_color", UiTheme.TEXT_PRIMARY)
	add_theme_font_override("font", null)
	add_theme_font_size_override("font_size", 24)
	add_theme_icon_override("icon", null)
	add_theme_stylebox_override("panel", style)
	add_theme_constant_override("separation", 16)
	remove_theme_color_override("font_color")
EOF
cat > "$invalid_root/ui/components/panel.tscn" <<'EOF'
[node name="Panel" type="Panel"]
theme_override_styles/panel = ExtResource("1")
EOF
if run_stage "$invalid_root" > "$TEST_TMP_DIR/invalid.stdout" 2> "$TEST_TMP_DIR/invalid.stderr"; then
	fail "unowned palette and theme overrides were accepted"
fi
if ! grep -Fq "Color literal sits outside its owner" "$TEST_TMP_DIR/invalid.stderr"; then
	cat "$TEST_TMP_DIR/invalid.stderr" >&2
	fail "palette ownership regression was not detected"
fi
if ! grep -Fq "theme override APIs and properties must be owned by ui/theme" \
	"$TEST_TMP_DIR/invalid.stderr"; then
	cat "$TEST_TMP_DIR/invalid.stderr" >&2
	fail "theme override API/property regression was not detected"
fi

echo "theme ownership tests passed"
