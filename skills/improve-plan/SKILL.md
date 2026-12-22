---
name: improve-plan
description: "Trigger: improve, iterate, refine, harden or review a plan; itera el plan, mejora el plan. Harden an existing plan into bounded task cards, verified checks, and <220-char handoffs."
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "2.1"
---

## Activation Contract

Use when a plan already exists (in chat, a plan file, or an `odd/tasks/*.md` document) and the user wants it audited, refined, or hardened into the bounded task-card contract before implementation.

Use something else when:
- No plan exists yet: `write-plan` (or `grilling` / `grill-me`, if installed, for a deep interview first).
- A single weaker or local unattended executor needs a standalone ledger and micro-slices: finish hardening here, then run `/plan-to-execution` (user-invoked only).

## Hard Rules

- **Plan only, no source edits:** update the plan file in place when it has one; otherwise return the improved plan in chat. When the user asked only to review it, change no file: report the findings and proposed changes in chat.
- **Verify every fact against the repo:** check every path, symbol, command, and test runner named in the plan. Tag every assumption `checked: <evidence>`, `user-stated`, or `unverified`.
- **Keep settled user decisions:** change one only for a correctness or security reason, and state why.
- **Enforce bounded task cards:** split oversized or ambiguous tasks into numbered subtasks, one observable behavior each. Every card specifies its ID and behavior plus `Allowed paths`, `Dependencies`, `Check`, `Done when`, and `Stop rule` (optional `Prohibited` and `Human gate`).
- **Flag shared writes:** list overlapping paths or fixtures, and move overlapping tasks to a `[serial]` wave instead of `[parallel]`.
- **Flag unresolved decisions:** list each unresolved decision explicitly and keep dependent tasks blocked/unready; do not guess an answer.
- **Prune unnecessary work:** remove unnecessary, speculative, or duplicate tasks and report them under `Pruned`.
- **Respect host scheduling:** the host owns dispatch and timing; serial ordering does not mandate inline execution.
- **Close every open decision once:** batch all remaining questions (including `human gate` boundaries) into one interaction before emitting the final handoffs, so autonomous runs never need to ask. Record each approval on its card as `Human gate: authorized (<scope>)` and name it in the handoff prompt: the executor trusts the user's message, not the card.
- **Research only named uncertainties** via `internet-scouts` (if installed); without internet access, mark `unverified` and continue.

## Decision Gates

| Condition | Action |
| --- | --- |
| Plan touches high-risk areas (data, auth, contracts, concurrency, deploy, paid runs, external config) | Mark explicit `human gate` tasks and add verification + rollback notes for each |
| Executor is a single weaker or local unattended model | Finish hardening here, then point the user to `/plan-to-execution` |
| Plan is small (1–3 files, single `[serial]` wave) | Keep the plan concise in chat and use single-line `<220`-char inline handoffs |
| Any evaluation criterion scores `weak` after Pass 1 | Run exactly one targeted pass to strengthen that criterion |
| Plan is high-risk, ambiguous, or hard to reverse | Suggest the user run `/ask-seniors` (manual-only, if installed) |
| Multi-wave plan is about to be implemented | Run `ask-juniors` once (if installed) for a cheap check of missing steps, edge cases, and checks |

## Execution Steps

1. **Load.** Read the plan, nearest `AGENTS.md`/`CLAUDE.md`, and the code and tests the plan touches. Collect session lessons (failures and user corrections).
2. **Analyze** with [checklist](references/checklist.md). Record every finding with concrete evidence (`path:line` or plan section), including bounded-card gaps (oversized or ambiguous tasks, missing card fields, overlapping `[parallel]` write-sets, shared writes left in `[parallel]`, unresolved decisions, speculative work, unmarked human gates or assumptions).
3. **Improve.** Update the plan to the bounded task-card contract:
   - Split oversized or ambiguous steps into numbered subtasks, one observable behavior each, with explicit `Allowed paths`, `Dependencies`, `Check`, `Done when`, and `Stop rule` (optional `Prohibited` / `Human gate` / `Blocked by`).
   - Organize tasks into numbered `[parallel]` (disjoint allowed paths) and `[serial]` waves; move any shared writes, overlapping paths, or fixtures to `[serial]`.
   - Flag unresolved decisions explicitly and keep dependent tasks blocked/unready.
   - Prune unnecessary, speculative, or duplicate work and list removed items under `Pruned`.
   - Embed `## Execution Protocol` from [template](assets/output.md) (localizing the 2-line visible progress labels to the user's language).
4. **Evaluate** against the seven criteria in [checklist](references/checklist.md). Apply the weak-criterion gate.
5. **Ask.** Collect every open decision (including `human gate` tasks) and ask them all in one batch. Wait until no open decision remains.
6. **Report** using [template](assets/output.md).

## Output Contract

Use [template](assets/output.md). Return the improved plan, changes table with evidence, `Pruned` items, labeled assumptions (`checked: <evidence>` | `user-stated` | `unverified`), decisions taken, criteria scorecard, and end with:

1. A 4-line plain summary in the user's language: what we are doing, the whole plan, what is left, and the benefits.
2. Both `<220`-char single-line implementation handoffs (`/goal` and plain), omitting redundant repo path and `Read AGENTS.md` boilerplate.

Write the plan and handoffs in English (setting the 2-line progress update language `<lang>` to the user's language); write the 4-line summary in the user's language.

## References

- [checklist](references/checklist.md): analysis lenses, bounded task-card audit checks, and seven evaluation criteria.
- [template](assets/output.md): report layout, embedded `## Execution Protocol`, and `<220`-char handoff shapes.
