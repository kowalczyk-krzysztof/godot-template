#!/usr/bin/env bash
# Set up Godot, the pre-push hook, and project metadata.
# Usage: ./setup.sh (run from the project root; safe to re-run).
# A missing binary or hook prints guidance and does not stop later steps.
# tools/scaffold.sh continues the setup rail.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
. "$ROOT/tools/lib_color.sh"
rail_open "godot-template setup"
rail_gap
rail_step "Step 1/3: Locating the pinned Godot binary..."
"$ROOT/tools/bootstrap.sh" --godot-bin || true
rail_gap
rail_step "Step 2/3: Installing the pre-push hook..."
"$ROOT/tools/install-hooks.sh" || true
rail_gap
rail_step "Step 3/3: Walking through project metadata..."
SCAFFOLD_STATUS=0
if "$ROOT/tools/scaffold.sh"; then
	:
else
	SCAFFOLD_STATUS=$?
fi
rail_gap
if [ "$SCAFFOLD_STATUS" -eq 0 ]; then
	rail_close "Setup flow finished; review any warnings above. Next:"
else
	rail_close "Setup incomplete. Fix the metadata error above and run again."
fi
echo "   tools/validate.sh     run all validation checks when prerequisites are ready"
echo "   tools/scaffold.sh  fill any metadata you skipped"
if [ "$SCAFFOLD_STATUS" -ne 0 ]; then
	exit "$SCAFFOLD_STATUS"
fi
