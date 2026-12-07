---
name: write-plan
description: "Trigger: plan, design an implementation plan, planifica, diseña un plan, /write-plan. Explore the repo, clarify decisions, and write a wave-based executable plan before editing code."
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "2.0"
---

## Activation Contract

Use when no plan exists yet and the user wants to design or plan a feature, refactor, or multi-step change before editing code. Works across any agent harness (Claude Code, Antigravity, Codex, Gentle Shell, `omp`, Cursor, OpenCode).

Use something else when:
- A plan already exists and needs hardening: `improve-plan`.
- A hardened plan must be broken into a standalone ledger and micro-slices for a single weaker or local unattended executor: `/plan-to-execution` (user-invoked only).
- The user wants a deep Socratic interview on a fuzzy idea first: `grilling` / `grill-me` (if installed).

## Hard Rules

- **Plan only, no source edits:** write only the plan (in chat or a plan file). Leave implementation until the user explicitly approves.
- **Verify every fact against the repo:** cite only file paths, symbols, configs, and test commands actually inspected. Tag every assumption `checked: <evidence>`, `user-stated`, or `unverified`.
- **Minimize scope (YAGNI):** include only what fulfills the goal; push speculative ideas to Out of Scope.
- **Orchestrator v2 schema:** decompose work into atomic tasks (1–3 tightly coupled files, explicit write-set, 1 observable `check` + `done when`) grouped into numbered `[parallel]` (strictly disjoint write-sets) or `[serial]` Execution Waves, with an embedded `## Execution Protocol` and `<220`-char single-line handoffs (both `/goal` and plain).
- **Verify external unknowns** (versions, APIs, library behavior) via `internet-scouts` (if installed) when they could change the plan; otherwise mark them `unverified`.
- **Match the repo's testing discipline:** include TDD red/green steps when the repo configures or asks for TDD; otherwise specify concrete verification commands per task.

## Decision Gates

| Situation | Action |
| --- | --- |
| Ambiguity that changes architecture, data, or scope | Ask **one** batched set of concise questions with a recommended default first; never loop through repeated interviews |
| Small change (1–3 files, single `[serial]` wave) | Deliver the plan directly in chat and keep both handoffs `<220` chars pointing to the plan above |
| Multi-wave or cross-session work | Write the plan to `docs/plans/<slug>.md` (or the repo's existing plans folder) and summarize in chat |
| Plan touches high-risk or irreversible areas (data, auth, contracts, deploy, paid runs, external config) | Mark explicit `human gate` tasks, add verification + rollback notes, and suggest `/ask-seniors` (manual-only, if installed) |
| Plan has several waves and is ready for review | Offer `improve-plan` (or `ask-juniors`, if installed) before implementing; for a single weaker/local unattended executor, point to `/plan-to-execution` |

## Execution Steps

1. **Read repo rules.** Inspect the nearest `AGENTS.md` / `CLAUDE.md` and relevant project docs.
2. **Explore in parallel.** Map affected files, callers, contracts, and the test runner. For large or unfamiliar scopes (>5 files), use `repo-scouts` (or parallel read-only explore subagents) instead of reading serially.
3. **Clarify once.** Apply the ambiguity gate: ask only decisions that cannot be safely inferred from the repo, putting your recommended option first.
4. **Draft the plan** using [plan-template](assets/plan-template.md):
   - Group atomic tasks (1–3 tightly coupled files each) into numbered `[parallel]` (strictly disjoint write-sets, listing prohibited paths where overlap risk exists) or `[serial]` waves.
   - Embed `## Execution Protocol` from the template, localizing the 2-line visible progress labels to the user's language.
   - Emit both `/goal` and plain `<220`-char single-line handoffs (no redundant repo path or `Read AGENTS.md` boilerplate).
5. **Present and pause.** Deliver the plan (and file path if written), labeled assumptions, `<220`-char handoffs, and next-step options (`implement`, `improve-plan`, `ask-juniors`, `/ask-seniors`, or `/plan-to-execution`). Stop and wait for approval.

## Output Contract

- The plan following [plan-template](assets/plan-template.md) (in chat, or saved at `docs/plans/<slug>.md` with a concise summary).
- Assumptions labeled `checked: <evidence>` | `user-stated` | `unverified`.
- Both `/goal` and plain `<220`-char single-line handoff prompts.
- Explicit pause asking for approval before any code edit.

## References

- [plan-template](assets/plan-template.md): Orchestrator v2 plan structure, embedded `## Execution Protocol`, and `<220`-char handoff templates.
