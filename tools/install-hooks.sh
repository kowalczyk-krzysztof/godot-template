#!/usr/bin/env bash
# Install the versioned git hook for this checkout.
# Usage: tools/install-hooks.sh (run from the project root; safe to re-run
# when no unrelated core.hooksPath is configured).
# Missing Git prints guidance and exits successfully so setup can continue.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/tools/lib_color.sh"
cd "$ROOT"
# Compare the executable hook, not just the configured path.
current_hooks="$(git config core.hooksPath 2>/dev/null || true)"
if [ -n "$current_hooks" ] \
	&& [ -x "$current_hooks/pre-push" ] \
	&& cmp -s "$current_hooks/pre-push" "$ROOT/tools/githooks/pre-push" 2>/dev/null; then
	print_success "core.hooksPath is already set to: $current_hooks"
	exit 0
fi
if [ -n "$current_hooks" ] && [ "$current_hooks" != "$ROOT/tools/githooks" ]; then
	print_error "An unrelated Git hooks directory is configured: $current_hooks"
	echo "install-hooks: refusing to replace core.hooksPath; merge this project's pre-push hook into the existing directory or change the setting intentionally" >&2
	exit 1
fi
if ! chmod +x tools/githooks/pre-push; then
	print_error "Make sure you have git installed"
	echo "install-hooks: cannot make tools/githooks/pre-push executable" >&2
	exit 0
fi
if ! git config core.hooksPath "$ROOT/tools/githooks"; then
	print_error "Make sure you have git installed"
	echo "install-hooks: git config core.hooksPath failed" >&2
	exit 0
fi
print_success "core.hooksPath set to $ROOT/tools/githooks"
