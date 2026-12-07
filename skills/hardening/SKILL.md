---
name: hardening
description: "Trigger: harden, improve, audit or clean up existing code or a feature; hazlo mejor, mejora este código. Audit, propose fixes, then apply small ones or plan large ones."
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "2.0"
---

## Activation Contract

Use when the user wants existing code or a feature made better: correct, simpler, safer, faster, more observable, more robust, and easier to maintain, with its expected behavior preserved. Work in two phases:

1. Audit and propose. This phase is read-only.
2. Apply only what the user accepted.

For a single known bug, deep architecture redesign, or pre-merge diff review, use a dedicated workflow if available (such as `diagnosing-bugs`, `improve-codebase-architecture`, or `code-review`); otherwise keep the scope strictly to the requested target.

## Hard Rules

- Make no source edit before the user accepts findings. Accepting a finding authorizes only that finding.
- Preserve expected behavior. Change it only for a correctness, security or performance reason, or an explicit requirement, and state the reason.
- Add no abstraction, dependency, architecture change, broad refactor, speculative improvement or style-only churn. A larger improvement that is risky or out of scope becomes a recommendation, never a silent edit.
- Never weaken, skip or delete a test to make it pass. Never invent a check result: report each check as `<command>: <observed result>` or `not run`.
- Every finding cites evidence (`path:line`, a command output, or a failing test).
- Follow the repo's instructions (`AGENTS.md`/`CLAUDE.md`) and conventions (including any branch, worktree, or task-ledger policy if present). Do not assume external memory or task-ledger tools exist.

## Decision Gates

Classify each accepted finding:

| Finding | Route |
| --- | --- |
| Small: understood, contained risk, resumable from the diff alone | Fast path: implement now with its test, then run the checks |
| Large, or touches data, auth, public contracts, concurrency, deploy or dependencies | Plan first: use `write-plan` / `improve-plan` if available; otherwise write a concise plan under `docs/plans/<slug>.md` (or repo-local notes) before implementing |
| Plan executed by a weaker, local or unattended model | After planning, use `/plan-to-execution` if available; otherwise break the plan into explicit step-by-step micro-slices with checks |
| User rejects or defers | Record it under Pending (and in `docs/plans/` or repo-local notes if requested); do not apply it |

## Execution Steps

1. **Scope.** Take the target the user named. Without one, take the current diff or branch. If the scope is still ambiguous, ask one question.
2. **Understand.** Read the flow, callers, contracts, tests, configuration and conventions. Run the existing focused tests once for a baseline. For a large target, map independent areas in parallel using `repo-scouts` (and `internet-scouts` for external facts) if available, or parallel read-only subagents / direct reads otherwise.
3. **Audit** against [lenses](references/lenses.md): correctness, error handling, security, types and contracts, dead code and redundancy, simplicity, performance, robustness, **observability**, tests, readability, and integration and docs. Drop findings without evidence or real impact. For a large target, run one read-only subagent per area or lens in parallel (when supported); verify each finding's evidence yourself before proposing it.
4. **Propose.** Use the findings table in [templates](assets/templates.md): severity, evidence, fix, route (fast path or plan) and risk. Order it by impact. Stop and let the user accept, reject or debate each finding.
5. **Apply.**
   - Fast path: implement each accepted item with a test that fails before and passes after. Update the affected docs and help text. Run the focused tests and the suite.
   - Plan items: hand them to `write-plan` / `improve-plan` (and `/plan-to-execution` when the decision gate says so) if available; otherwise write a concise plan file under `docs/plans/<slug>.md` or the repo's existing notes directory.
6. **Report** with the output contract.

## Output Contract

Use the final report in [templates](assets/templates.md). It covers:
- problems found
- changes made
- modified files
- validations run (`command: result`) or recommended
- assumptions
- remaining risks
- pending improvements, with the plan path (e.g., `docs/plans/<slug>.md` or repo-local notes) when one was written

## References

- [lenses](references/lenses.md): what to look for (including the Observability lens), and what not to flag.
- [templates](assets/templates.md): findings table and final report.
