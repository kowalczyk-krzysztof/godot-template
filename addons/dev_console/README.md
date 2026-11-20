# Dev Console (v0.0.1)

A dev-only debug console for Godot games. Register your commands and
toggle the panel with the `` ` `` key in debug builds. The addon imports
nothing from your game, so it works unchanged in any project. Leave the
plugin disabled in the editor: the game loads the console at runtime.

## Files

- `console.gd` (`class_name Console`): the coordinator. Call
  `register_console` to create it (see below) and `is_open` to check
  whether the panel is open; everything else is internal.
- `history/console_history.gd` (`class_name ConsoleHistory`): messages,
  UP/DOWN recall, and the saved copy that survives scene changes.
- `suggest/console_suggest.gd` (`class_name ConsoleSuggest`): slash
  completions.
- `render/console_render.gd` (`class_name ConsoleRender`): text rendering,
  row styles, and tints; palette hex strings are cached from the tuning colors.
- `console_command.gd` (`class_name ConsoleCommand`): one named command
  plus its handler. Handlers take the split command parts
  (`PackedStringArray`) and return output lines (`Array[String]`), or a
  Dictionary with an `err` entry to report a failure inline (see the
  `ERROR_KEY` docblock). Each record also carries the description shown
  in completions and a pretty-print flag; set the flag only for output
  that reads better grouped into sections.
- `console_tuning.gd` (`class_name ConsoleTuning`): the toggle key,
  panel geometry, layer, caps, and all colors. Edit values here, not in
  the logic.
- `settle/console_settle.gd` (`class_name ConsoleSettle`): runs one
  callback after N process frames, then disconnects. Used for scroll
  settling.
- `console.tscn`: the panel scene (message list, completion list,
  input). `Console.new()` without the scene builds the same layout in
  code.
- `plugin.cfg`: addon manifest (name, description, author, version,
  script entry). This file owns the version number.
- `plugin.gd`: inert editor stub. Never enable it in `project.godot`.

## Registering

```gdscript
var game_console: Console = Console.register_console(
    self,
    GameCommands.build(),
    ConsoleTuning.DEFAULT_TOGGLE_KEY,
    ConsoleTuning.DEFAULT_PANEL_OFFSETS,
)
if game_console != null:
    game_console.name = "DebugConsole"
```

Write a `build()` function that returns `Array[ConsoleCommand]` and
pass the list in. If you exclude the addon from exports, make the same
call through `load()` and skip silently when the files are absent.

- `host`: the parent for the console layer. Registering twice updates
  the existing console; the first toggle key wins.
- `commands`: `Array[ConsoleCommand]`. Your game's handlers; the
  console calls them by name and shows what they return.
- `toggle_key` (default `` ` ``): used for the `console_toggle` action
  only when it has no bindings yet.
- `panel_offsets` (default bottom-left `Vector4(16, -261, 520, -16)`):
  left, top, right, bottom offsets under the bottom-left anchor.
- Returns `null` in release builds, for a null or freed host, or when
  the scene file is missing.

`/clear` is built in and empties the messages; recall survives it.
Unknown commands echo back with no output.

## Behavior

History survives scene changes, and `/clear` wipes it. `/` lists your
commands, UP and DOWN move through past input or the open list, Enter
sends, and ESC hides the list or drops focus.

Opening the panel focuses the input, and submitting hands focus
straight back. TAB refocuses the input while the panel is open. Ctrl+A
selects the newest message and Ctrl+C copies it; otherwise both keys
work as normal.

Nothing is preselected: the first DOWN highlights the first
suggestion, the first UP the last. Enter sends the highlight, drilling
into sub-commands one level at a time.

Output starting with `ok:`, `warn:`, or `err:` shows in the matching
color. Commands with the pretty-print flag show grouped sections
instead of flat lines.

## Exporting

Exclude the addon from production bundles:

```ini
exclude_filter="...,addons/dev_console/*"
```

## Testing in this template

Run `tools/test.sh --suite ConsoleTest` from the project root to exercise
console registration, re-registration, and command dispatch. The shared test
base clears persisted console history before each test so cases remain
independent.
