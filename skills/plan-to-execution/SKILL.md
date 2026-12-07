---
name: plan-to-execution
description: "Trigger: plan breakdown, execution handoff, weaker or cheaper model, Haiku, local LLM, qwen, unattended plan. Turn a plan into small verified work units a less capable agent can execute."
license: Apache-2.0
metadata:
  author: "victor"
  version: "1.2"
---

## Activation Contract
Use when asked to break down an existing software plan, prepare an execution handoff, or adapt planned work for an executor less capable than the planner (a cheaper model such as Haiku, a local LLM such as Qwen, or an unattended run). The goal: every unit is so explicit that the executor makes no design decision and errors stay rare. Planning alone authorizes neither source edits nor commits; write planning documents only when requested.

## Hard Rules
- Inspect repository instructions, the actual plan, referenced paths, and configured test runner before drafting. Treat unverified paths or commands as proposals, never facts.
- Preserve settled decisions. Resolve architecture before dependent tasks; mark only affected units blocked and continue independent work. Ask one focused question only when a real decision blocks safe progress.
- Decompose by observable behavior, not files or arbitrary size. Give stable IDs, acyclic prerequisites, mandatory/optional status, acceptance gates, and trace every requirement to unit IDs.
- Keep one authoritative progress ledger. Reuse the repository's existing tracker; optional mirrors must be derived from that same source.
- Distinguish expected TDD RED before implementation from unexpected failures after a change; preserve both as evidence and bound correction attempts.
- Planning does not authorize edits, commits, pushes, dependency changes, destructive actions, renders, APIs, or other side effects. Carry permissions as explicit pending values.

## Decision Gates
| Condition | Action |
|---|---|
| Plan was never hardened (unchecked paths, open design questions, no acceptance criteria) | Run `improve-plan` first; decompose its output. |
| Existing tracker fits | Extend it; avoid a competing ledger. |
| Test-driven mode/runner is configured | Put its exact command in affected cards and distinguish expected RED from GREEN failures. |
| TDD configuration is unknown or conflicting | Ask before assigning a test-first mode; never infer it from test files. |
| Broad plan has risky foundations | Schedule early review/checks before dependent work, not only at the end. |
| User asks for an unattended or autonomous run by a small local model (Qwen) | Use [autonomous](references/autonomous.md). It overrides "ask one question", "one correction attempt" and "planning authorizes no commits" below; those defaults stay for every other request. |
| A decision, plan or approach is high-risk, ambiguous or hard to reverse and a high-value outside review could change it | Suggest that the user run `/ask-seniors` (senior panel); the seniors are manual only, so never run them yourself. For an operational check of the plan, you may run `/ask-juniors` once per milestone. |

## Execution Steps
1. Verify authority, plan, repo state, commands, and decisions; label unknowns. You lead this task: use `repo-scouts` (and `internet-scouts` for external docs) to check paths and commands in parallel when that is faster than reading them yourself.
2. Build the traceable dependency graph and concise guide; split aggregate work into behavior-sized cards.
3. Add the single ledger, lazy-loaded cards, and executor/resume/reviewer prompts using [workflow](references/workflow.md) and [templates](assets/templates.md).
4. Validate paths, requirement coverage, gates, DAG, and a simulated interruption; offer a first-unit pilot when useful. Prompts start from the resolved repository root and its instructions.
5. Return the plan, unresolved decisions, authorization gaps, and exact next action. Never claim an unrun check or granted approval.

## Output Contract
Name the guide, ledger, and card locations; summarize mandatory sequence, blocked items, checks, and open decisions. State whether execution was authorized. Keep evidence concise and resume-ready.

## References
- Read [workflow](references/workflow.md) when constructing/recovering the plan or handling commits and review.
- Copy/adapt [templates](assets/templates.md) for the guide, ledger, cards, and handoff prompts.
- Read [autonomous](references/autonomous.md) when the user wants a plan a small local model executes alone, without chat.
