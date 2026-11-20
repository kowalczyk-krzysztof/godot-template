# <PROJECT_NAME>

A general-purpose Godot 4 project shell. It pins the engine release in
`.godot-version`; choose the renderer and other project settings to suit your game.

## Quickstart

1. Run setup from the project root. It records an installed Godot binary,
   installs the pre-push hook, and walks through project metadata.

   ```bash
   ./setup.sh
   ```

   Setup does not install Godot or Python packages. To fill metadata without prompts, run:

   ```bash
   tools/bootstrap.sh "Demo Game" "com.example.demo" "A U Thor" "a@example.com" "2026"
   ```

2. Run all validation checks:

   ```bash
   tools/validate.sh
   ```

   This checks the pinned engine, imports and tests, and validates the
   template's code, documentation, exports, and included systems. It requires Python 3 with pip and the `gdtoolkit` version recorded in
   `.gdtoolkit-version`; install it with:

   ```bash
   python3 -m pip install "gdtoolkit==$(tr -d '[:space:]' < .gdtoolkit-version)"
   ```

3. Open this folder with the pinned Godot release and press Play.

## Validation and CI

Pushes, pull requests, and manual workflow runs execute all validation stages on `ubuntu-latest`. The pre-push hook runs the same checks. Use
`tools/validate.sh --list` for the live stage inventory and
`tools/validate.sh --stage <name>` for an intentional focused local check.

## Template scope

The runnable baseline is GDScript, including:

- A minimal main-scene shell that starts a background music loop, with project tests, validation, localization, and a debug-only console (use `` ` `` to toggle console visibility on/off).
- An audio manager with sample music and click assets. The music starts automatically.
- One shared UI component, `ButtonBase` and the basics of a HUD design system.
- SteamPipe build files and the read-only VDF checker.

## Your first scene

Build your game under `scenes/main.tscn` or beside it, then instance it from your main scene script. The `godot-nodes-scenes` skill covers scene composition and `instantiate()`; `godot-gdscript` covers the language basics.

## Developing and contributing

For AI-assisted work, `tools/agent_map.sh <keyword>` finds the owning area and primary skill. Use `tools/test.sh --suite <Name>` or `tools/validate.sh --stage <name>` for focused checks. Read [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md) for change follow-ups, [docs/STYLE.md](docs/STYLE.md) for optional project code conventions guidelines, and [docs/REVIEW.md](docs/REVIEW.md) for review guidance.

To add a new system area, run `tools/new_area.sh` with its name and entry
files. The script updates the registry, generated architecture and area
indexes, and module-map skeleton.

## Licensing

- `LICENSE` covers this template.
- `GAME_LICENSE` covers your finished game and is populated from project
  metadata during setup.

Modify `GAME_LICENSE` as needed.
