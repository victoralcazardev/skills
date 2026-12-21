---
name: improve-skill
description: "Diagnose and fix a SKILL.md after a real failure or repeated user correction (not for form-only audits)."
disable-model-invocation: true
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "2.0"
---

## Activation Contract

Run only when invoked after a skill produced a wrong result on real work and the user wants the `SKILL.md` fixed, not only the output.

Optional specialist skills (with built-in fallbacks):
- Form-only audit (frontmatter, sections, length, style) with no real failure: if `skill-improver` is available, consult it; otherwise apply the built-in frontmatter, trigger, conciseness, and eval checklist below directly.
- Brand-new skill: if `skill-creator` (or `writing-for-agents`) is available, consult it; otherwise draft a focused `SKILL.md` using the same checklist below.
- If the repo ships its own `improve-skill` or skill-authoring rules next to its skills, follow those instead.

## Hard Rules

- Fix the source, never an installed copy. Edit repo-owned skills in their repo; for package-managed or third-party installed skills (e.g., `npx skills`, plugins, or external sync tools), propose an upstream fix or a repo-owned override instead.
- Keep the edit in the working tree until the user approves the diff; revert it if rejected.
- Edit only the section the diagnosis points to. Replace the text that caused the failure and merge overlapping or contradicting rules instead of stacking patches.
- Write each rule in positive form with its reason (e.g. "lays out, does not write: the text is the author's") so the model generalizes to new cases; avoid bare "NEVER" or ALL-CAPS bans.
- Follow the repo's skill conventions (`AGENTS.md`, description limits, frontmatter tests, and `agents/openai.yaml` policy sync if used).

## Built-in Checklist (when `skill-improver` / `skill-creator` are not installed)

- **Frontmatter:** `name` matches directory; `description` is one quoted line `<= 250` chars; `disable-model-invocation` matches `agents/openai.yaml` `policy.allow_implicit_invocation` when present.
- **Triggers:** description names the real situations and user terms (in every language the user prompts in); add "Not for …" only when colliding with a named neighbor skill.
- **Conciseness & structure:** one clear rule per concern in positive form with its reason, no contradictory patches, relative links resolve on disk, no hardcoded machine paths or mandatory third-party tool assumptions.
- **Regression evals:** 2–3 fast before/after cases defined per [evals](references/evals.md).

## Decision Gates

| Condition | Action |
| --- | --- |
| One-off request for one client or piece | Fix only the output; stop |
| Missing fact about a project, person or tool (not a procedure) | Record it in `AGENTS.md` or project docs (or personal memory if available), not in the skill; stop |
| Exact, checkable rule (calculation, validation, format) | Put it in a script, test or hook the skill calls |
| Regression checks | Use the repo's eval runner if present; otherwise define 2–3 before/after cases using [evals](references/evals.md) |

## Execution Steps

1. **Pattern or exception.** Read the failure from the conversation: what was corrected and, if any, the accepted version. Apply the gates. Done when you can state the missing general rule in one sentence.
2. **Diagnose which question failed:**

   | Question | Signal | Part to edit |
   | --- | --- | --- |
   | Activation: right skill at the right time? | Missed load, wrong skill loaded, or false trigger | Only frontmatter `description` |
   | Consistency: same structure each time? | Same input, different output shape or criteria | Procedure or template criterion |
   | Quality: done the user's way? | Correct result with unrequested initiative | One rule with its reason |

   Done when the cause points to one section.
3. **Define baseline evals & rewrite.** Before editing, define 2–3 fast regression cases (trigger, behavior, negative near-miss) using [evals](references/evals.md), run them against the unedited skill in a clean context, and record each result: without that baseline there is no `FAIL -> PASS`. Then rewrite only the diagnosed section under the hard rules and built-in checklist (or consult `skill-improver` / `skill-creator` if installed).
4. **Verify after, in a clean context.** Run the same 2–3 cases against the edited skill in a clean subagent without this conversation (or a fresh turn if subagents are unavailable):
   - Activation: positive trigger(s) + near-miss negative case(s).
   - Consistency: repeat the failing behavior case (up to 3x) and compare structure + negative boundary case.
   - Quality: failing behavior case + 1 already-working realistic case + 1 negative boundary case.

   Optionally persist the cases under `<skill-dir>/evals/cases.yaml` (or the repo's eval runner) so future edits do not regress. Done when the failing case flips `FAIL -> PASS` with zero regressions.
5. **Approve.** Show the diff and before/after verification result; keep only with user approval, otherwise revert.

## Output Contract

- Failing question and cause (one sentence).
- Diff of `SKILL.md` (and `evals/` or script if touched).
- Verification: `case id: before -> after` results and observed clean-context behavior.
- User verdict: kept or reverted.

## References

- [evals](references/evals.md): lightweight `evals/` regression template and before/after verification protocol.
