# Save formats and validation

When JSON stops being enough, what to check on every load, where each platform
keeps saves, and what belongs on disk versus recomputed at load.

## Staying on JSON versus moving on

Start with JSON: readable, diffable, and migrations stay small. Consider a
binary or packed format only for a measured reason, large state or
perf-critical loads, and keep the migration story first: whatever the bytes
look like, parse them into the same canonical Dictionary the JSON path uses,
so migrations and validation never learn a second shape.

## Load-time validation checklist

- Required keys present; types correct (string versus number versus bool).
- Numbers within sane ranges (no NaN, not-a-number, or infinities, indices in bounds).
- Enum and id values still exist in current content. An item id removed by a
  patch substitutes a default or drops the entry; it never crashes the load.
- Cross-references resolve (a quest id points at a known quest).
- On any failure: log it, fall back to the backup, and if nothing loads, fail
  loudly to the player rather than starting a broken game.

## Where saves live

Write to the per-user folder the engine gives you, never next to the
executable:

- **Godot 4.7** `user://`: Windows `%APPDATA%\Godot\app_userdata\[project]`,
  macOS `~/Library/Application Support/Godot/app_userdata/[project]`, Linux
  `~/.local/share/godot/app_userdata/[project]`. Turn on
  `application/config/use_custom_user_dir` (optionally with
  `custom_user_dir_name`) before shipping if the default path must change,
  because changing it later moves every player's saves. Web exports keep
  `user://` in the browser's IndexedDB.
- **Consoles and mobile** have platform save APIs with their own storage
  limits and certification rules; follow the platform documentation rather
  than raw file paths there.

**Steam Cloud.** Syncs the Auto-Cloud roots configured in Steamworks after the
game exits and before the next launch; quotas and Cross-Platform OS settings
belong in the app admin panel first. Keep the `.tmp` file out of the synced
pattern. See `steam-publish` for the setup pages.

## What to store versus recompute

- **Store** authoritative, non-derivable state: choices, unlocked flags, RNG
  (random number generator) seed, inventory, positions.
- **Recompute** derived data on load: full stat tables from base plus
  modifiers, procedural maps from the seed. Saving derived data invites desync
  when the formula changes in a patch, and bloats the file.
