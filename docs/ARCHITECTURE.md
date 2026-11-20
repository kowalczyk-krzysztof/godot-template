# Architecture

First read for newcomers to this repo. Start here, then open the file named in each section.

## Task areas

Find the area first with `tools/agent_map.sh <keyword>` (run from the project root): one call prints the matching area rows, the skill to load first, and file-index matches (`--skill` answers skill-only, `--list` browses every skill). Then open only its rows. The table and machine-readable copy in `docs/areas.json` are generated from `.agents/skills/registry.tsv`; edit the registry and run `tools/agent_map.sh --sync`.

The curated ownership notes live in `docs/MODULES.md`; the area table below
names entry points only.

<!-- BEGIN GENERATED AREA TABLE -->
| boot/main scene | `scenes/main.tscn`, `scenes/main.gd` | `tests/TemplateTest.gd` |
| tests | `tests/game_suite.gd`, `tests/game_fixture.gd`, `tools/test.sh` | `none (third-party runner)` |
| tooling | `.godot-version`, `.gdtoolkit-version`, `project.godot`, `setup.sh`, `tools/bootstrap.sh`, `tools/scaffold.sh`, `tools/validate.sh`, `tools/agent_map.sh`, `tools/test_agent_map.sh`, `tools/new_area.sh`, `tools/rename.sh`, `tools/check_godot_project.gd`, `tools/check_steam_vdf.gd` | `tests/TemplateTest.gd, tests/SkillCheckerTest.gd` |
| i18n | `i18n/game.pot`, `i18n/game_pl.po` | `tests/LocalizationTest.gd, placeholders: tools/validate.sh` |
| ui | `ui/components/button/button_base.gd`, `ui/theme/theme.gd` | `tests/AudioTest.gd` |
| steam | `steam/README.md`, `steam/*.vdf`, `export_presets.cfg`, `tools/check_steam_vdf.gd`, `.agents/skills/steam-publish/SKILL.md` | `tests/SkillCheckerTest.gd; manually run the Godot checker, then verify on the Steam partner site` |
| agent skills | `.agents/skills/registry.tsv`, `.agents/skills/README.md`, `tools/agent_map.sh`, `tools/test_agent_map.sh`, `.agents/skills/godot-gdscript/SKILL.md` | `tests/SkillCheckerTest.gd` |
| game | `game/debug_provider.gd`, `game/locale_loader.gd` | `tests/DebugProviderTest.gd, tests/LocalizationTest.gd` |
| audio | `audio/audio_manager.gd`, `scenes/main.gd` | `tests/AudioTest.gd, tests/TemplateTest.gd` |
| debug console | `addons/dev_console/console.gd` | `tests/ConsoleTest.gd` |
<!-- END GENERATED AREA TABLE -->

`docs/` and vendored `addons/gdUnit4/` carry `docs/MODULES.md` sections but no area rows by design: guides need no lookup row, and vendored code is read-only. The first-party debug console has its own area row.

New systems add an area to `.agents/skills/registry.tsv` (entry points only; copy the `ui` row shape). Prefer `tools/new_area.sh <area> <entry>... [--suite <suite>]`, which updates the registry, regenerates the table and area index, and adds a module skeleton after the code exists.
<!-- Row template: | <area> | `<entry>` | <suite> | Keep angle-bracket
  placeholders, never real paths, so the `doc links` check keeps passing. -->

## Boot

- `scenes/main.tscn` (`scenes/main.gd`): minimal host scene. Applies the OS
  locale, starts the sample music loop, and registers the debug console when
  available.

## Audio

The main scene starts the bundled background loop through `AudioManager`.
There are no audio controls in the default scene. `ButtonBase` can still use
the manager's optional click sound when a game adds buttons.
`tests/AudioTest.gd` checks manager playback and click behavior, while
`tests/TemplateTest.gd` checks that the main scene starts music.

## Debug console

The first-party console is debug-only and registered at runtime by the host;
its [README](../addons/dev_console/README.md) explains commands, behavior, and
export boundaries. `tests/ConsoleTest.gd` covers registration and command
dispatch.

## Tooling and version

- `.godot-version` records the exact Godot release; it is the single source for the engine version. The automated checks (CI) and `tools/validate.sh` read it; never follow the moving `latest` label. `project.godot` `config/features` stores only the minor line (`4.7`) as the editor writes it. Run `tools/check_godot_update.sh` to report a newer stable release without changing the recorded version.
- `.gdtoolkit-version` records the exact gdtoolkit release used by the always-run lint stage.
- `tools/bootstrap.sh` fills the template placeholders in a fresh copy. `tools/validate.sh` runs every stage by default, and CI does the same on pushes, pull requests, and manual runs. Use `--stage` only for intentional focused local checks. `.github/workflows/godot-update.yml` checks weekly for a Godot update.

## Tests

- Project suites live in matching `tests/*Test.gd` files extending `tests/game_suite.gd`, which extends the GdUnit4 suite base. Shared reset and spawn behavior lives in the base; optional fixture data lives in `tests/game_fixture.gd`. Run `tools/test.sh` or use `tools/test.sh --suite <name>` for one strict suite.
