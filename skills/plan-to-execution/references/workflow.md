# Planning and Recovery Workflow

## Inspect before decomposing
Read the repository's nearest instructions and the complete source plan. Verify referenced files, symbols, project configuration, and the actual test runner from repository evidence. Record source locations for requirements and decisions. Keep settled choices unchanged; mark unresolved assumptions explicitly. Do not bake one repository's paths, model names, policy, or task counts into reusable output.

## Build the graph
Express each unit as a behavior with an observable outcome. Split an aggregate plan item when it hides independent behavior or acceptance. Assign stable IDs (for example, `U01`); list prerequisites and verify the graph is acyclic. Label units mandatory or optional. Map every requirement to one or more IDs, and attach acceptance gates to the units that establish them. Run foundation checks early when later work depends on their result. If architecture is unsettled, block only dependent units and continue independent work; ask one question only for a genuine decision needed now.

## Package for limited context
Create one short guide explaining sequence, invariants, and links. Keep detailed cards separately loadable; an executor loads the guide, ledger, current card, and only relevant target code. Preserve bounded test/log evidence in the ledger and keep bulky output outside prompt context. Treat model context limits and capability as unknown: do not rely on advertised token capacity or promise correctness. A first-unit pilot can expose gaps and calibrate card detail before generating the rest.

Each card states an observable objective, requirement/source, invariant or decision, verified inputs (paths/symbols; mark unverified paths proposed), bounded edit scope, ordered actions, exact configured checks and expected assertions, side effects, non-goals, pause/permission conditions, completion and rollback boundary, and intended Conventional Commit. Keep mutable status only in the ledger. Include red-green-refactor only where project configuration or explicit direction requires it; otherwise use configured checks without inventing TDD.

## Ledger and commits
Maintain one ledger. Every mode uses the same unit states:

| State | Meaning |
|---|---|
| `pending` | Not started. |
| `active` | In progress; at most one unit at a time. |
| `done` | Implemented, its checks observed green, and committed when commits are authorized. |
| `reviewed` | `done`, plus recorded independent technical review evidence. It never means human approval. |
| `blocked` | Stopped with evidence and the next safe action. |
| `waiting-human` | Needs a human decision or gate. |
| `deferred` | Optional unit postponed on purpose. |

Older ledgers may use `implemented-awaiting-review` (now `done`), `self-reviewed` (now `done` with a `self-review` note) and `waiting-F` (now `waiting-human`). Read them as these states; do not rewrite old ledgers just to rename them. Record current unit, base/head, uncommitted changed paths, exact check evidence, next unit, blockers, human decisions, and each unit's implementation commit. When a commit lands, capture its identity in the next ledger update, not a progress-only commit. For test-driven units, preserve the last RED and GREEN command, exit/result, failing assertion or reason, changed paths, and next action. Expected RED before implementation is evidence to proceed to the fix; an unexpected failing GREEN is not. On resume, do not count a pre-existing red failure as fresh evidence for a changed requirement. Status is evidence, not approval. Before resuming, reconcile the ledger against current diff/status and commit history; preserve existing dirty work and never trust summaries alone.

When authorized by repository policy and the user, commit each coherent work unit with code, relevant tests, and docs together. Use Conventional Commits; do not stage everything indiscriminately. A documentary baseline is optional and only for selected authorized plan artifacts. Avoid progress-only or self-hash commits; do not amend history just to update the ledger. Keep rollback boundaries explicit. After an unexpected failure, allow at most one scoped correction attempt per unit per session, then mark it `blocked` with evidence and the next safe action. Never silently alter tests or acceptance criteria to force a pass. Expected RED under configured TDD is not a failed GREEN gate.

## Handoff and review
Provide executor and resume prompts with only required context and explicit editable authorization fields. Begin by resolving the repository root and reading applicable repository instructions (such as `AGENTS.md`). `pending` is not consent. Never convert a planning request into source-edit, commit, push, publish, render, network/API, dependency, or destructive permission.

A fresh independent reviewer should read requirements, the relevant diff, and test evidence, then report findings separately from human release/GO authority. Follow the repository's native review policy and consent requirements; this skill does not replace them. Record review evidence and verdict separately; `reviewed` means an evidenced technical review occurred, never human approval or release authorization. Validate links, IDs, requirement coverage, all mandatory unit gates (including branching paths), and a simulated interruption before handoff. Report unavailable checks honestly.
