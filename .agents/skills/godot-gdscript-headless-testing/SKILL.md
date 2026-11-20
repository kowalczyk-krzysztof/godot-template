---
name: godot-gdscript-headless-testing
description: >
  Run GDScript test suites from the command line with GdUnit4 headless
  (`GdUnitCmdTool`), with a real process exit code so CI (continuous
  integration) can validate merges. Use when a Godot project needs unit tests
  without opening the editor, when wiring a CI job (GitHub Actions or
  similar) that must fail the build on a failing `.gd` test, or when a
  headless test run refuses to start, hangs, or exits 0 despite failures.
---

# Godot GDScript headless testing (4.x)

Run GDScript tests from the command line through GdUnit4, without the editor GUI, and get a real
process exit code CI can act on. Targets **Godot 4.7** headless CLI. Prerequisites: a Godot 4.7 binary on PATH, a project folder to test, and GdUnit4 installed under `addons/gdUnit4/` (via the AssetLib tab or a release zip; enable it under Project Settings, Plugins).

## When to use

- Use when a Godot project needs to verify GDScript logic (pure functions,
  resource loading, scene behavior, autoload state) from a terminal or CI pipeline.
- Use when wiring a CI job that must fail the build when a `.gd` test fails.
- Use when debugging why a headless test run refuses to start, hangs, or
  exits 0 despite failing assertions.

**When *not* to use:** GDScript syntax or language features themselves →
`godot-gdscript`; export/build pipeline and platform templates → `godot-export`
(its own `--headless` use case, producing a binary, not running tests).

## Workflow

1. **Confirm the binary resolves headless.** Godot 4.x ships `--headless` built in
   (no export template needed); run `godot --headless --version` and confirm it
   prints a version string, not a GUI window.
2. **On a fresh checkout, import before running tests.** `.godot/` is normally not
   committed, so a clean checkout has no import cache: `class_name` types fail to
   resolve (`Identifier "X" not declared in the current scope`) and imported
   assets fail to load (`No loader found for resource: res://...`). Run
   `godot --headless --path <project_dir> --import` once first, in CI and locally.
3. **Write suites as `*Test.gd` files extending `GdUnitTestSuite`** (directly, or
   through a project base class that extends it). Each `func test_*()` is one test;
   `before()`, `before_test()`, `after_test()`, and `after()` are the setup and
   teardown hooks. Assert with `assert_bool()`, `assert_str()`, `assert_object()`,
   or `assert_that()`; see Pitfalls for the type-strict equality rule.
4. **Run suites through `GdUnitCmdTool`, not by pointing `-s` at a test file.**
   The tool command is
   `godot --headless --path <project_dir> -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a <suite> -c --ignoreHeadlessMode`,
   where `<suite>` is a `res://` suite path. Without `--ignoreHeadlessMode` the
   tool refuses headless runs (exit 103). A passing run exits 0; a run with
   failures exits 100. Read the **process exit code**, not just stdout, from the
   shell or CI step.
5. **Run one suite per process when scripting.** A hung suite wedges only its own
   process, and per-suite output stays readable. Wrap each invocation with a shell
   timeout as a backstop against a hung `await`.
6. **Redirect stdout and stderr to files when scripting the invocation from a
   wrapper shell** (PowerShell, some CI runners). Error output goes to
   stderr and can be dropped or reordered when only stdout is captured live.
7. **Add a step timeout in CI.** Even with hung suites isolated per process, an
   `await` that never resolves hangs that suite forever; a
   `timeout-minutes` on the CI step is a backstop CI-side, not a substitute for
   backing every `await` with a timeout node.

## Patterns

### 1. Minimal GdUnit4 suite

```gdscript
# res://tests/MathTest.gd
extends GdUnitTestSuite

func test_add() -> void:
    assert_that(2 + 2).is_equal(4)
```

Run it headless with:

```sh
godot --headless --path . -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/MathTest.gd -c --ignoreHeadlessMode
```

Verified against Godot 4.7.2 with GdUnit4 6.2.3: the tool prints its report to
stdout and returns process exit code `0` when every test passes, `100` when any
test fails, and `103` when headless mode is refused (missing
`--ignoreHeadlessMode`).

### 2. Testing something that needs a frame, a timer, or a signal

```gdscript
extends GdUnitTestSuite

func test_timer_fires_once() -> void:
    var timer_node := Timer.new()
    add_child(timer_node)
    timer_node.one_shot = true   # default Timer restarts after timeout
    timer_node.start(0.1)
    await await_signal_on(timer_node, "timeout", [], 1000)
    assert_bool(timer_node.is_stopped()).is_true()
    timer_node.queue_free()
```

Suites run inside the scene tree, so nodes added with `add_child()` enter the
tree and signals fire normally. Prefer GdUnit4's `await_signal_on()` (or the
`await` helpers on the suite base) over a bare `await`: the bare form hangs the
suite forever when the signal never fires. Free or auto-free every node the test
adds; leaked nodes fail GdUnit4's orphan check.

### 3. CI step (GitHub Actions) that validates against the exit code

```yaml
- name: Import project (populates .godot/ on a fresh checkout)
  run: godot --headless --path . --import
- name: Run GDScript tests
  timeout-minutes: 5
  run: godot --headless --path . -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/MathTest.gd -c --ignoreHeadlessMode
```

The import step is required on a clean checkout — without it, `class_name` types
and imported resources fail to resolve. No extra flag is needed for the test
step itself: the tool already fails the job on a non-zero exit code from
`run:`. `timeout-minutes` is a backstop against a hung `await` (see
Pitfalls), not a substitute for backing every `await` with a timeout node.

## Pitfalls

- **Headless run refused (exit 103)** → `GdUnitCmdTool` needs
  `--ignoreHeadlessMode` for headless runs. The flag exists because some
  GdUnit4 features assume a display; assertion suites run fine without one.
- **`Identifier "X" not declared in the current scope`, or a resource fails to
  load, only on a fresh checkout** → `.godot/` (the import cache) is normally not
  committed, so `class_name` types and imported assets aren't resolved yet. Run
  `godot --headless --path <project_dir> --import` once before the test step.
- **`is_equal` fails on values that print the same** → GdUnit4 equality is
  type-strict: integer `8` does not equal float `8.0`. Wrap the expected side
  with `int()` or `float()` to match the actual value's type.
- **Suite fails with orphaned nodes** → every node a test adds must be freed
  before the test ends (`queue_free()` plus a frame, or the base class auto-free).
  Track spawned nodes in `after_test()` instead of freeing them one by one.
- **Exit-time ObjectDB or RID leak warnings** → headless runs print these even
  for green suites; they are engine shutdown noise, not test failures. Read the
  GdUnit4 report line for the verdict, not the trailing warnings.
- **Exit code stays 0 despite failed assertions** → the CI step read stdout
  instead of the process exit code, or a wrapper shell swallowed it. `run:` fails
  the job on a non-zero exit code by itself; check the code.
- **Runner never terminates** → a test that `await`s a signal that never fires
  hangs the suite forever — always back an `await` with a timeout, run one suite
  per process so a hang cannot wedge the rest, and set `timeout-minutes` on the
  CI step as a backstop.
- **Throwaway SceneTree scripts hang on `await`** → scripts (`--script` with
  `extends SceneTree`) must never `await` inside `_initialize()`: the wait stalls
  and the script hangs until killed. Count frames in `_process()` and `return true`
  to quit instead. Prefer a real GdUnit4 suite over a script whenever the check is
  worth keeping.
- **Output looks empty or out of order from a wrapper shell** → some shells
  (PowerShell in particular) can reorder or drop a native process's live
  stdout/stderr. Redirect both streams to files and read the files after the
  process exits, instead of trusting the live console.

## Related skills

- `godot-gdscript` — the language syntax and node lifecycle test code itself uses.
- `godot-export` — headless CLI export/build, a different `--headless` use case.
