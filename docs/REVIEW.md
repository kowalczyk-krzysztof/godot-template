# Review

Checklist for change reviews. `AGENTS.md` points here; load this file when reviewing a change, not when writing one.

## Review process

- Review the change against its documented intent and plan. Understand what should change, what must remain unchanged, and which existing invariants apply.
- Review only the changed files and the execution paths directly affected by them, including direct callers, registrations, dispatch points, and relevant persistence boundaries. Follow dependencies only as far as necessary to establish the change's behavior. Never turn a change review into a whole-codebase audit.
- Tier the review by risk. Spend effort in proportion to the change's potential impact, complexity, and reach. Prioritize correctness, state integrity, persistence, and user-visible behavior over style.
- Inspect the implementation and relevant tests before judging coverage. Trace enough of each affected path to establish whether the change behaves as intended.
- Apply the manual checklist below to the changed code. Apply additional concerns such as lifecycle, resource ownership, determinism, and compatibility when the change touches them; do not make every review an investigation of every possible concern.
- Run the required validation using the pinned toolchain. Distinguish independently verified results from author-reported results and checks that could not be run.
- Report findings by severity, followed by unresolved scope, validation evidence, and a verdict.

## Manual checklist

What automated validation cannot reliably establish:

- The change belongs in its documented area and architectural layer.
- Public API documentation follows the conventions the project has chosen;
  do not treat optional template house style as a Godot requirement.
- No newly introduced shadowed or unused names.
- Integer arithmetic, conversions, and division semantics remain explicit.
- No duplicated guard, filter, loop, or per-state block where the repository's design requires a shared implementation. Preserve intentional behavioral differences.
- Shared wire formats have one clear owner; avoid independently reconstructing
  the same contract.
- Measured hot paths avoid work or allocations that violate the stated
  performance budget.
- State has a clear authoritative owner. Avoid unnecessary duplicated or independently maintained derived state.
- Initialization, teardown, reset, and reload preserve the relevant invariants.
- Failure paths do not leave partially mutated or inconsistent state.
- Serialization and deserialization preserve the intended wire format and required compatibility.
- Resource ownership and cleanup remain correct where applicable.
- Tests exercise their assertions directly. Test bodies run straight through with no early-outs: assert setup state instead of returning, and let the assertion fail the test.
- No unrelated cleanup, opportunistic refactoring, or scope expansion is hidden in the change.

These are review criteria, not permission to invent requirements. Apply them in the context of the changed behavior and documented repository conventions.

## Evidence requirements

- Ground every review claim in inspected code or executed validation.
- Every finding cites the exact inspected file and line range.
- Explain the violated requirement or invariant, the concrete failure mechanism, and the affected execution path. A finding must give the author enough information to verify and address it.
- Do not report hypothetical risks without a concrete failure mechanism.
- For negative scans, include the exact command and its output. Never claim a scan passed without showing what was executed and what it returned.
- Distinguish between checks independently executed during the review, checks reported by the author, and checks not executed.
- Never describe uninspected scope as verified. Name relevant uninspected scope as unresolved instead of treating it as a pass.
- A clean review means no qualifying findings in the inspected scope, not proof that the entire codebase is defect-free.

## Finding quality and severity

Report only actionable defects or violations of documented repository requirements. Before reporting a finding, establish that it:

1. Falls within the permitted review scope.
2. Violates an actual requirement, invariant, or expected behavior.
3. Has a concrete failure mechanism or demonstrated defect.
4. Is not intentional behavior or explicitly permitted by repository policy.
5. Meets the severity threshold below.
6. Has sufficient file-and-line evidence for independent verification.

Rank every finding against this rubric, never generic best practice. Repository policy wins every tie.

- **P0:** User-visible breakage, data loss, or broken build/required validation on the pinned toolchain.
- **P1:** A likely bug on a covered path, a fragile pattern that corrupts state, or a missing test for behavior required by the changed system and its documented verification bar.
- **P2:** Dead code, style, documentation, or performance warts with no demonstrated user-visible effect, and alternate-path coverage of an already-tested flagship. Advisory only; the author's call.

Severity measures impact and likelihood, not reviewer preference or the amount of code involved.

A missing test that fails the Verification bar is not a finding at all. The minimal-testing philosophy deliberately leaves edge paths and alternate routings untested. Flagging those omissions as gaps is a false positive, not thoroughness.

A missing test is not independently a defect merely because additional coverage would be useful. Do not promote optional coverage into P1.

## Repository-specific rules

- Read the Tests and verification details in `docs/CONTRIBUTING.md` before
  judging test gaps. Test expectations apply to behavior the project actually
  includes; do not require persistence, settings, or other absent systems.
  The minimal-testing philosophy deliberately leaves edge paths and alternate
  routings untested. Only enforce the documented verification bar.
- Template placeholder tokens (`<PROJECT_NAME>`, `<BUNDLE_ID>`, `<AUTHOR_NAME>`, `<AUTHOR_EMAIL>`, `<YEAR>`) are expected until project setup. The `placeholders` validation WARNING is not a finding. Never flag it.
- Before requesting a review, the diff must contain one coherent change with its documented plan observed, the author must have self-read it, required validation must be green, and user-facing changes must carry visual evidence (screenshot, demo notes, or an exercised control).
- Request a review for multi-file changes and user-facing changes (strings, scenes, theme) according to the Change triggers table. Every triggered row requires its follow-up.
- Skip sub-agent review for single-file trivial edits and docs-only changes. The validation suite plus a self-read of the diff is the backstop.
- When the host has no subagents, review multi-file changes using this checklist as a diff self-read, with file-and-line citations. Lack of subagents does not waive review requirements.
- Never block approval over P2 findings. They are advisory and remain the author's decision.

## Validation

- Use the documented validation commands and pinned toolchain.
- Run the required validation for the changed scope. Do not substitute unrelated or broader checks for required ones.
- Record the exact commands and their outcomes.
- If a required check cannot run, report why and leave its status unresolved. Do not describe validation as green.
- Do not claim independent verification for checks only reported by the author.
- Negative scans must include the exact command and output, including empty results.

## Verdict

- **Approve** when P0 and P1 findings are zero and required validation is green. Open P2 findings do not prevent approval.
- **Request changes** when one or more P0 or P1 findings remain. Name the specific changes required to resolve them.
- If required validation is incomplete or relevant scope remains uninspected, explicitly report that limitation. Do not silently convert uncertainty into approval.

## Output format

Present findings in descending severity. Keep each finding concise and actionable.

For each finding include:

- Severity.
- Short, specific title.
- File and line range.
- Concrete explanation of the defect, violated requirement, and failure mechanism.

Then report:

- **Unresolved scope:** Relevant code or behavior that could not be inspected, if any.
- **Validation:** Exact commands and results, distinguishing independently executed checks from author-reported checks and skipped checks.
- **Verdict:** Approve or Request changes, with a concise justification.

When there are no findings at a severity, state `None`. Do not manufacture findings to populate a section.
