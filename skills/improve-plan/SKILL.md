---
name: improve-plan
description: "Trigger: improve, iterate, refine, harden or review a plan before implementing it; itera el plan, mejora el plan. Harden an existing plan so it is correct, simple and ready to implement."
license: Apache-2.0
metadata:
  author: "victor"
  version: "1.0"
---

## Activation Contract

Use when a plan already exists and the user wants it iterated, refined or hardened before implementation, usually in this same session. The plan can be in chat, a plan file, or an `odd/tasks/*.md` feature document. The goal is a plan that is correct, simple, robust, secure, efficient and maintainable, plus a prompt that implements it.

Use something else when:
- There is no plan yet: use `write-plan` (or `grill-me` / `to-spec` for a deep interview first).
- A less capable or unattended executor must follow the plan card by card: finish here, then hand off to `plan-to-execution`.

## Hard Rules

- Do not edit source code. Write only the plan: update its file in place when it has one, otherwise return it in chat.
- Check every path, symbol, command and test runner the plan names against the repo. Mark anything you did not check as `unverified`.
- Keep settled user decisions. Change one only for a correctness or security reason, and say so.
- Prefer high-impact fixes over cosmetic ones.
- Add no speculative feature, new dependency, broad refactor or architecture change unless the plan is wrong without it. Justify each one you add.
- Close every open decision before you write the implementation prompt, so the `/goal` run never has to ask: put all independent questions in one interaction (`AskUserQuestion` when available), then wait. Make conservative assumptions only where no human decision is needed, and list them.
- Research only for a named uncertainty, through the `internet-scouts` skill. Without internet access, say so and continue.

## Decision Gates

| Condition | Action |
| --- | --- |
| Plan touches high-risk areas (data, auth, contracts, concurrency, deploy) | Add an explicit verification step and a rollback note for each |
| Executor is a weaker model, a local model, or runs unattended | After this skill, hand off to `plan-to-execution` |
| Plan is small enough to implement now | Keep the implementation prompt to a few lines |
| A criterion scores weak after the first pass | Run exactly one more improvement pass on that criterion |
| Plan is high-risk, ambiguous or hard to reverse and an outside view could change it | Suggest the user run `ask-seniors` (manual-only: spends senior-panel quota) |
| Plan has several steps and is about to be implemented | Run `ask-juniors` once for a cheap check of missing steps, edge cases and verification |

## Execution Steps

1. **Load.** Read the plan and the nearest `AGENTS.md`/`CLAUDE.md`. Read the code and tests the plan touches. Collect lessons from this session: failures and user corrections.
2. **Analyze** with [checklist](references/checklist.md). Record each finding with evidence: `path:line` or the plan section.
3. **Improve.** Fix each finding in the plan:
   - Make each step explicit and atomic.
   - Give each step its files, commands or checks, acceptance criteria and doc updates.
   - Add a precaution wherever a weaker agent could go wrong.
4. **Evaluate** against the seven criteria in the checklist. Apply the weak-criterion gate.
5. **Ask.** Collect every decision the plan still leaves open, including the human gates (paid runs, deploys, changes outside the repo), and ask them all at once. Done when no open question remains.
6. **Report** with the output contract.

## Output Contract

Use [template](assets/output.md). Give the improved plan, the changes with their reasons, the assumptions, the decisions taken and the criteria scorecard. Then end with:

1. A summary in four short, plain lines: what we are doing, the whole plan, what is left to do, and the benefits.
2. A short implementation prompt that starts with `/goal ` (a persistent objective that runs without interruption in Claude Code, omp and Gentle Shell) for a new session; that agent leads the work as orchestrator and reports after each step (shape in the template).

Write the plan and the prompt in English. Write the summary in the user's language.

## References

- [checklist](references/checklist.md): analysis lenses and the seven evaluation criteria.
- [template](assets/output.md): report layout and implementation prompt shape.
