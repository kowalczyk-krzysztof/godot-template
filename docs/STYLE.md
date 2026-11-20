# Style

Team code conventions for this repo. These are house style, not engine rules.
`AGENTS.md` points here; validation enforces this repository's chosen defaults,
not universal Godot rules (see `tools/README.md`). Derived projects can adapt
the conventions and their checks. Load this file when writing or reviewing
code; the `docs/REVIEW.md` checklist repeats what reviewers check.

## Naming

- Name variables semantically; avoid cryptic abbreviations, but keep established
  domain terms when they improve clarity. Do not shadow variables or keep unused
  ones. Underscore-prefix an unused slot when a callback or override signature
  requires it.

## Documentation

- Document exported properties, signals, and public APIs intended for reuse or
  extension. Use `##` docblocks for Godot documentation and `#` for inline
  comments; tests, scene callbacks, and clear private helpers do not need
  redundant docblocks. Cross-link related implementations with Godot's
  documentation links. Prefer concise, current descriptions. When code is hard
  to understand, explain why it works that way rather than restating what it
  does.
- Tests: `test_*()` bodies use `#` for inline stage comments; named helpers
  stay plain `func`. Calling underscore-private entry points directly for
  headless determinism is fine; no marker needed. Suites extend `GameSuite`
  with `super` first in hooks, and every `temp_path()` literal joins the
  suite temp list.

## Member order

- The repository's default order is signals, consts, static vars, `@exports`,
  `@onready`, vars, static funcs, then funcs. Follow it for scanability, but do
  not add indirection or obscure ownership just to force an ordering. Keep
  underscore-prefixed methods class-local; a helper used from another class
  stays public.

## Literals and types

- Give serialized, persisted, RPC, and cross-module dictionary payloads one
  canonical shape and named keys. For a local one-off dictionary, use the
  simplest clear representation.
  - Prefer a context record for long or Callable-heavy signatures (more than two same-typed `Callable` params, or more than eight params).
  - No parallel arrays: bundle co-indexed data into records with typed accessors at one site.
  - Prefer typed containers in signatures and locals when the shape is known:
    declare `Dictionary[String, Variant]`, `Array[Node]`, or narrower. At
    genuinely dynamic engine or data boundaries, a bare container can be
    appropriate; add a standalone `# typed-container-exception: <reason>`
    comment immediately above the declaration for the template check. Members,
    consts, and loop variables stay out.
  - Name pair-returning constructions or document the unpack order.
  - Treat duplicated guards, filters, loops, or per-state blocks as a prompt to
    consider a shared helper, table, or const; preserve meaningful differences.
  - Consider splitting functions when they have multiple responsibilities;
    line count is a signal, not a threshold.
  - `@export` declarations use explicit types, never `:=`.
  - Share test setup when doing so clarifies the fixture; avoid helpers that
    merely hide short, readable setup.

## Modules and size

- Prefer small, focused modules with one owner per state: new code that owns distinct state starts
  in its own collaborator. Dead-code removal is its own change with its own test evidence and review.
- Reset state in the layer that owns it: shared bases restore their own state fully, so each test starts clean,
  (subclasses extend after `super`); never duplicate one reset in two layers.
- Never split or delete code merely to move a size number: a split that adds handoffs, wrappers, or
  cross-class plumbing without clarifying ownership is worse than the file it replaces.
