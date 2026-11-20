---
name: game-feel
description: >
  Juice for a working mechanic in Godot 4.7: trauma shake that owns only the
  camera offset, overlapping-safe hit-stop, squash-and-stretch pops, flash,
  knockback, and number pops, plus accessibility toggles. Use when hits,
  jumps, or pickups work but feel flat. Not for camera follow and framing
  (godot-camera-systems), tween APIs (godot-animation), or HUD layout.
---

# Game feel

Juice answers the player's action: a brief exaggerated reaction, fired on a
discrete event, that changes nothing about the simulation. Screen shake moves
pixels, hit-stop slows time; neither moves bodies or stalls gameplay logic.
Build one bundle per event so the whole game stays proportional. Prerequisites: a Godot 4.7 project with a working mechanic that signals discrete events.

## When to use

- A hit, jump, landing, dash, pickup, death, or button press works but feels weak.
- Adding or tuning shake, hit-stop, easing, squash and stretch, flash,
  knockback, or number pops.
- Deciding how much juice is enough, and shipping reduce-shake and reduce-flash
  options from day one.

**Not this skill:** camera follow, deadzones, and look-ahead, which own the
follow position (`godot-camera-systems` and only lend this skill the shake
offset); tween and particle node APIs (`godot-animation`); HUD layout (this
template's `ui/` design system; outside this repo, your own UI code).

## Core workflow

1. **Hook discrete events.** Juice attaches to moments (`hit`, `landed`,
   `picked_up`, `died`). If the mechanic emits none, add signals first; never
   poll for them.
2. **Compose one bundle per event.** Pick two or three channels from the menu
   below (sound plus shake plus one visual is a solid default), fire them from
   a single `feedback(event)` call, and tune the bundle as a unit.
3. **Ease every moving value.** Overshoot for pops, ease-out for settling,
   ease-in only for anticipation. Nothing moves linearly and nothing stops dead
   unless the stop itself is the effect.
4. **Decide what runs during hit-stop.** Time scale slows delta-driven code and
   tweens unless you call `tween.set_ignore_time_scale(true)`. The shake decay
   keeps real time only because it divides delta by `Engine.time_scale`; the
   frozen pose itself holds still.
5. **Ship the toggles with the feature.** Shake strength as a 0–100 % setting,
   reduce-flash, and reduced camera motion belong in the options menu from the
   start, not as a later patch.
6. **Verify in two passes.** Headless asserts pin the invariants (time scale
   restored, trauma at zero, every scale back at rest). Then a person plays it:
   the hit must read, nothing may nauseate, and input must still register
   through freezes.

## Patterns

### 1. Trauma shake that owns only the offset

```gdscript
extends Camera2D
## Trauma shake. Writes only `offset`, so it composes with any follow logic
## (see `godot-camera-systems`) and always decays back to exactly zero.

var _trauma := 0.0
var _angle := 0.0
@export var decay_per_second := 1.4
@export var max_offset := Vector2(14.0, 10.0)
@export var strength := 1.0   # player setting, 0.0 to 1.0


## Adds trauma in 0..1. Hits add; they never reset it.
func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func _process(delta: float) -> void:
	if _trauma <= 0.0:
		return
	var real_dt := delta / maxf(Engine.time_scale, 0.0001)
	_trauma = maxf(_trauma - decay_per_second * real_dt, 0.0)
	var shake := _trauma * _trauma * strength
	# A slow random walk reads as an earthquake; a fresh random offset every
	# frame reads as static. The angle integrates, so motion stays smooth.
	_angle += randf_range(-2.4, 2.4) * real_dt * 8.0
	offset = Vector2(cos(_angle), sin(_angle)) * max_offset * shake
	if _trauma == 0.0:
		offset = Vector2.ZERO
```

### 1b. Trauma shake for Camera3D

The 3D twin of pattern 1: same trauma API, but it writes the camera's frustum offsets instead of a 2D offset.

```gdscript
extends Camera3D
## Trauma shake for 3D. Writes only `h_offset`/`v_offset`, so it composes
## with any follow rig (see `godot-camera-systems`) and decays to zero.

var _trauma := 0.0
var _angle := 0.0
@export var decay_per_second := 1.4
@export var max_offset := Vector2(0.5, 0.35)   # frustum units; tune to taste
@export var strength := 1.0   # player setting, 0.0 to 1.0


## Adds trauma in 0..1. Hits add; they never reset it.
func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func _process(delta: float) -> void:
	if _trauma <= 0.0:
		return
	var real_dt := delta / maxf(Engine.time_scale, 0.0001)
	_trauma = maxf(_trauma - decay_per_second * real_dt, 0.0)
	var shake := _trauma * _trauma * strength
	_angle += randf_range(-2.4, 2.4) * real_dt * 8.0
	var planar := Vector2(cos(_angle), sin(_angle)) * max_offset * shake
	h_offset = planar.x
	v_offset = planar.y
	if _trauma == 0.0:
		h_offset = 0.0
		v_offset = 0.0
```

### 2. Hit-stop where only the newest call restores time

```gdscript
var _stop_token := 0

## Slows the world briefly, then restores it. Overlapping stops hand
## ownership to the newest call so an old timer never cuts a freeze short.
## Waits in real time: scaled time barely advances during the stop itself.
func hit_stop(duration := 0.08, slow_motion := 0.05) -> void:
	_stop_token += 1
	var owned_token := _stop_token
	Engine.time_scale = slow_motion
	await get_tree().create_timer(duration, true, false, true).timeout
	if owned_token == _stop_token:
		Engine.time_scale = 1.0
```

### 3. Squash, stretch, and overshoot

```gdscript
## Pops a node with an overshooting ease, then settles at exactly rest.
## Kill a retriggered tween first or two tweens fight over the same property.
func pop(node: Node2D, duration := 0.18) -> void:
	if node.has_meta("pop_tween"):
		(node.get_meta("pop_tween") as Tween).kill()
	node.scale = Vector2(1.3, 0.7)
	var pop_tween := node.create_tween()
	# For a pop that must finish at real speed during hit-stop:
	# pop_tween.set_ignore_time_scale(true)
	node.set_meta("pop_tween", pop_tween)
	pop_tween.tween_property(node, "scale", Vector2.ONE, duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
```

For 3D, the same shape works on a `Node3D` with `Vector3` scales (squash to `Vector3(1.3, 0.7, 1.3)`, settle at `Vector3.ONE`).

### 4. One worked example: a melee hit

Start here and scale per event: `add_trauma(0.45)` plus `hit_stop(0.06)`
plus the squash pop plus a 3-frame white flash plus a short burst of 8
particles at the contact point plus the impact sound. Footsteps get none of
this; a boss death gets more of everything and a number pop. When an event
stops reading, add a channel; when routine actions feel noisy, take channels
away before touching the numbers.

## Gotchas

- **Shaking the body instead of the camera** desyncs collision and aim. Shake
  pixels or a visual-only pivot, never the physics body.
- **Bands that never return to rest** (drifted scales, shake that never
  reaches zero) stop reading as feedback. Snap every channel home at the end.
- **A second freeze cutting the first one short.** Overlapping hit-stops hand
  restore rights to the newest call only.
- **Frozen UI and crawl-speed menus.** Tweens and timers follow `Engine.time_scale`
  by default, so a stop slows menu tweens too. Call `set_ignore_time_scale(true)` on
  UI tweens and pass `ignore_time_scale = true` to `create_timer`.
- **Muted sound over a frozen picture.** Time scale does not slow audio, so
  keep stops short or duck `AudioServer.playback_speed_scale` with them.
- **Hit-stop on every frame of a held attack** locks the game. One stop per
  impact, and skip hits that land inside an active stop.
- **Flashing past the photosensitivity limit.** Large bright flashes stay at
  or under three per second; the reduce-flash option swaps them for a tint.
- **Blocking freezes.** Anything past about 0.15 s reads as lag; buffer input
  through every freeze instead.

## References

- `references/feedback-recipes.md`: per-channel tuning ranges, the easing
  guide, and the rest of the feedback menu (flash, knockback, number pops,
  particles, freeze, anticipation) plus the accessibility toggles.

## Related skills

- `godot-camera-systems`: owns follow, deadzones, and framing; this skill only
  ever writes the shake offset.
- `godot-animation`: tweens, AnimationPlayer, and particle nodes the bundles
  are built from.
- `godot-audio`: impact sounds and `AudioServer` ducking for the sound half of
  each bundle.
- `godot-ui-control`: buttons and rows for the settings toggles, from this
  template's `ui/` design system (outside this repo: your own UI code).

## Version notes

- Godot 4.7: `SceneTreeTimer` with `ignore_time_scale`; `Tween.TRANS_BACK`
  with `EASE_OUT` for overshoot; `Engine.time_scale` scales `_process` delta,
  `Timer`, and `SceneTreeTimer`, but not audio.
