# Agent skills

<!-- Generated from registry.tsv. Edit the registry, then run tools/agent_map.sh --sync. -->

Project skills, auto-discovered by agent hosts from `.agents/skills/`.
Each subdirectory holds one skill: a `SKILL.md` file, optionally with its own
`references/` or `scripts/`.

Use `tools/agent_map.sh <keyword>` to select the relevant skill for a task;
load that skill only instead of reading the full catalog of guides.

## Gameplay and interaction

- `godot-2d-movement`: 2D script-driven (kinematic) character motion with
  CharacterBody2D.
- `godot-3d-essentials`: Node3D transforms, cameras, lights, and environments.
- `godot-animation`: AnimationPlayer clips, state machines, and Tweens.
- `godot-camera-systems`: follow cameras, deadzones, look-ahead, limits, and
  handoffs; original work, no third-party material.
- `game-feel`: hit-stop, screen shake, easing, and juice with accessibility
  toggles, original work.
- `godot-input-handling`: InputMap actions, buffering, persisted rebinds,
  deadzones, glyph prompts, and accessibility; original work, no third-party
  material.
- `godot-multiplayer`: ENet peers, RPCs (remote procedure calls), authority,
  and state replication.
- `godot-physics`: bodies, layers, areas, and raycasts in 2D and 3D.
- `godot-signals-groups`: decoupled events with signals and groups.
- `godot-tilemap`: tile-based 2D levels with TileMapLayer and TileSet.

## UI and presentation

- `godot-ui-control`: Control-node interfaces with anchors and offsets.
- `godot-audio`: players, audio buses (mixing channels), and beat-synced
  playback.
- `godot-shaders`: canvas_item and spatial shaders in Godot Shading Language.

## Scripting and project structure

- `godot-csharp`: C# patterns for Godot, lifecycle, exports, and signals.
- `godot-gdscript`: idiomatic GDScript, typing, lifecycle, and signals.
- `godot-nodes-scenes`: scene composition, instancing, and autoloads.
- `godot-resources`: typed data resources, `.tres` files, and loading.
- `godot-gdscript-headless-testing`: headless test runs for CI (continuous
  integration).

## Content and delivery

- `godot-i18n`: user-facing copy through tr(), `.pot`/`.po` catalogs, and the
  LocaleLoader pipeline.
- `godot-export`: export templates, presets, and headless CI builds.
- `save-systems`: crash-safe saves with versioned migration, original work.
- `steam-publish`: Steam/SteamPipe uploads with SteamCMD and VDF build
  scripts, original work. Needs the user's partner account, App ID, and
  secrets; never commit those.
- `performance-optimization`: measure-first frame-rate work with Godot 4.7
  profiler guidance, original work.
- `blender-mcp`: Blender 3D work through the live `mcp__blender` bridge tools,
  never the headless Blender CLI.
