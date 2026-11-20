---
name: godot-input-handling
description: >
  InputMap actions in Godot 4.7: keyboard, mouse, and gamepad through actions
  only, echo discipline, physics-tied buffering, persisted rebinding, radial
  deadzones, glyph prompts, and hold-vs-toggle accessibility. Use when wiring
  gameplay input, rebindable controls, or multi-device prompts. Not for the
  `console_toggle` action, native LineEdit editing, or HUD layout.
---

# Input handling

Every gameplay input goes through a named InputMap action. No hardcoded keycodes
in game code: bind physical keys (and buttons, and stick directions) to actions
in `project.godot`, then read the actions. Prerequisites: a Godot 4.7 project; you will declare the actions in `project.godot`.

## When to use

- Wiring movement, jumping, attacking, or menus to keyboard, mouse, and gamepad.
- Rebindable controls with persistence across sessions.
- Input buffering for jumps, dashes, and combos; analog deadzones; per-device prompts.
- Hold-vs-toggle and other input accessibility options.

**Not this skill:** the `console_toggle` action (already in this template's
`project.godot`); text editing, which rides native `LineEdit` behavior; HUD
layout (this template's `ui/` design system; outside this repo, your own UI code).

## Core workflow

1. **Declare actions in `project.godot`.** One action per verb (`move_left`,
   `jump`, `attack`, `pause`), each with its keyboard, mouse, and gamepad
   bindings as `InputEventKey` (physical keycode, like the template's
   `console_toggle`), `InputEventMouseButton`, or `InputEventJoypadButton`.
   Never read `KEY_*` constants in gameplay code.
2. **Read gameplay in `_unhandled_input`.** The engine offers unhandled input
   only to nodes the GUI did not consume, so menus and buttons win over
   gameplay automatically. The dev console uses the same entry
   points for the same reason.
3. **Drop echo on gameplay keys.** Held keys repeat `pressed` events with echo
   set. `event.is_action_pressed("x")` already ignores key echo by default
   (`allow_echo = false`), so it needs no extra guard. Check `InputEventKey.echo`
   directly only when testing events or passing `allow_echo = true`; let the UI
   keep native echo travel.
4. **Buffer time-critical presses.** Note the press in `_unhandled_input`,
   consume it in `_physics_process` with a short real-time expiry in
   milliseconds so the window means the same at any frame rate.
5. **Persist keyboard rebinds as keycodes, not events.** Engine event objects do
   not belong in a ConfigFile; store physical keycodes and rebuild keyboard
   events on boot. Persist other device event types separately if they are
   rebindable (pattern 2).
6. **Treat sticks as vectors.** Apply a radial deadzone before playing the
   deflection, so drift dies and full deflection stays full. Show the glyphs
   (button icons) for the device that was used last, refreshed from real input,
   and route prompt copy through `tr()`, adding each literal to `i18n/game.pot`
   (in this template; outside it, your own translation catalog).
7. **Accessibility is a setting the mechanic reads.** Hold-vs-toggle, reduced
   motion response, and similar options live in game settings; mechanics branch
   on them instead of hardcoding one behavior.

## Patterns

### 1. Echo-safe physics-tied buffer

```gdscript
extends RefCounted
## One buffered press with a short real-time expiry. Note it in
## `_unhandled_input`, consume it in `_physics_process`.

var _expiry_msec := 0


## Remembers a press for `window_msec` more milliseconds.
func note_pressed(window_msec: int = 120) -> void:
	_expiry_msec = Time.get_ticks_msec() + window_msec


## True once per noted press, then disarms.
func consume() -> bool:
	if Time.get_ticks_msec() <= _expiry_msec:
		_expiry_msec = 0
		return true
	return false
```

```gdscript
# jump_buffer is one InputBuffer per action, held as a member.
func _unhandled_input(input_event: InputEvent) -> void:
	# is_action_pressed ignores key echo by default (allow_echo = false).
	if input_event.is_action_pressed("jump"):
		jump_buffer.note_pressed()


func _physics_process(_delta: float) -> void:
	if jump_buffer.consume() and is_on_floor():
		velocity.y = jump_velocity
```

### 2. Rebind UI with ConfigFile persistence

```gdscript
const REBINDS_PATH := "user://input_rebinds.cfg"

## Stores one physical keycode per keyboard binding so rebinds survive restarts.
## Engine events never enter the ConfigFile; keycodes do. Return the save error
## so callers can report persistence failures.
static func save_binds(bound_actions: Array[StringName]) -> Error:
	var config := ConfigFile.new()
	for action_name in bound_actions:
		var codes: Array[int] = []
		for input_event in InputMap.action_get_events(action_name):
			if input_event is InputEventKey:
				codes.append((input_event as InputEventKey).physical_keycode)
		config.set_value("binds", action_name, codes)
	return config.save(REBINDS_PATH)


## Rebuilds the bindings saved above; a missing file means defaults stand.
## Returns other load errors so callers can report them.
static func load_binds(bound_actions: Array[StringName]) -> Error:
	var config := ConfigFile.new()
	var load_error := config.load(REBINDS_PATH)
	if load_error == ERR_FILE_NOT_FOUND:
		return OK
	if load_error != OK:
		return load_error
	for action_name in bound_actions:
		var stored_codes: Variant = config.get_value("binds", action_name, [])
		if not (stored_codes is Array):
			continue
		var codes: Array[int] = []
		for stored_code in stored_codes:
			if stored_code is int:
				codes.append(stored_code)
		if codes.is_empty():
			continue
		# Replace keyboard bindings only; mouse and controller events stay intact.
		for existing_event in InputMap.action_get_events(action_name):
			if existing_event is InputEventKey:
				InputMap.action_erase_event(action_name, existing_event)
		for code in codes:
			var rebound := InputEventKey.new()
			rebound.physical_keycode = code
			InputMap.action_add_event(action_name, rebound)
	return OK
```

### 3. Radial deadzone that keeps full deflection

```gdscript
## Rescales the stick vector so drift dies and the rim stays full deflection.
static func radial_deadzone(raw_stick: Vector2, deadzone := 0.15) -> Vector2:
	var length := raw_stick.length()
	if length <= deadzone:
		return Vector2.ZERO
	return raw_stick.normalized() * minf(1.0, (length - deadzone) / (1.0 - deadzone))
```

Build the stick vector from actions or raw `Input.get_joy_axis` pairs, then run
it through the deadzone before playing it.

### 4. Glyph prompts follow the last device

Track the family of the last real input event in `_input` (which sees everything
before the GUI consumes it): joypad button or motion means gamepad, key or
mouse button means keyboard. Pick the prompt copy from that family and route it
through `tr()`, adding each literal to `i18n/game.pot` (in this template; outside it, your own translation catalog).

## Gotchas

- **Echo double-fires** only when passing `allow_echo = true` or testing
  `InputEventKey` directly; default `is_action_pressed` already ignores echo.
  The UI keeps native echo.
- **Default `ui_*` actions collide.** `ui_accept`, `ui_cancel`, and friends exist
  in every project; the console uses `ui_cancel` and `ui_text_submit` itself.
  Name game actions distinctly and check the overlap before binding Enter, Esc,
  or Space twice.
- **Joypad that leaves mid-play.** Poll `Input.get_connected_joypads()` when it
  matters and listen for `Input.joy_connection_changed` to pause or fall back
  to keyboard instead of reading a dead stick.
- **Full-screen UI eats gameplay input.** A Control with `mouse_filter` set to
  stop (the default) consumes clicks before `_unhandled_input`; gameplay
  beneath an invisible full-rect panel starves silently.
- **Persisting events instead of keycodes.** `ConfigFile` cannot round-trip
  engine objects; store the physical keycodes and rebuild the events.
- **Mapped versus physical keycodes.** Physical positions survive layout
  changes; mapped labels follow them. Pick per binding and document the choice:
  this template's project binds `console_toggle` by physical key.
- **Desktop-first bindings with no touch plan.** Touch needs its own actions
  (`InputEventScreenTouch`, drags) and UI-sized hit areas, not leftovers from
  the mouse scheme.

## Related skills

- `godot-gdscript-headless-testing`: drive input in suites through
  `Input.parse_input_event`, like its press and release helpers do.
- `godot-animation`: tween-driven UI motion for prompts and menus.
- `godot-ui-control`: the buttons and rows the rebind UI is built from.

## Version notes

- Godot 4.7 `InputMap`: `add_action`, `action_erase_events`, `action_add_event`,
  `action_get_events`, `erase_action` (all verified headless on 4.7.2).
- `InputEventKey.echo` and `is_echo()` exist;
  `Input.joy_connection_changed` exists; physical keycodes round-trip through
  `ConfigFile` as ints (all verified headless on 4.7.2).
