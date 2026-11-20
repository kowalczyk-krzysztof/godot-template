# Steam depot staging

Ships the game on Steam following the `steam-publish` skill guide. This folder holds the
SteamPipe (Steam's upload tool) build scripts; the built game copies and SteamPipe logs live in
`steam/content/` and `steam/output/`, which are gitignored and never committed.

## Depot layout

One depot (download package) per desktop OS. Each depot script sets its own `ContentRoot` (the folder Steam uploads) under
`steam/content/`, so the app script stays small:

| Depot script | ContentRoot | Filled from |
| --- | --- | --- |
| `depot_build_windows.vdf` | `content/windows/` | Windows Desktop preset (`.exe` + `.pck`) |
| `depot_build_linux.vdf` | `content/linux/` | Linux preset (binary + `.pck`) |
| `depot_build_macos.vdf` | `content/macos/` | macOS Steam preset (unzip the `.zip`, keep the `.app` bundle) |

The Web preset has no depot: Steam does not take browser builds.

Paths use forward slashes, never backslashes (the checker warns otherwise):
they parse identically on every host and match the table above.

## macOS note

Steam uploads the `.app` bundle itself, never the `.dmg`. The macOS Steam
preset exports the game as a zip: zip works from any host OS
and keeps the executable flag, unlike a bare `.app` exported from Windows.
Unzip it into `content/macos/` so the depot holds the `.app` bundle.
Point the Steam launch option (the command Steam runs to start the game) at the `.app`, not the binary inside it
(a direct binary launch runs as x86_64 on Apple Silicon).

## Workflow

1. Fill the IDs below, then check from the project root:
   `godot --headless --path . --script res://tools/check_steam_vdf.gd -- steam/app_build.vdf --strict`
   must succeed (exit 0) once content is staged (step 2). Until then it reports
   unfilled IDs and missing content as errors; that is the expected first run.
2. Install the export templates for the pinned release first (Editor menu >
   Manage Export Templates; versions must match `.godot-version` exactly),
   then export the desktop presets from the project root:

   ```bash
   godot --headless --export-release "Windows Desktop" build/windows/game.exe
   godot --headless --export-release "Linux" build/linux/game.x86_64
   godot --headless --export-release "macOS Steam" build/macos/game.zip
   ```

   Use the recorded Godot binary (see the project README quickstart) for `godot` above.
   Fill the project placeholders with `tools/bootstrap.sh` first, or the
   outputs carry literal `<PROJECT_NAME>` names. Smoke-test (launch and play for a minute) each build on
   its target before staging. Then stage the
   outputs into `content/<os>/` per the table above (unzip the macOS zip
   so the depot holds the `.app` bundle).
3. Preview, upload, then release to the `beta` test channel and the `default` public channel, following the skill guide. Never commit the App ID
   secrets, the build account password, or `config.vdf`.

## IDs to fill (user provides)

- App ID in `app_build.vdf` (`<STEAM_APP_ID>`).
- One depot ID per depot script (`<STEAM_DEPOT_WINDOWS>`, `<STEAM_DEPOT_LINUX>`,
  `<STEAM_DEPOT_MACOS>`), matching the Depots entries in `app_build.vdf`.
- The Steamworks SDK (Steam's developer tools) location, build account, and App Admin (release settings on the Steam partner site) configuration stay
  outside the repo.
