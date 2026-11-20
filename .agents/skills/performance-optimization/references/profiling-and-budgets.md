# Profiling and budgets

Targets Godot 4.7. Companion to the body: the triage order, the profiler
walkthrough, pooling, batching, allocation rules, do-less techniques, and the
asset budgets that keep regressions out.

Contents:

1. CPU-vs-GPU triage
2. Godot profiler quick start
3. Pooling manager
4. Batching and instancing rules
5. Allocation and GC guidance
6. Do-less techniques
7. Asset budgets and mobile thermals

## 1. CPU-vs-GPU triage (decide before you fix)

```text
1. Read total frame time against the budget (16.67 ms at 60 FPS).
2. Compare the CPU frame against the GPU frame:
     GPU >> CPU  -> GPU-bound  -> overdraw, shader cost, resolution, lights/shadows.
     CPU >> GPU  -> CPU-bound  -> scripts, physics, pathfinding, allocations/garbage collection (GC),
                                  draw submission and render-state changes.
     Both high   -> find the per-frame spike in a timeline capture.
3. Inside the bound side, sort costs descending and attack the top one only.
4. Re-measure. If the frame time did not move, revert and re-triage.
```

Reducing draw calls or state changes can lower CPU rendering cost when
submission limits the frame, even if the GPU has spare headroom. Compare
main-thread, render-thread, and GPU time before and after every change.

## 2. Godot 4.7 profiler quick start

- **Debugger > Profiler**: per-function script and physics time plus the
  frame time. **Visual Profiler**: CPU and GPU time spent on rendering per
  pass; the Profiler tab does not show GPU cost. **Monitors** tab: FPS, draw
  calls, video and static memory, object and node counts.
- **Code**: `Performance.get_monitor()` reads the same values the Monitors
  tab shows, but some update with up to about a second of delay, so time
  frames directly for per-frame spikes.
- **On device**: profile a release-like build from the project's export
  presets, never the editor. `--disable-vsync` uncaps the frame rate and
  `--print-fps` gives the rough number; the Visual Profiler gives the split.
- **First-play stutter**: watch the pipeline compilation monitors; load
  features early and keep hidden instances of spawned effects in the scene.

## 3. Pooling manager (generic)

```text
class Pool<T>:
    free: list
    create_fn, reset_fn
    prewarm(n): allocate n up front, off the hot path
    acquire():   take from free, or create; activate; return it
    release(t):  reset, deactivate, push back to free; never destroy
```

Pool anything spawned frequently and briefly: bullets, shells, particles,
damage numbers, enemies in waves, audio one-shots. Pre-warm at load to avoid
first-use hitches. Cap the pool and decide the overflow policy up front
(grow, or recycle the oldest).

## 4. Batching and instancing rules

- **What breaks a batch:** a different material, texture, or render state
  between objects. Share materials and **atlas** textures so runs of objects
  submit as one draw call.
- **Identical meshes, many instances:** `MultiMesh` plus
  `MultiMeshInstance2D/3D`.
- **Static geometry:** bake lighting where nothing moves; static batching or
  baking for the rest.
- **2D:** texture atlases plus one shared material per batch; avoid
  per-sprite materials.
- **UI:** HUD work lives in this template's `ui/` design system (outside this repo:
  your own UI code); a changing element should not dirty the whole layout.
- **Lights and shadows:** bake what does not move; cap real-time shadow
  casters; cull small shadows.

## 5. Allocation and GC guidance

- **GDScript:** do not build new `Array` or `Dictionary` objects every
  `_process`; reuse them, prefer typed arrays, and move heavy work off the
  frame onto a timer or a signal. The template's own guardrail says the same:
  hoist duplicate per-frame work and reuse it.
- **C#:** no per-frame allocation in hot paths: no `new`, no LINQ (C# query helpers), reuse
  collections instead of reallocating, prefer structs for small hot data,
  cache component lookups. Aim for a steady 0 bytes per frame.
- **General:** strings are a classic hidden allocator (concatenation,
  formatting in hot paths); build them rarely and cache the result.

## 6. Do-less techniques (algorithmic wins)

- **Run less often:** timer or every-N-frames checks instead of every frame;
  stagger across frames so one frame never does all of it.
- **Spatial partition:** grid, quadtree, or octree so queries touch nearby
  objects only, not all N.
- **LOD and culling:** lower detail at distance; frustum and occlusion culling;
  despawn far off-screen entities.
- **Cache results:** memoize (cache and reuse) pathfinding, line of sight, and derived data;
  invalidate on change.
- **Defer and amortize:** spread procedural generation and loading across
  frames instead of paying for it in one spike.

## 7. Asset budgets (prevent regressions at the source)

| Asset | Typical desktop budget | Mobile budget | Notes |
| ------- | ------------------------ | --------------- | ------- |
| Texture max size | 2048–4096 | 1024–2048 | mipmaps on; compress appropriately |
| Character triangles | 30k–80k | 5k–20k | LODs for distance |
| Draw calls per frame | low thousands | a few hundred | the count that matters most on mobile |
| Real-time lights | a few | 1–2 plus baked | bake the rest |
| Audio | streamed music, short SFX in memory | same | do not decompress everything at load |

Mobile adds **thermal throttling**: a game that hits 60 FPS for two minutes
and then drops is overheating. Keep headroom, cap the frame rate, and reduce
sustained GPU load. Agents cannot feel a device heat up, so ask the user to
play 15 minutes on the target phone and report the frame time in the first
and last minute.
