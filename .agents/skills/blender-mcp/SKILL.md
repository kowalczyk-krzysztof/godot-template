---
name: blender-mcp
description: >
  Blender 3D work via the live MCP (Model Context Protocol) bridge (Blender,
  bpy, .blend, 3D modeling, rendering, animation, materials). Use
  mcp__blender.* bridge tools, never headless blender CLI.
---

# Blender MCP Bridge

This skill overrides the bundled `blender` skill whenever `mcp__blender.*`
tools are available. For any task involving Blender, `.blend`, `bpy`, 3D
modeling, materials, or rendering, ALWAYS use the live bridge and NEVER
spawn the `blender` CLI (`blender -b`, `--background`, `-P build.py`,
`--python-expr`). This includes subagents and workflow children: pass this
rule into their prompts. Prerequisites: a running Blender instance with the bridge add-on connected, exposing the `mcp__blender.*` tools.

## When to use

- Any task involving Blender, `.blend` files, `bpy`, 3D modeling, materials,
  or rendering through the live bridge.

**Not this skill:** Godot scene, material, or lighting work inside a Godot
project (`godot-3d-essentials`); headless Blender CLI rendering, which this
skill never uses.

Use the MCP bridge tools (`mcp__blender.*`) to work in the live Blender
session. Prefer the bridge over headless `blender -b`: on some Macs the
background CLI crashes during Metal GPU detection before any script runs,
while the live app works fine. Do NOT launch the bundled-blender
`blender-critic-loop` / `critic_round` workflows: their prompts hardcode
`blender -b ... critic_pack.py`. Do the same review-fix loop manually
through the bridge.

## Core loop

Inspect first, then make one small edit, then verify visually. Never stack
unverified edits.

1. Inspect: `get_objects_summary`, `get_object_detail_summary`,
   `get_screenshot_of_window_as_json`.
2. Edit: `execute_blender_code` with a small idempotent `bpy` snippet.
3. Verify: `get_screenshot_of_area_as_image` (`VIEW_3D`), or
   `render_thumbnail_to_path` for a fast check with Cycles (Blender's path-tracing renderer) and
   `render_viewport_to_path` for the final still. Look at the image.

## execute_blender_code rules

- The snippet runs in Blender's Python with `bpy` available.
- Return data by assigning a JSON-serialisable dict to `result`.
- Use Blender's internal units for `bpy` values; the scene's unit system affects
  displayed values, so treat one Blender unit as one metre only when that is the
  project's explicit convention. Z is up. Keep snippets small and re-runnable.
- Never touch a data-block reference after removing it (RNA, Blender's
  internal data-access layer, raises `ReferenceError` on stale structs);
  capture names before removal.
- Legacy particle hair uses `PARTICLE_SYSTEM` modifiers; `hair_length` is a
  length in Blender units, not a multiplier on the character's size. Do not
  assume every fur setup uses a particle-system modifier.

## Renders and saving

- Set the shot camera first: `bpy.context.scene.camera =
  bpy.data.objects['Camera']`.
- Fix exposure with light energy (e.g. key/fill/rim lights: main, fill, edge), not by editing
  materials first; re-render after each change.
- The render tool may stage the file under a temp `blender_mcp` dir: copy
  it to the deliverable path and check the bytes, then open the copy.
- Save with `bpy.ops.wm.save_as_mainfile(filepath='...blend')` so the
  live session and the file agree.
- Never overwrite the user's existing files: write new names
  (`model_v02.blend`) and say what was left untouched.

## Related skills

- `godot-3d-essentials`: Godot scene, material, and lighting work; this skill
  handles the Blender side only.
