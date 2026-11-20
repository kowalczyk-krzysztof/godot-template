# Contributing

Repository-specific workflows and project invariants live here so the always-loaded
`AGENTS.md` can stay focused. Read the sections relevant to the change; the linked
style and review guides remain authoritative for their topics.

## Find the right context

- For AI-assisted work, run `tools/agent_map.sh <keyword>` before reading
  source. Follow the matching area and load its primary skill. For work that
  crosses systems, load only the additional guides needed. Human contributors
  can use the router when helpful. Use `--skill` for a skill-only lookup and
  `--list` to browse the catalog.
- Use code-intelligence or file-search tools for unknown symbols before shell
  searches. When shell grep is needed, scope it to one subtree, single-quote
  the pattern, match whole words (`grep -iw`), pass paths after `--`, and never
  scan the workspace root.
- Read [docs/ARCHITECTURE.md](ARCHITECTURE.md) for system relationships and
  [docs/MODULES.md](MODULES.md) for curated ownership and navigation.

## First use and routine checks

- On a fresh machine and clone, run `tools/bootstrap.sh --godot-bin` once. It
  records the path to an already installed pinned Godot binary; it does not
  install Godot.
- Run `tools/validate.sh` for every validation stage on broad work and before
  declaring a task complete. For small, scoped changes, use
  `tools/validate.sh --stage <name>` or `tools/test.sh --suite <Name>` during
  development; run the full validator before finishing.
- `tools/test.sh` runs every `tests/*Test.gd` suite through GdUnit4, one Godot
  process per file with a 120-second timeout each. A focused run is
  `tools/test.sh --suite <Name>`; it is strict. Never run a suite file directly
  with `--script`.
- `./setup.sh` is the people entry (hook install plus interactive metadata
  walk). Agents run it only with approval because it changes the machine.

## Change follow-ups

Match a change to its documentation and validation follow-ups before editing.
For multi-file changes, update code first, then update architecture or module
guides when ownership, entry points, or system relationships change, and repair
documentation links.

| Change | Required follow-up |
| --- | --- |
| User-facing string added or changed | When keeping the included localization pipeline, use `tr()` in code or scene text and add the literal to `i18n/game.pot`. |
| File moved or renamed | Run `tools/rename.sh <old> <new>` (moves the file and `.uid` companion, repairs doc links, and refreshes the area list); include the move, area list, and doc fixes together. |
| New system or reusable module | Update `docs/ARCHITECTURE.md` for its relationships and entry point, and `docs/MODULES.md` for ownership and navigation; prefer `tools/new_area.sh` for a new area. Widen directory-scoped scans to new source roots, or document the exclusion beside the scan. |
| New skill or routing alias | Keep detailed guidance in the skill's `SKILL.md`; add its name, category, summary, description, and routing patterns to `.agents/skills/registry.tsv`, then run `tools/agent_map.sh --sync`. The catalog, frontmatter, and area indexes are generated; do not edit those outputs directly. |
| Module ownership or entry point changed | Update the curated owner notes and key entry points in `docs/MODULES.md`; private helper-file changes do not need catalog entries. Keep `docs/ARCHITECTURE.md` area rows to relationships and entry points. |
| Godot version changed | Bump `.godot-version` only, review version-specific skill guidance and keep examples executable where practical, then run `tools/validate.sh`. |
| Test added | Add `func test_<name>()` to the matching `*Test.gd` suite and rerun that suite. |
| Suite file added | Extend `GameSuite`; hook overrides call `super` first. Validation checks suite wiring. |
| Temp file added in a test | Register it in the suite cleanup list so tests remain isolated; validation checks tracked test files. |
| Input action added | Define it under `[input]` in `project.godot` and read it through InputMap using the action's intent. |
| Code trips an engine warning | Fix the code; warning pins live under `[debug]` in `project.godot`. Validation loads scripts under those warning levels. |
| Shipped file deleted | Delete its `.uid` companion with it. |
| Shipped third-party asset added | Add a `THIRD_PARTY_ASSETS.md` row with source, license, and terms, plus an archived receipt and license copy linked from the row. CC0 needs no archived copy; dev-only material that never ships keeps its license copy beside its files. |
| New mutable global state (`static var`, autoload, singleton) | Give it a reset path and call that from shared test setup when relevant. Validation checks reset coverage for included systems. |
| New locale | Add the `.po` catalog and its `LOCALES` entry in `game/locale_loader.gd`; update the translation template for changed source strings. Validation checks translation coverage. |
| Export preset added | Keep dev-only paths excluded where appropriate; validation checks this template's preset contract. |
| Tool script added | Add or update a short `tools/README.md` entry when it is a maintained contributor entry point. The helper and validation-stage inventory is intentionally not duplicated there. |
| Steam build file edited | Keep `steam/*.vdf` tokens and values in agreement, update `steam/README.md`, and use forward slashes in VDF paths. Validation checks Steam structure. |

For a new area, use `tools/new_area.sh` to update the registry and regenerate
the architecture table and `docs/areas.json`. For a changed area or route,
edit `.agents/skills/registry.tsv` and run `tools/agent_map.sh --sync`;
`--check-generated` reports drift. Update `docs/MODULES.md` when a change
affects ownership, navigation, or a reusable entry point; it is a curated map,
not an inventory of every helper. Avoid near-duplicate README sections;
cross-link instead.

## Scope of these rules

These rules have three scopes:

- **Shared safeguards** protect correctness, reproducibility, licensing, or
  release integrity. Keep the ones relevant to the project.
- **House-style defaults** make this template consistent and easier to
  maintain. They are not universal Godot rules; a derived project may change
  them when another clear convention better fits its team.
- **Included-system contracts** apply only while that starter system remains.
  When replacing or removing it, update or remove its tests, documentation, and
  checks as appropriate.

Validation stages enforce this template's choices. Adapt stages that no
longer match a derived project's code instead of adding broad bypasses. A
specific, local rationale is useful when a retained rule has an intentional
exception.

## Project guardrails

### Project values and engine

- The project ships with `<PROJECT_NAME>`, `<BUNDLE_ID>`, `<AUTHOR_NAME>`,
  `<AUTHOR_EMAIL>`, and `<YEAR>` tokens. Their carriers are `project.godot`,
  `export_presets.cfg`, `README.md`, `COPYRIGHT.md`,
  `THIRD_PARTY_ASSETS.md`, `i18n/game.pot`, `i18n/game_pl.po`, and
  `GAME_LICENSE`. Fill them when starting a project; never ship a token.
- Keep token spelling exact. The `<STEAM_APP_ID>` and `<STEAM_DEPOT_*>` family
  is handled separately; see `steam/README.md`.
- `LICENSE` covers the template with fixed identity. `GAME_LICENSE` covers the
  finished game and takes project metadata tokens.
- Target the exact Godot release in `.godot-version`, never
  `latest`. `tools/check_godot_update.sh` reports newer stable releases without
  changing the pin. The main scene is `scenes/main.tscn`.
- Display, stretch, MSAA, font, physics, and rendering choices belong to each
  project in `project.godot`, never in the template or tests.
- Use InputMap actions for gameplay controls players should be able to remap.
  Fixed controls or physical-key semantics may use a direct keycode; put a
  standalone `# input-action-exception: <reason>` comment immediately above
  that use so the template check distinguishes an intentional choice from an
  accidental hardcoded control.
  Define new remappable actions under `[input]` and reference them through
  owner `*_ACTION` constants.
- Follow [docs/STYLE.md](STYLE.md) for GDScript conventions. Engine-specific
  rules: enum-typed values take the enum type (for example
  `-> Input.MouseMode`), never `int`; integer math stays explicit; type-guard
  JSON-parsed `Variant` values before calling `float()` or `int()`; after an
  `is` test, bind with `as` before reading members.

### Shipped code and assets

- Never edit vendored third-party code under `addons/` except as a deliberate
  addon upgrade with its own test evidence and review.
- Shipped code never references dev-only addon globals statically.
  `scenes/main.gd` loads them dynamically on debug builds only; boundary
  declarations stay engine-typed (never addon types or untyped), and production
  presets exclude dev-only paths. The `export presets` stage checks the full list.
- Use `get_node_or_null` for optional or dynamic paths and handle null. For
  required scene children, prefer explicit `$`/`%` references or check a
  nullable lookup and fail early with a clear error. The `node lookup` check
  rejects dynamic `get_node()` calls because a missing path crashes at runtime.
  Test drivers fail loudly. Guard nullable resource parameters at shared
  builders, and assert test spawner `load()` results.
- An `await` across frames revalidates freed nodes after resuming. Dump samplers
  return an `err` line rather than propagating errors.
- When a scene ships with a code-built fallback, the code owns the layout and
  the `.tscn` stays a thin host.
- Keep `@export String` defaults on one line so translation coverage can find
  them. Keep `.godot-bin` and other required-but-untracked records out of commits.
- Treat performance as a requirement when a measured budget or observed
  problem calls for it. Measure before optimizing; load the
  `performance-optimization` skill when relevant.
- Every Godot invocation in tool scripts runs under a timeout
  (`timeout`/`gtimeout`); all hosts fail closed if neither is available.
  Every `mktemp` and `.tmp`
  rewrite has a cleanup trap. Exception: `tools/godot_bin.sh`'s
  `godot_temp_home` must survive stage-local traps for the Godot run; the OS
  purges it.

### System conventions

- These conventions protect systems included in this template; they are not
  universal Godot requirements. Validation checks them while those systems
  remain included; revise or remove the checks when replacing a system.
- When using the included localization pipeline, user-facing strings use
  `tr()` and have a literal in `i18n/game.pot`.
- Every shipped third-party asset has a `THIRD_PARTY_ASSETS.md` row with source,
  license, and terms, plus an archived receipt and license copy. CC0 needs no
  archived copy; dev-only material keeps its license copy beside its files.
- Skills are self-contained in `.agents/skills/<skill>/SKILL.md`; directory
  names match frontmatter, and every skill is listed in
  `.agents/skills/README.md`. Cross-skill pointers must resolve.
- The included UI starter consists of `ButtonBase` and the theme values it
  uses; it is optional. Build other UI structure to fit the game rather than
  treating this template as a required design system.
- Verify Godot API questions against
  [the official Godot documentation](https://docs.godotengine.org/en/stable/)
  instead of guessing.

## Tests and verification details

- Tests extend `tests/game_suite.gd`; shared per-test data belongs in
  `tests/game_fixture.gd`. Hook overrides call `super` first.
- Test bodies run straight through: assert setup state instead of returning.
  Track every created Node through `spawn_node`; keep tests independent and
  machine-agnostic (forced locale, temp paths).
- Assert relations and failure outputs, not copied literals. Never duplicate a
  `tools/validate.sh` stage in a suite or print `SKIP` lines for display-only
  checks.
- Add focused regression tests for a fixed bug when the behavior can be tested
  reliably. Protect boot and the documented behavior of systems the project
  actually includes; persistence, settings, and other game-specific behavior
  need tests when that game implements them. Avoid snapshots and arbitrary
  pixel, copy, focus-order, or value assertions. Prefer semantic relationships
  over fixed geometry. A flagship visual, layout, or affordance assertion is
  the documented exception and says `Flagship` at the assert.
- Never assert a label against its own source function; assert live copy or
  document the wiring check. Resolve locales and actions through their owner
  constants (`LocaleLoader.*`, `*_ACTION`, or test-local probe constants).
  InputMap probe helpers snapshot erased bindings and restore them.
- GdUnit4 `is_equal` is type-strict: wrap the expected side with `float()` or
  `int()` when types may differ.
- Throwaway headless scripts (`--script` with `extends SceneTree`) never
  `await` in `_initialize()`; count frames in `_process()` and `return true`
  to quit. After adding `class_name`, rerun `--import` before testing.
- Diagnose failures from the GdUnit4 report first; register missing game state
  with `DebugProvider.register_section()`.
- Label verification with its environment: copy the environment label line the
  entries print (binary, pin, revision, checkout root).

## Reviews and permissions

- For high-impact changes, state the goal, files, and validation before coding,
  then wait for approval. High-impact work includes architecture or public
  contract changes, persistent-data migrations, broad deletion or moves, and
  changes that affect publishing or release. A routine cohesive code-and-test
  fix does not need a separate approval solely because it spans files.
- Review changes using [docs/REVIEW.md](REVIEW.md). It defines review scope,
  evidence, severity, and when to request a review.
- Default permissions cover reads, router lookups, validation runs, and
  working-tree edits. Ask before pushing, publishing, deleting or moving files
  outside the task, touching `addons/` or version pins, or changing the machine
  (installs, hooks, shell config).
- Parallel agents each get their own provisioned checkout: run
  `tools/bootstrap.sh --godot-bin` once there, never write outside it, and
  merge through the usual review process.
