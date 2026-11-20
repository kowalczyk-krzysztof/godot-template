# Modules

Curated per-folder owner map with key entry points and responsibilities;
`docs/ARCHITECTURE.md` explains how the pieces connect. This is not an
inventory of every implementation file, so private helper additions do not
need entries.

## `scenes/`

Entry points and minimal project shell.

- Key files: `scenes/main.tscn`, `scenes/main.gd`, `scenes/console_commands.gd`
  (default `/debug` command and debug sections; excluded from exports). The
  main scene applies the OS locale, registers the debug console when
  available, and starts the sample music loop; add game scenes beside it.

## `ui/`

One shared button component and its small set of theme values and override helpers.

- Key files: `ui/components/button/button_base.gd` and
  `ui/theme/theme.gd` (shared values and the owner for shared game UI per-node
  theme overrides).
- Tests: `tests/AudioTest.gd` covers the button click sound.
- Rule: `ButtonBase` is optional starter code, not a required UI framework.
  Its click sound uses `AudioManager`; shared game UI `add_theme_*_override()`
  calls and `theme_override_*` properties belong in `UiTheme`, while
  game-specific layout, controls, and themes belong to the game. The standalone
  debug console has its own theme owner.

## `addons/`

Committed GdUnit4 test runner (`addons/gdUnit4/`), excluded from production
bundles. The first-party debug console (`addons/dev_console/`) is maintained
in this repository, registers only in debug builds, and is also excluded from
production bundles. `tests/ConsoleTest.gd` covers console behavior; the shared
suite base resets its history before every test.

## `tests/`

Project suites plus the validation entry.

- Key files: `tests/game_suite.gd` (shared resets, spawn helpers, temp paths,
  and orphan cleanup), `tests/game_fixture.gd` (shared per-test data),
  `tests/TemplateTest.gd` (boot check), `tests/LocalizationTest.gd` (locale
  loader), `tests/DebugProviderTest.gd` (debug dump), `tests/AudioTest.gd`
  (audio manager and base button), `tests/SkillCheckerTest.gd` (project and
  Steam checker regressions), and `tests/ConsoleTest.gd` (debug console).
- Run all suites with `tools/test.sh`; use `tools/test.sh --suite <Name>` for
  one strict suite.
- Rule: keep tests independent and use the shared base for resets and cleanup.
  Validation checks suite wiring and reset coverage.

## `tools/`

Maintained developer entry points and validation stages.

- Key entry points: `tools/README.md`, `tools/validate.sh` (all stages by
  default), `tools/test.sh`, `tools/agent_map.sh`, `tools/test_agent_map.sh`,
  `tools/test_theme_ownership.sh`,
  `tools/bootstrap.sh`, `tools/new_area.sh`,
  `tools/rename.sh`, `tools/check_godot_project.gd`,
  `tools/check_steam_vdf.gd`, and `tools/check_godot_update.sh`. Supporting
  shell libraries and individual stages live under `tools/`; use
  `tools/validate.sh --list` for the live stage inventory.
- Rule: `.agents/skills/registry.tsv` is the canonical source for skill
  metadata, ordered routing rules, and area mappings. `tools/agent_map.sh
  --sync` generates the catalog, skill frontmatter, architecture area table,
  and `docs/areas.json`; validation checks these outputs for drift. The Godot
  version lives only in `.godot-version`; `.gdtoolkit-version` pins the
  always-run lint stage.

## `steam/`

SteamPipe tooling is included for projects that publish on Steam; these files
never ship in the game.

- Key files: `steam/README.md` (depot layout and user checklist),
  `steam/app_build.vdf` plus `steam/depot_build_<os>.vdf` (build scripts with
  user-filled App and depot IDs), `export_presets.cfg` (desktop presets and
  runnable map), and `tools/check_steam_vdf.gd` (read-only checker).
- Rule: IDs stay placeholders until provided; run the checker before uploads,
  and never commit credentials. Validation also checks Steam structure.

## `i18n/`

Translation catalogs only; no code lives here.

- Key files: `i18n/game.pot` (English source template) and `i18n/game_pl.po`
  (empty Polish catalog ready for game strings). `game/locale_loader.gd`
  applies locales without project settings.
- Tests: `tests/LocalizationTest.gd`.
- Rule: route user-facing game strings through `tr()` and add source literals
  to the template. The `.pot` stays out of exports; `.po` catalogs ship.

## `docs/`

Architecture and contributor guidance.

- Key files: `docs/ARCHITECTURE.md` (area table and system relationships),
  `docs/MODULES.md` (this owner map), `docs/CONTRIBUTING.md` (workflow and
  project guidance), `docs/areas.json` (generated from the agent registry),
  `docs/REVIEW.md` (review checklist), and `docs/STYLE.md` (optional house
  conventions).
- Rule: keep the architecture table focused on entry points and relationships;
  keep this map focused on module ownership and useful navigation.

## `.agents/`

Project agent skills, auto-discovered by agent hosts.

- Key files: `.agents/skills/<skill>/SKILL.md`; each skill directory may also
  own references or scripts. `.agents/skills/README.md` is the skill catalog.
- Rule: `.agents/skills/registry.tsv` owns skill names, metadata, routing
  patterns, and area mappings. It generates skill frontmatter and the catalog;
  detailed guidance stays in each `SKILL.md`. Skills are guidance and do not
  imply that the corresponding system ships in the runnable baseline.

## `game/`

Small game services retained by the template: locale loading and the shared
debug dump.

- Key files: `game/debug_provider.gd` (renders flat `key=value` lines for
  `/debug`) and `game/locale_loader.gd` (applies a supported locale at boot
  without project settings).
- Tests: `tests/DebugProviderTest.gd` and `tests/LocalizationTest.gd`.
- Rule: game data reaches the debug dump only through
  `DebugProvider.register_section`; persistence, pause, and gameplay input
  belong to each game.

## `audio/`

Music and Sound buses plus playback, all in code; no audio section in
`project.godot`.

- Key file: `audio/audio_manager.gd` creates buses as needed, offers explicit
  background-music playback, and plays one-shot clicks. Volume helpers use
  values from 0.0 to 1.0. The main scene starts the background loop at boot.
- Shipped audio: `audio/background.wav` (looped on the Music bus at startup)
  and `audio/click.wav` (used by `ButtonBase`); sources and licenses are listed
  in `THIRD_PARTY_ASSETS.md`.
- Tests: `tests/AudioTest.gd`.
