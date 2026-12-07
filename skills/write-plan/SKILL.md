---
name: write-plan
description: "Trigger: plan, design an implementation plan, planifica, diseña un plan, /write-plan. Explore the repo, clarify key decisions, and write an executable implementation plan before editing code."
license: Apache-2.0
metadata:
  author: "victor"
  version: "1.0"
---

## Activation Contract

Use when no plan exists yet and the user wants to design or plan a feature, refactor, or multi-step change before writing code. Works in Gentle Shell (which has no built-in `/plan`), `omp`, and Claude Code.

Use something else when:
- A plan already exists and needs hardening: `improve-plan`.
- A hardened plan must be broken into cards for a weaker, local, or unattended executor: `plan-to-execution`.
- The user wants a deep Socratic interview on a fuzzy idea first: `grill-me` / `grilling`.

## Hard Rules

- **Plan only, no source edits:** write only the plan (in chat or a plan file). Leave implementation until the user explicitly approves.
- **Verify every fact against the repo:** cite only file paths, symbols, configs, and test commands you actually inspected. Mark unchecked items `unverified`.
- **Minimize scope (YAGNI):** include only what fulfills the goal; push speculative ideas to Out of Scope.
- **Verify external unknowns** (versions, APIs, library behavior) through `internet-scouts` when they could change the plan.
- **Match the repo's testing discipline:** include TDD red/green steps when the repo configures or asks for TDD; otherwise specify concrete verification commands per task.

## Decision Gates

| Situation | Action |
| --- | --- |
| Ambiguity that changes architecture, data, or scope | Ask **one** batched set of concise questions with a recommended default (`ask_user_question` / `ask_user_choice`); never loop through repeated interviews |
| Small change (1–3 files, single session) | Deliver the plan directly in chat |
| Multi-phase or cross-session work | Write the plan to `docs/plans/<slug>.md` (or the repo's existing plans folder) and summarize in chat |
| Plan touches high-risk or irreversible areas (data, auth, contracts, deploy) | Add explicit verification + rollback notes, and suggest `/ask-seniors` (manual-only) |
| Plan has several steps and is ready for review | Offer `improve-plan` or `ask-juniors` before implementing; for a weaker/local executor, hand off to `plan-to-execution` |

## Execution Steps

1. **Read repo rules.** Inspect the nearest `AGENTS.md` / `CLAUDE.md` and relevant project docs.
2. **Explore in parallel.** Map the affected files, callers, contracts, and test runner. For large or unfamiliar scopes (>5 files), use `repo-scouts` (parallel cheap read-only explore subagents) instead of reading everything serially.
3. **Clarify once.** Apply the ambiguity gate: ask only decisions that cannot be safely inferred from the repo, with your recommended option first.
4. **Draft the plan** using [plan-template](assets/plan-template.md): atomic tasks ordered by dependency, each with exact file paths, concrete behavior/interfaces, and a verification command.
5. **Present and pause.** Deliver the plan (and file path if written) with open assumptions and next-step options (`implement`, `improve-plan`, `ask-juniors`, `/ask-seniors`, or `plan-to-execution`). Stop and wait for approval.

## Output Contract

- The plan following [plan-template](assets/plan-template.md) (in chat, or saved at `docs/plans/<slug>.md` with a concise summary).
- Assumptions made (labeled `checked` or `unverified`).
- Explicit prompt asking for approval before any code edit.

## References

- [plan-template](assets/plan-template.md): structure for the generated implementation plan.
