---
name: improve-skill
description: "Diagnose and fix a SKILL.md after a real failure or repeated user correction (not for form-only audits)."
disable-model-invocation: true
license: Apache-2.0
metadata:
  author: "victor"
  version: "1.1"
---

## Activation Contract

Run only when invoked after a skill produced a wrong result on real work and the user wants the `SKILL.md` fixed, not only the output.

Use something else when:
- Form-only audit (frontmatter, sections, length, style) with no real failure: use the `skill-improver` skill (and its local `references/`) if available in your agent skills directory.
- Brand-new skill: use the `skill-creator` skill or `writing-for-agents` if available in your agent skills directory.
- The repo ships its own `improve-skill` or skill-improvement rules next to its skills: follow those instead.

## Hard Rules

- Fix the source, never an installed copy. Edit repo-owned skills in their repo; for package-managed skills (`npx skills`, `gentle-ai sync`, plugins), propose an upstream fix or a repo-owned override instead.
- Keep the edit in the working tree until the user approves the diff; revert it if rejected.
- Edit only the section the diagnosis points to. Replace the text that caused the failure and merge overlapping or contradicting rules instead of stacking patches.
- Write each rule in positive form with its reason (e.g. "lays out, does not write: the text is the author's") so the model generalizes to new cases; avoid bare "NEVER" or ALL-CAPS bans.
- Follow the repo's skill conventions (`AGENTS.md`, description limits, frontmatter tests).

## Decision Gates

| Condition | Action |
| --- | --- |
| One-off request for one client or piece | Fix only the output; stop |
| Missing fact about a project, person or tool (not a procedure) | Record it in `AGENTS.md` or memory, not in the skill; stop |
| Exact, checkable rule (calculation, validation, format) | Put it in a script, test or hook the skill calls |
| Repo has skill evals | Add the failing case as a scenario and run its runner in step 4 |

## Execution Steps

1. **Pattern or exception.** Read the failure from the conversation: what was corrected and, if any, the accepted version. Apply the gates. Done when you can state the missing general rule in one sentence.
2. **Diagnose which question failed:**

   | Question | Signal | Part to edit |
   | --- | --- | --- |
   | Activation: right skill at the right time? | Missed load, wrong skill loaded, or false trigger | Only frontmatter `description` |
   | Consistency: same structure each time? | Same input, different output shape or criteria | Procedure or template criterion |
   | Quality: done the user's way? | Correct result with unrequested initiative | One rule with its reason |

   Done when the cause points to one section.
3. **Rewrite that section** under the hard rules. For activation, name the real situations and terms in every language the user prompts in; add "Not for …" only when colliding with a named neighbor skill.
4. **Verify in a clean context.** Launch a subagent without this conversation using the edited skill:
   - Activation: 3 realistic positive requests + 3 near misses (multi-step only).
   - Consistency: run the failing request 3 times and compare structure.
   - Quality: run the failing request + 1 different realistic request it already handled well.

   Done when the subagent matches the accepted version without regression.
5. **Approve.** Show the diff and verification result; keep only with user approval, otherwise revert.

## Output Contract

- Failing question and cause (one sentence).
- Diff of `SKILL.md` (and evals/script if touched).
- Verification: requests used and observed subagent behavior.
- User verdict: kept or reverted.
