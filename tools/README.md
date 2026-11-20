# Tools

Run commands from the project root. `tools/validate.sh` is the main check
entry point; its `--list` output is the authoritative live validation
inventory, so stage names and membership are not repeated in this document.

## Quick commands

| Goal | Command |
| --- | --- |
| Run required checks | `tools/validate.sh` |
| List validation stages | `tools/validate.sh --list` |
| Run one validation stage locally | `tools/validate.sh --stage <name>` |
| Run one test suite | `tools/test.sh --suite <Name>` |
| Find an owning area and skill | `tools/agent_map.sh <keyword>` |
| Regenerate agent metadata | `tools/agent_map.sh --sync` |
| Check generated agent metadata | `tools/agent_map.sh --check-generated` |

## Validation

`tools/validate.sh` runs every validation stage by default. CI and the
pre-push hook use the same complete run. The checks cover the pinned Godot
version and warning settings, imports and tests, code style, documentation,
exports, Steam structure, and the included template systems.

For local iteration, `--stage <name>` runs only selected validation stages;
repeat it to select several. `--suite <Name>` and `--dir <path>` are forwarded
to `tools/test.sh` when the test stage runs. Use `tools/test.sh` directly for
focused suite runs. These selectors do not change the default or CI behavior.

The `lint` stage separately needs Python 3, pip, and the exact gdtoolkit version in
`.gdtoolkit-version`:

```bash
python3 -m pip install "gdtoolkit==$(tr -d '[:space:]' < .gdtoolkit-version)"
```

Engine commands require `timeout` or `gtimeout`; checks fail closed if neither
is available. If another `core.hooksPath` is already configured,
`tools/install-hooks.sh` leaves it unchanged and explains how to preserve both
hook sets. CI runs all checks on pushes, pull requests, and manual runs.

## Maintained entry points

- `tools/bootstrap.sh --godot-bin` records the path to an installed pinned
  Godot binary; it does not install Godot. `./setup.sh` is the human-oriented
  entry that also installs the hook and walks through metadata.
- `tools/test.sh` runs each GdUnit4 suite in a separate Godot process with a
  timeout. `--suite <Name>` selects one suite strictly; `--dir <path>` scopes
  discovery.
- `.agents/skills/registry.tsv` is the source for skill metadata, routing
  patterns, area mappings, and generated indexes. `tools/agent_map.sh` is the
  Bash/AWK router and generator; `--sync` regenerates catalog, frontmatter, and
  area indexes, while `--check-generated` detects drift. Its regression tests
  run with `tools/test_agent_map.sh` and need no Python runtime.
  `<keyword>`, `--skill <keyword>`, `--list`, and `--format json` retain their
  lookup and output roles.
- `tools/test_theme_ownership.sh` runs fixture regressions for the unified
  palette and theme-override ownership check; the validation stage runs it
  automatically.
- `tools/check_godot_project.gd` is a read-only reference checker for Godot
  project paths, scenes, scripts, and entry points. Run it with the pinned
  engine; it does not replace opening the project in Godot.
- `tools/check_steam_vdf.gd` is the read-only SteamPipe VDF checker. Run it
  before uploads; `--strict` treats warnings as failures.
- `tools/new_area.sh` adds an area to the registry, regenerates its indexes,
  and adds a module-map skeleton. `tools/rename.sh <old> <new>` moves a file
  and its `.uid` companion, updates registry paths, repairs documentation
  links, and regenerates indexes.
- `tools/check_godot_update.sh` reports a newer stable release without
  changing `.godot-version`.

The remaining scripts under `tools/` are implementation helpers for these
entry points and validation stages; this guide intentionally does not maintain
a second inventory of them.
