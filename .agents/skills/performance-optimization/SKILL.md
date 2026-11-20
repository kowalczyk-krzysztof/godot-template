---
name: performance-optimization
description: >
  Finds and fixes game frame-rate problems by measurement: turn the complaint
  into a millisecond budget, split CPU from GPU with the Godot profilers, fix
  the single biggest cost, and re-measure on the same scene. Use for a low
  frame rate (FPS), stutter, first-use hitches, or requests to optimize or
  profile. Not for physics stability, install size, network lag, or shader
  maths.
---

# Performance optimization

The loop never changes: **set a budget, measure, find the one bottleneck, fix
it, measure again, report the numbers.** Guesses usually target the wrong
system, so nothing changes until a profiler or a frame-time capture says where
the time goes. Prerequisites: a runnable build of the game and the target hardware (or the closest available).

## When to use

- The frame rate is low or uneven, or a target (60 FPS desktop, 30 or 60 on
  mobile) is missed.
- Hitches: first-time effects, loading mid-game, periodic GC (garbage collector) pauses, big fights.
- Choosing what to optimize, setting budgets, or adding a performance check to CI.

**Not this skill:** physics stability or broadphase cost (rough collision-pair culling); install or download
size; network latency (`godot-multiplayer` covers the multiplayer side);
per-pixel shader cost (`godot-shaders`).

## Core workflow

1. **Turn the complaint into a number.** Target FPS gives the budget directly:
   60 FPS is 16.67 ms per frame, 30 is 33.3 ms. Find a repeatable worst-case
   scene and freeze it (a test level, a recorded input, a fixed seed from the
   fixture: this template's shared test setup; outside this repo, any fixed seed).
2. **Uncap before measuring.** VSync (vertical sync) and frame caps hide headroom: a 4 ms
   frame and a 15 ms frame both show 60 FPS. Run uncapped with
   `--disable-vsync` (and `--max-fps 0` for unlimited), then read frame time
   in milliseconds, not FPS. `--print-fps` is a rough first look only.
3. **Profile a release-like build on target hardware.** Editor and debug
   builds add overhead and skip optimizations; measure an export from the
   project's presets, not the editor.
4. **Split CPU from GPU.** The Debugger's Profiler shows script and physics
   cost; the Visual Profiler splits CPU against GPU render time per pass; the
   Monitors tab shows FPS, draw calls, memory, and pipeline compilations. The
   side closest to the frame time is the bottleneck; fixing the other side
   changes nothing.
5. **Fix the single biggest cost**, preferring doing less work (cache it,
   partition space, run it less often) over polishing a hot line, then apply
   the matching fix below.
6. **Re-measure the same scene on the same machine**, several runs each, and
   keep or revert on the numbers.
7. **Set budgets** per subsystem and per asset so the fix stays fixed, and add
   the headless CPU check to CI where the engine allows it.
8. **Report** the scene, hardware, build type, before and after (average and
   p95/p99 frame time: the slowest 5%/1% of frames), the bottleneck, and the fix.
   Say what was measured
   headless or in the editor and what still needs the target device.

## Patterns

### 1. Frame budget split

At 60 FPS the whole frame is 16.67 ms. Slower of CPU frame and GPU frame sets
the frame rate, so start both sides with a ceiling: gameplay and scripts ~5 ms,
physics ~3 ms, render submit ~4 ms, UI ~2 ms, slack for the rest. Mobile keeps
20–30 % headroom so the game survives thermal throttling.

### 2. Headless CPU frame-time check

```gdscript
# A CPU frame-time harness in the project's own style: count frames in
# _process and return true to quit instead of awaiting them. Never await
# inside _initialize: the wait stalls and the script hangs until killed
# (see `godot-gdscript-headless-testing`). Headless runs measure scripts,
# physics, and engine work; they say nothing about the GPU.
extends SceneTree

const WORST_CASE_SCENE := "res://levels/worst.tscn"
const FRAME_COUNT := 600
const BUDGET_MSEC := 16.6
const WARMUP_FRAMES := 60

var _skipped := 0
var _samples := PackedFloat64Array()
var _last_usec := 0


func _initialize() -> void:
	OS.low_processor_usage_mode_sleep_usec = 0  # headless idles ~7 ms a frame otherwise
	var packed: PackedScene = load(WORST_CASE_SCENE)
	root.add_child(packed.instantiate())
	_last_usec = Time.get_ticks_usec()


func _process(_delta: float) -> bool:
	var now_usec := Time.get_ticks_usec()
	if _skipped < WARMUP_FRAMES:
		_skipped += 1
		_last_usec = now_usec
		return false
	_samples.append((now_usec - _last_usec) / 1000.0)
	_last_usec = now_usec
	if _samples.size() < FRAME_COUNT:
		return false
	_samples.sort()
	var average := 0.0
	for sample in _samples:
		average += sample / _samples.size()
	var tail_index := int(_samples.size() * 0.95)
	print("FRAME avg=%.2fms p95=%.2fms max=%.2fms" % [average, _samples[tail_index], _samples[_samples.size() - 1]])
	quit(0 if _samples[tail_index] <= BUDGET_MSEC else 1)
	return true
```

It exits non-zero when p95 misses the budget, so this template's project validation can run it
(outside this repo: your own CI check);
ask the user to confirm the GPU side in the Visual Profiler on the same scene.

### 3. Pool what spawns often

```gdscript
var _pool: Array[Node2D] = []                # Node3D for 3D; both have `visible`

## Takes a live node from the pool or instantiates one. Reset velocity,
## timers, and signal connections on release, pre-warm at load.
func acquire() -> Node2D:
	if _pool.is_empty():
		return bullet_scene.instantiate()
	var pooled: Node2D = _pool.pop_back()
	pooled.process_mode = Node.PROCESS_MODE_INHERIT
	pooled.visible = true
	# Re-enable its collision shapes/monitoring here too, if it uses physics.
	return pooled


func release(spawned: Node2D) -> void:
	spawned.process_mode = Node.PROCESS_MODE_DISABLED   # stops processing and input
	spawned.visible = false
	# Pooled bodies/areas also need their collision shapes or monitoring disabled.
	_pool.append(spawned)                     # disable and hide; never free
```

Pool anything spawned frequently and briefly: bullets, shells, particles,
damage numbers, audio one-shots. Cap the pool and pick an overflow policy
(grow, or recycle the oldest) instead of discovering it mid-fight.

### 4. Cut draw calls and state changes

- Atlas textures and share materials so runs of objects submit as one batch.
- Identical meshes in bulk go in `MultiMesh` / `MultiMeshInstance2D/3D`.
- Bake static lighting; cap real-time shadow casters; cull small shadows.
- Overdraw: fewer large overlapping transparent and particle layers.
- Fill-rate bound: lower render resolution or scale (2x pixel ratio is 4x the
  pixels).
Measure draw calls and GPU ms before and after; both should drop.

## Gotchas

- **Measuring with VSync on.** The frame rate sits at the refresh rate until
  the frame is already over budget, so fixes look like they did nothing. Uncap,
  then read milliseconds.
- **Quoting a single monitor read.** Built-in monitors sample on their own
  schedule with up to about a second of delay; per-frame spikes need direct
  `Time.get_ticks_usec` timing instead.
- **Shader and pipeline compile hitches** the first time an effect appears,
  gone on the second run because the driver cached it. Load features early and
  keep hidden instances of spawned effects in the scene.
- **Fixing the wrong side.** CPU micro-optimizations do nothing for a
  GPU-bound frame, and the reverse. Re-triage after every fix; revert what did
  not move the number.
- **Instantiate and free in hot loops** fragment and spike. Pool them.
- **Thermal throttling on phones.** 60 FPS for two minutes, then a drop. Ask
  the user for a 15-minute session on the device reporting frame time at the
  start and the end; keep headroom and cap the frame rate.
- **Deep Profile or editor numbers reported as results.** Both distort timings;
  quote a release-like build on target hardware.
- **No budgets.** Without per-subsystem milliseconds and per-asset ceilings,
  performance regresses quietly.
- **Optimizing a prototype** before it is fun or measured adds complexity that
  may be thrown away.

## References

- `references/profiling-and-budgets.md`: the CPU-vs-GPU triage steps, the
  Godot profiler walkthrough, pooling with prewarm and overflow policy,
  batching and instancing rules, allocation rules for GDScript and C#, and
  asset budgets that prevent regressions at the source.

## Related skills

- `godot-export`: building the release-like export the measurements require.
- `godot-shaders`: per-pixel cost of an effect; shader compiles behind
  first-use hitches.
- `godot-multiplayer`: network latency, for when "lag" is not frame time.
- `godot-gdscript-headless-testing`: running the frame-time harness headless
  through the project runner.

## Version notes

- Godot 4.7 CLI: `--disable-vsync`, `--max-fps` (`0` means unlimited),
  `--print-fps` (verified from the engine `--help`).
- Godot 4.7 `Performance`: `get_monitor()` reads the same values as the
  debugger Monitors tab; some monitors update with up to about a second of
  delay, so per-frame spikes need direct timing
  (https://docs.godotengine.org/en/stable/classes/class_performance.html).
