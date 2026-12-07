---
name: hardening
description: "Trigger: harden, improve, audit or clean up existing code or a feature; hazlo mejor, mejora este código. Audit, propose fixes, then apply small ones or plan large ones."
license: Apache-2.0
metadata:
  author: "victor"
  version: "1.0"
---

## Activation Contract

Use when the user wants existing code or a feature made better: correct, simpler, safer, faster, more robust and easier to maintain, with its expected behavior preserved. Work in two phases:

1. Audit and propose. This phase is read-only.
2. Apply only what the user accepted.

Use something else for a single known bug (`diagnosing-bugs`), for architecture deepening (`improve-codebase-architecture`), or for reviewing a diff before merge (`code-review`).

## Hard Rules

- Make no source edit before the user accepts findings. Accepting a finding authorizes only that finding.
- Preserve expected behavior. Change it only for a correctness, security or performance reason, or an explicit requirement, and state the reason.
- Add no abstraction, dependency, architecture change, broad refactor, speculative improvement or style-only churn. A larger improvement that is risky or out of scope becomes a recommendation, never a silent edit.
- Never weaken, skip or delete a test to make it pass. Never invent a check result: report each check as `<command>: <observed result>` or `not run`.
- Every finding cites evidence (`path:line`, a command output, or a failing test).
- Follow the repo's instructions (`AGENTS.md`/`CLAUDE.md`), conventions and worktree rule.

## Decision Gates

Classify each accepted finding:

| Finding | Route |
| --- | --- |
| Small: understood, contained risk, resumable from the diff alone | Fast path: implement now with its test, then run the checks |
| Large, or touches data, auth, public contracts, concurrency, deploy or dependencies | Plan: `improve-plan`, then implement in this session or a new one |
| Plan executed by a weaker, local or unattended model | After `improve-plan`, also `plan-to-execution` |
| User rejects or defers | Record it under Pending; do not apply it |

## Execution Steps

1. **Scope.** Take the target the user named. Without one, take the current diff or branch. If the scope is still ambiguous, ask one question.
2. **Understand.** Read the flow, callers, contracts, tests, configuration and conventions. Run the existing focused tests once for a baseline. You lead this task: for a large target, map independent areas in parallel with `repo-scouts` (or `internet-scouts` for web facts) instead of reading everything yourself.
3. **Audit** with [lenses](references/lenses.md). Drop findings without evidence or real impact. Large target: one read-only subagent per area or lens, in parallel; you verify each finding's evidence before proposing it.
4. **Propose.** Use the findings table in [templates](assets/templates.md): severity, evidence, fix, route (fast path or plan) and risk. Order it by impact. Stop and let the user accept, reject or debate each finding.
5. **Apply.**
   - Fast path: implement each accepted item with a test that fails before and passes after. Update the affected docs and help text. Run the focused tests and the suite.
   - Plan items: hand them to `improve-plan`, then to `plan-to-execution` when the decision gate says so.
6. **Report** with the output contract.

## Output Contract

Use the final report in [templates](assets/templates.md). It covers:
- problems found
- changes made
- modified files
- validations run (`command: result`) or recommended
- assumptions
- remaining risks
- pending improvements, with the plan path when one was written

## References

- [lenses](references/lenses.md): what to look for, and what not to flag.
- [templates](assets/templates.md): findings table and final report.
