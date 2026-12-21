---
name: plan-to-execution
description: "User-invoked breakdown of a hardened plan into a standalone ledger and micro-slices for a single weaker or local unattended executor (not for daily wave orchestration)."
disable-model-invocation: true
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "2.0"
---

## Activation Contract

**User-invoked only (`disable-model-invocation: true`, zero background context load).** Dedicated **solely** to handing an already-hardened plan to a **single weaker or local unattended executor** (a cheaper model such as Haiku, a small local LLM such as Qwen, or a single-agent unattended loop) that needs a standalone `odd/tasks/` (or `docs/plans/<slug>/`) progress ledger and lazy-loaded micro-slices/cards so the executor makes zero design decisions.

**Use the daily `write-plan` + `improve-plan` duo instead** for normal planning and execution where a capable orchestrator runs numbered `[parallel]` / `[serial]` Execution Waves directly from the plan file's embedded `## Execution Protocol`. Only invoke `/plan-to-execution` when a single weak/local executor cannot reliably orchestrate waves on its own.

Planning alone authorizes neither source edits nor commits; write planning documents only when requested.

## Hard Rules

- Inspect repository instructions, the actual plan, referenced paths, and the configured test runner before drafting. Treat unverified paths or commands as proposals, never facts.
- Preserve settled decisions. Resolve architecture before dependent tasks; mark only affected units blocked and continue independent work. Ask one focused question only when a real decision blocks safe progress.
- Decompose by observable behavior, not files or arbitrary size. Give stable IDs, acyclic prerequisites, mandatory/optional status, acceptance gates, and trace every requirement to unit IDs.
- Keep one authoritative progress ledger (`odd/tasks/` or `docs/plans/<slug>/`). Reuse the repository's existing tracker; optional mirrors must be derived from that same source.
- Distinguish expected TDD RED before implementation from unexpected failures after a change; preserve both as evidence and bound correction attempts.
- Planning does not authorize edits, commits, pushes, dependency changes, destructive actions, renders, APIs, or other side effects. Carry permissions as explicit pending values.

## Decision Gates

| Condition | Action |
|---|---|
| Work will be run by a frontier/capable orchestrator (with or without subagents) | Stop and use `write-plan` + `improve-plan` wave orchestration instead; do not create redundant micro-cards |
| Plan was never hardened (unchecked paths, open design questions, no acceptance criteria) | Run `improve-plan` first; decompose its output into micro-slices here |
| Existing tracker (`odd/tasks/` or `docs/plans/`) fits | Extend it; avoid creating a competing ledger |
| Test-driven mode/runner is configured | Put its exact command in affected cards and distinguish expected RED from GREEN failures |
| TDD configuration is unknown or conflicting | Ask before assigning a test-first mode; never infer it from test files |
| Broad plan has risky foundations | Schedule early review/checks before dependent work, not only at the end |
| User asks for an unattended or autonomous run by a small local model | Use [autonomous](references/autonomous.md). It overrides "ask one question", "one correction attempt", and "planning authorizes no commits"; those defaults stay for every other request |
| Plan is high-risk, ambiguous, or hard to reverse | Suggest `/ask-seniors` (manual-only, if installed); for an operational check, run `ask-juniors` (if installed) once per milestone |

## Execution Steps

1. Verify authority, plan, repo state, commands, and decisions; label unknowns. Use `repo-scouts` (and `internet-scouts` for external docs, if installed) to verify paths and commands in parallel when faster than serial reads.
2. Build the traceable dependency graph and concise guide; split aggregate work into behavior-sized micro-slice cards. Keep the source plan's task IDs and carry over its `Dependencies`, `Check`, `Done when`, `Human gate` and `Blocked by`; from then on the ledger, not the source plan, records progress.
3. Add the single ledger, lazy-loaded cards, and executor/resume/reviewer prompts using [workflow](references/workflow.md) and [templates](assets/templates.md).
4. Validate paths, requirement coverage, gates, DAG, and a simulated interruption; offer a first-unit pilot when useful. Prompts start from the resolved repository root and its instructions.
5. Return the plan, unresolved decisions, authorization gaps, and exact next action. Never claim an unrun check or granted approval.

## Output Contract

Name the guide, ledger, and card locations; summarize mandatory sequence, blocked items, checks, and open decisions. State whether execution was authorized. Keep evidence concise and resume-ready.

## References

- Read [workflow](references/workflow.md) when constructing/recovering the plan or handling commits and review.
- Copy/adapt [templates](assets/templates.md) for the guide, ledger, cards, and handoff prompts.
- Read [autonomous](references/autonomous.md) when the user wants a plan a single small local model executes alone, without chat.
