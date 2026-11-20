---
name: save-systems
description: >
  Save and load for Godot 4.7: versioned JSON snapshots, atomic writes with
  backups, migration chains, slots and throttled autosave, and headless
  round-trip tests through the project test runner. Use for save/load,
  continue buttons, crash-safe writes, or saves that break after a patch. Not
  for the data model itself (godot-resources) or Steam Cloud integration; see
  Valve's [Steam Cloud
  documentation](https://partner.steamgames.com/doc/features/cloud).
---

# Save systems

A save file is a promise to a future build of the game: what is on disk must
still load after a crash mid-write and after the next patch. The data model
itself lives in `godot-resources`; this skill owns the file around it:
what gets written, how writes survive crashes, how old schemas upgrade, and
how tests prove all of it headless. Prerequisites: a Godot 4.7 project with a data model (see `godot-resources`).

## When to use

- Persisting progress: stats, inventory ids, world flags, settings, positions,
  seeds such as `GameFixture.seed_value` (this template's shared fixture; outside this
  repo, your own seed value).
- Save slots, quicksave, autosave, crash-safe writes, backups.
- Old saves failing after a code or content change.

**Not this skill:** the data model you serialize (`godot-resources`) or Steam
Cloud integration; see Valve's [Steam Cloud documentation](https://partner.steamgames.com/doc/features/cloud).

## Core workflow

1. **Fix the canonical shape first.** One Dictionary is the whole contract:
   a `version` integer plus plain data only (numbers, strings, bools, arrays of
   those). Rebuild nodes from that data on load. Live objects, node paths, and
   engine resources never go on disk: a scene refactor must not strand saves.
2. **Stamp every save from day one.** The integer starts at 1 and only moves
   forward through migration functions, one version at a time.
3. **Write so a crash cannot corrupt.** Serialize to a temp file, keep the
   previous good save as `.bak`, then rename into place. A crash leaves the old
   save, the new one, or only the `.bak`; the loader tries the primary first
   and falls back automatically.
4. **Load defensively.** Parse, refuse saves from a newer build with a message,
   migrate older ones step by step, validate ranges and ids, and only then
   apply. On any failure, fall back to the backup; if that fails too, fail
   loudly to the player instead of loading a broken state.
5. **Prove it in the project suite.** Keep a corpus of one real save per
   shipped schema version and load each through the migration chain in
   `tests/` (in this template; outside it, your own test suite) after every
   schema change, plus a round-trip test that writes,
   reloads, truncates, and falls back (pattern 4).

## Patterns

### 1. The canonical snapshot

```gdscript
const SAVE_VERSION := 1

## Builds the on-disk shape from live game state. Everything in the returned
## Dictionary survives JSON; nothing in it references a node or a resource.
func capture_state(
	player_hp: int,
	player_pos: Vector2,
	flags: Dictionary[String, Variant],
	seed_value: int
) -> Dictionary[String, Variant]:
	return {
		"version": SAVE_VERSION,
		"player": {"hp": player_hp, "pos": [player_pos.x, player_pos.y]},
		"flags": flags,
		"seed": seed_value,
	}


## Rebuilds the transform from validated save data and returns the gameplay
## values for the caller to assign. Never `set()` script fields through a base
## engine type: a missing property fails at runtime.
func apply_state(
	data: Dictionary[String, Variant],
	player: Node2D
) -> Dictionary[String, Variant]:
	player.position = Vector2(float(data["player"]["pos"][0]), float(data["player"]["pos"][1]))
	return {
		"hp": int(data["player"]["hp"]),
		"flags": data.get("flags", {}),
		"seed": int(data.get("seed", 0)),
	}
```

### 2. Atomic write with backup

```gdscript
## Writes `data` to `path` so a crash cannot leave a half-written file.
## Returns OK on success, so callers can tell the player when a save fails.
func write_save(path: String, data: Dictionary[String, Variant]) -> Error:
	var tmp_path := path + ".tmp"
	var save_file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if save_file == null:
		return FileAccess.get_open_error()
	if not save_file.store_string(JSON.stringify(data)):
		return ERR_FILE_CANT_WRITE
	save_file.close()
	if FileAccess.file_exists(path):
		var backup_error := DirAccess.rename_absolute(path, path + ".bak")
		if backup_error != OK:
			return backup_error
	return DirAccess.rename_absolute(tmp_path, path)


## Reads the primary save, falling back to its backup. Returns {} when no save
## exists; reports an error and returns null when existing saves are unusable.
func read_save(path: String) -> Variant:
	var found_candidate := false
	var candidates: Array[String] = [path, path + ".bak"]
	for candidate_path: String in candidates:
		if not FileAccess.file_exists(candidate_path):
			continue
		found_candidate = true
		var json_reader := JSON.new()
		if json_reader.parse(FileAccess.get_file_as_string(candidate_path)) != OK:
			continue
		var parsed: Variant = json_reader.data
		if parsed is Dictionary:
			var data := parsed as Dictionary[String, Variant]
			var version: Variant = data.get("version")
			if not (version is int or version is float):
				continue
			data["version"] = int(version)
			return data
	if not found_candidate:
		return {}
	push_error("No valid save or backup found for: " + path)
	return null
```

Callers must treat `null` as an unrecoverable load error and show an actionable
message; do not silently start a new game or overwrite the save. An empty
Dictionary means no save exists yet.

### 3. Migrations as small pure functions

```gdscript
# Each migration takes one schema version to the next and nothing else.
# Keep every migration forever: deleting one strands every save on that version.
func migrate_v1_to_v2(
	old_save: Dictionary[String, Variant]
) -> Dictionary[String, Variant]:
	var migrated: Dictionary[String, Variant] = old_save.duplicate(true)
	if int(old_save.get("met_guard", 0)) == 1:
		migrated["flags"] = {"met_guard": true}
	else:
		migrated["flags"] = {}
	migrated["version"] = 2
	return migrated
```

Drive them in a loop from the stamped version up to `SAVE_VERSION`, then run
the load-time validation (see `references/save-formats-and-validation.md`).

### 4. Round-trip and corruption test in this template's project suite (outside it: your own test harness)

```gdscript
extends GameSuite

## Temp files this suite owns; list every save so before_test clears leftovers.
const SAVE_TEMP_FILES: Array[String] = ["test_roundtrip.json"]

func before_test() -> void:
	super.before_test()
	clear_temp_files(SAVE_TEMP_FILES)


func test_recovers_from_truncation() -> void:
	var save_path := temp_path(SAVE_TEMP_FILES[0])
	var first_data: Dictionary[String, Variant] = {
		"version": 1,
		"player": {"hp": 7, "pos": [1.5, -2.0]},
		"flags": {},
	}
	var second_data: Dictionary[String, Variant] = {
		"version": 1,
		"player": {"hp": 9, "pos": [1.5, -2.0]},
		"flags": {},
	}
	assert_int(SaveStore.write_save(save_path, first_data)).is_equal(OK)
	assert_int(SaveStore.write_save(save_path, second_data)).is_equal(OK)
	var loaded: Variant = SaveStore.read_save(save_path)
	assert_bool(loaded is Dictionary).is_true()
	var loaded_data := loaded as Dictionary[String, Variant]
	assert_int(int(loaded_data.get("version", -1))).is_equal(1)
	var loaded_player := loaded_data.get("player") as Dictionary[String, Variant]
	assert_float(float(loaded_player.get("hp", -1))).is_equal(9.0)

	assert_bool(write_text_file(save_path, "{\"version\": 1, \"pla")).is_true()

	var recovered: Variant = SaveStore.read_save(save_path)
	assert_bool(recovered is Dictionary).is_true()
	var recovered_data := recovered as Dictionary[String, Variant]
	var recovered_player := recovered_data.get("player") as Dictionary[String, Variant]
	assert_float(float(recovered_player.get("hp", -1))).is_equal(7.0)
```

Point the corpus test at one real save per shipped version and run every one
through the migration chain after each schema change.

### 5. Slots and throttled autosave

```gdscript
const SLOT_PATH := "user://save_%d.json"      # manual slots, one file each
const AUTOSAVE_PATH := "user://autosave.json"  # its own slot, never a manual one
var _autosave_cooldown := 0.0

func autosave_if_due(delta: float, snapshot: Dictionary) -> void:
	_autosave_cooldown -= delta
	if _autosave_cooldown > 0.0:
		return
	_autosave_cooldown = 60.0
	write_save(AUTOSAVE_PATH, snapshot)   # also call this at checkpoints
```

Autosave at safe boundaries (checkpoint reached, level changed), never
mid-combat and never into a manual slot.

## Gotchas

- **No version field.** The first patch turns every existing save into guesswork.
- **Node paths or engine objects on disk.** Saving either ties saves to scene
  structure; a rename breaks every old save. Save ids and numbers instead.
- **In-place writes.** A crash or power cut mid-write leaves a truncated file
  and destroys the player's progress. Temp file plus `.bak`, always.
- **Godot JSON numbers load as floats.** A stamped `3` comes back `3.0`, so
  convert with `int()` before comparing versions, store large ids as strings,
  and compare fields rather than whole Dictionaries in tests.
- **`JSON.parse_string` on a corrupt file** logs an engine error and returns
  `null`. Use a `JSON` instance with `parse()` when the player or the log
  needs the error line.
- **Loading objects from save files.** `str_to_var` or `get_var` with objects
  allowed, a `ConfigFile` holding objects, or a `ResourceLoader` call on a
  player-swappable `.tres` runs that object's script during the load. Saves get
  shared online; keep them plain data.
- **Locales and hand-built formats.** Hand-rolled text can write comma decimals
  in some locales. The engine JSON writer is locale-invariant.
- **Saving next to the executable.** Often read-only, and replaced by updates.
  Use the engine's per-user folder (see the reference).
- **Trusting client saves.** A local save is player-controlled; never use it as
  the authority for multiplayer or economy state.

## References

- `references/save-formats-and-validation.md`: when to stay on JSON versus
  moving to binary, the load-time validation checklist, per-platform save
  folders, and what to store versus recompute.

## Related skills

- `godot-resources`: the data model the save snapshot is built from.
- Steam Cloud configuration and game integration: follow Valve's
  [Steam Cloud documentation](https://partner.steamgames.com/doc/features/cloud).
- `godot-gdscript-headless-testing`: running the round-trip and corpus checks
  headless through the project runner.

## Version notes

- Godot 4.7: `FileAccess.store_string` returns `bool`;
  `JSON.from_native` and `JSON.to_native` exist for wrapping states that need
  exact types back. Web exports persist `user://` in the browser's IndexedDB
  (built-in local storage).
