---
name: godot-camera-systems
description: >
  Follow cameras in Godot 4.7: smoothing, deadzones via drag margins,
  look-ahead that leaves the shake offset alone, limits, and
  single-active-camera transitions. Use for 2D follow, platformer cameras,
  SpringArm3D third-person, or camera swaps. Not for shake juice (game-feel),
  HUD layout (this template's ui/ design system; outside this repo, your own
  UI code), or tween APIs (godot-animation).
---

# Camera systems

Own the frame: where the camera sits, how it follows, and how it hands off.
Shake lives in `game-feel`; this skill never writes shake itself. Prerequisites: a Godot 4.7 scene with a camera to configure.

## When to use

- A 2D camera that follows the player with smoothing, deadzones, look-ahead, or limits.
- A 3D third-person rig that must not clip through walls (SpringArm3D with a mask).
- Swapping between cameras (cutscenes, rooms, split states) with exactly one active.

**Not this skill:** screen shake, hit-stop, and trauma (`game-feel` owns the shake
offset); HUD layout and safe-area framing (this template's `ui/`
design system; outside this repo, your own UI code); tween and AnimationPlayer
APIs (`godot-animation`).

## Core workflow

1. **Pick the rig.** Fixed camera, follow camera, SpringArm3D third-person, or
   several cameras with exactly one active. Only one camera drives a viewport
   at a time; a second enabled camera fights the first.
2. **Smooth the follow, don't snap it.** Turn on `position_smoothing_enabled`
   and tune `position_smoothing_speed` (pixels per second, default 5.0), or lerp
   manually in `_process` when the curve needs shaping.
3. **Deadzones and look-ahead without touching `offset`.** `offset` is the shake
   channel: `game-feel` writes it and every effect decays back to zero. Framing
   lives in the follow position instead: enable the drag margins for a
   platformer deadzone, and lead the target with a `lead` vector the player
   controller writes each frame. (`drag_*_offset` only seeds the starting
   offset; the engine does not keep it updated while dragging.)
4. **Clamp the world.** Set the four `limit_*` bounds and turn on
   `limit_smoothed` (it only works while position smoothing is on).
   Read `get_screen_center_position()` when asserting where the camera looks:
   `global_position` ignores smoothing and limits. Know that `offset` can push
   the view past the limits; that is shake territory, not a framing bug.
5. **Hand off cleanly.** Teleports, room changes, and target swaps call
   `reset_smoothing()` first or the smoothing chases across the cut. Swap
   cameras with `make_current()` on the incoming one; fade through a UI layer
   if the cut needs softening.
6. **Verify both halves.** Headless suites assert the wiring (limits set,
   exactly one camera enabled, smoothing flags on). A display session proves
   the feel, plus the shake cross-check: with `game-feel` active, `offset`
   returns to exactly zero after every event.

## Patterns

### 1. Follow camera with a lead vector

```gdscript
extends Camera2D
## Follow camera. Smoothing and limits come from the editor. Framing comes
## from `lead`, which the player controller writes each frame (for example,
## facing * Vector2(48, 16)). This script never touches `offset`: that
## channel belongs to shake (see `game-feel`).

@export var target_path: NodePath
var lead := Vector2.ZERO


func _process(_delta: float) -> void:
	var target := get_node_or_null(target_path) as Node2D
	if target == null:
		return
	global_position = target.global_position + lead
```

Turn on `position_smoothing_enabled` on the node when the lead changes in steps
(dashing, landing); call `reset_smoothing()` after teleports.

### 2. Platformer deadzone in the editor, no code

`drag_horizontal_enabled` and `drag_vertical_enabled` with margins around 0.2:
the camera holds still while the player moves inside the deadzone, then follows.
`drag_*_offset` seeds the starting offset only.

### 3. SpringArm3D that does not clip

Set `spring_length` to the resting boom length and `collision_mask` to the
world and environment layers only, never the player layer: without a mask the
arm never shortens and the camera sinks into walls.

### 4. One active camera, explicit handoff

Keep a single current camera per viewport. Cutscenes and rooms call
`make_current()` on the incoming camera (after `reset_smoothing()` when the
view jumps); nothing else enables or disables cameras behind the handoff.

## Gotchas

- **Look-ahead written into `offset` fights shake.** Both systems then own one
  channel and the camera never rests. Framing goes in the follow position.
- **`offset` pushes past `limit_*`.** A shake that throws the view outside the
  bounds is working as documented, not a broken clamp.
- **Limit smoothing silently does nothing** unless `position_smoothing_enabled`
  is on alongside it.
- **Following in `_physics_process`.** Manual lerps run in `_process` next to
  the render frames; the engine smoothing already does.
- **Teleporting a smoothed camera** drags a streak across the cut. Reset first.
- **Asserting with `global_position`.** Smoothing and limits move the view away
  from the node transform; tests read `get_screen_center_position()`.

## Related skills

- `game-feel`: shake, hit-stop, and trauma write `camera.offset`; this skill
  owns everything that moves the follow position.
- `godot-3d-essentials`: `Camera3D` node placement, lighting, and environment;
  this skill takes over once the camera is placed.
- `godot-animation`: tweens and AnimationPlayer for scripted moves and zooms.
- `godot-ui-control`: the buttons and rows the camera frames, from this
  template's `ui/` design system (outside this repo: your own UI code).

## Version notes

- Godot 4.7 `Camera2D`: `position_smoothing_enabled` (default false),
  `position_smoothing_speed` (default 5.0 px/s), `drag_*_enabled` and margins
  (default 0.2), `drag_*_offset` (initial only), `limit_*` plus
  `limit_smoothed` (needs position smoothing), `offset` (shake and
  look-around; pushes past limits), `reset_smoothing()`,
  `get_screen_center_position()`
  (<https://docs.godotengine.org/en/stable/classes/class_camera2d.html>).
- One active camera per viewport; swap with `make_current()`.
