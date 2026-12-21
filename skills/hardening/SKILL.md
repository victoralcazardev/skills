---
name: hardening
description: "Trigger: harden, improve, audit or clean up existing code or a feature; hazlo mejor, mejora este código. Audit read-only, propose evidence-backed findings, then apply only accepted ones."
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "2.0"
---

## Activation Contract

Use when the user wants existing code or a feature made better: correct, simpler, safer, faster, more observable, more robust, and easier to maintain, with its expected behavior preserved. Work in two phases:

- **Phase 1 (Audit & propose) — read-only, zero edits before acceptance.** Audit, then present a findings table and stop.
- **Phase 2 (Apply).** Apply only the accepted finding IDs, each with its own Check.

For a single known bug, deep architecture redesign, or pre-merge diff review, use a dedicated workflow if available (such as `diagnosing-bugs`, `improve-codebase-architecture`, or `code-review`); otherwise keep the scope strictly to the requested target.

## Hard Rules

- **Zero source edits before the user accepts findings.** Phase 1 ends at the proposal; acceptance authorizes only the accepted finding IDs.
- **Acceptance can come with the request.** "Audit it and fix what you find" accepts the fast-path findings in advance: show the table and go on to Phase 2 for those. Large findings and anything that changes expected behavior still wait.
- **Phase 2 applies only the accepted finding IDs.** Never apply unaccepted or rejected findings, and never bundle extras into an accepted change.
- **Every finding carries all five fields:** Evidence (`path:line` or command output), Consequence (concrete impact or failure mode), Fix (proposed change), Risk (regression or change risk), and Check (exact verification command or scenario). Drop any finding missing a field, without evidence, or without a real consequence.
- **Compose with `ask-juniors`:** verified advice from juniors (or an audit) confirms a finding is real; it never authorizes edits, and findings from `ask-juniors` enter the proposal table and wait for explicit user acceptance.
- **Rerun each accepted finding's Check in Phase 2** and report each check as `<command>: <observed result>` or `not run`. Never invent a check result.
- Preserve expected behavior. Change it only for a correctness, security or performance reason, or an explicit requirement, and state the reason.
- Add no abstraction, dependency, architecture change, broad refactor, speculative improvement or style-only churn. A larger improvement that is risky or out of scope becomes a recommendation, never a silent edit.
- Never weaken, skip or delete a test to make it pass.
- Follow the repo's instructions (`AGENTS.md`/`CLAUDE.md`) and conventions (including any branch, worktree, or task-ledger policy if present). Do not assume external memory or task-ledger tools exist.

## Decision Gates

Classify each accepted finding:

| Finding | Route |
| --- | --- |
| Small: understood, contained risk, resumable from the diff alone | Fast path: implement now with its test, then run its Check and the suite |
| Large, or touches data, auth, public contracts, concurrency, deploy or dependencies | Plan first: use `write-plan` / `improve-plan` if available; otherwise write a concise plan under `docs/plans/<slug>.md` (or repo-local notes) before implementing |
| Plan executed by a weaker, local or unattended model | After planning, use `/plan-to-execution` if available; otherwise break the plan into explicit step-by-step micro-slices with checks |
| User rejects or defers | Record it under Pending (and in `docs/plans/` or repo-local notes if requested); never apply it |

## Execution Steps

1. **Scope.** Take the target the user named. Without one, take the current diff or branch. If the scope is still ambiguous, ask one question.
2. **Understand.** Read the flow, callers, contracts, tests, configuration and conventions. Run the existing focused tests once for a baseline. For a large target, map independent areas in parallel using `repo-scouts` (and `internet-scouts` for external facts) if available, or parallel read-only subagents / direct reads otherwise.
3. **Audit.** Check against [lenses](references/lenses.md): correctness, error handling, security, types and contracts, dead code and redundancy, simplicity, performance, robustness, **observability**, tests, readability, and integration and docs. Keep only findings that fill all five fields (Evidence, Consequence, Fix, Risk, Check). For a large target, run one read-only subagent per area or lens in parallel (when supported); verify each finding's evidence yourself. If you run `ask-juniors`, its verified points enter the proposal table as findings and still wait for acceptance.
4. **Propose (Phase 1 stops here).** Fill the findings table in [templates](assets/templates.md) with the five required fields plus severity and route, ordered by impact. Stop and let the user accept or reject finding IDs, except those the request already accepted. Make zero edits.
5. **Apply (Phase 2).** Touch only accepted finding IDs; rerun each accepted finding's Check.
   - Fast path: implement each accepted item with a test that fails before and passes after. Update the affected docs and help text. Run the finding's Check, the focused tests and the suite.
   - Plan items: hand them to `write-plan` / `improve-plan` (and `/plan-to-execution` when the decision gate says so) if available; otherwise write a concise plan file under `docs/plans/<slug>.md` or the repo's existing notes directory.
6. **Report** with the output contract.

## Output Contract

Use the final report in [templates](assets/templates.md). It covers:
- problems found
- changes made (accepted finding IDs only)
- modified files
- validations run (`command: result`), including each accepted finding's Check
- assumptions
- remaining risks
- pending improvements, with the plan path (e.g., `docs/plans/<slug>.md` or repo-local notes) when one was written

## References

- [lenses](references/lenses.md): what to look for (including the Observability lens), and what not to flag.
- [templates](assets/templates.md): five-field findings table and final report.
