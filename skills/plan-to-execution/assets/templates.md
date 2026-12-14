# Reusable Plan-to-Execution Templates

Adapt the placeholders to repository conventions. Keep one authoritative ledger; store cards separately and load only the active card. Reuse an existing index or ledger (`odd/tasks/<feature>.md` or `docs/plans/<slug>/00-index.md`) when one already exists; never create a competing ledger or duplicate status table.

## Guide
```markdown
# <Feature> execution guide
Objective: <observable outcome>
Source plan: <verified path and section>
Invariants/settled decisions: <decision + source>
Mandatory order: <IDs or dependency summary>
Optional units: <IDs and rationale>
Checks: <verified command(s), or proposed/unresolved>
Ledger: <single authoritative path>
Next action: <unit ID or decision needed>
```

## Unit card
```markdown
# <ID> — <behavior>
Requirement/source: <ID or plan path/section>
Prerequisites: <IDs>
Goal: <observable result>
Reads: <exact files/paths to read before editing; label unverified paths as proposals>
Allowed writes: <explicit paths only; everything else read-only>
Invariants: <settled constraints and non-goals>
Exact check: <exact configured command>
Expected result: <expected exit/assertion/result>
Stop: <failed check, missing decision, dirty overlap, permission boundary, or repeated failure>
Log: <single authoritative ledger path and row/evidence to update>
TDD evidence (when configured): <RED command + exit + failing assertion>; <GREEN command + exit/result>
Side effects / permissions: <none or explicit pending value>
Rollback boundary: <behavior and files removable independently>
Commit: <intended Conventional Commit subject>
```

## Progress ledger
This ledger is the single authoritative ledger and status table; reuse an existing index or ledger instead of creating a competing one.
```markdown
# <Feature> progress
Repository root: <resolved path>
Instructions: <applicable repo instruction path(s), read before work>
Base: <commit or unknown> | Head: <commit or uncommitted>
Uncommitted changed paths: <observed list>
Next unit: <ID>
Human decisions: <decision, source, or pending>
TDD recovery (when configured): <last RED/GREEN command, exit/result, failing assertion/reason, next action>

| ID | State | Prerequisites | Checks/review evidence | Implementation commit | Blocker or next action |
|---|---|---|---|---|---|
| U01 | pending | — | no evidence | — | start U01 |
```

Use only the states defined in the workflow. Put concise exact command outcomes in evidence; link longer logs rather than copying them into every prompt.
Keep reviewer findings/verdict and human release/GO decision separate from state; `reviewed` does not mean approved. Record a landed implementation commit in the next ordinary ledger update, not a progress-only commit.

## Executor prompt
```text
Resolve <repository root>, read its applicable instructions, then read the execution guide, ledger, and only card <ID>. Reconcile actual repository status before editing. Work only within its scope and explicit authorizations: <values or pending>. For configured TDD, report expected RED before implementation and exact GREEN outcomes; on an unexpected failure, make at most one scoped correction attempt this session, then block with evidence. Preserve unrelated dirty work and never weaken tests/acceptance to force a pass. Stop at pause conditions. Report changed paths, observed check results, current status, rollback boundary, and proposed commit; do not claim review or human approval.
```

## Resume prompt
```text
Resolve <repository root> and read its applicable instructions, then read the guide and ledger and compare them with current diff/status and recent commits. Preserve and report discrepancies; do not infer completion from prose or count a pre-existing RED as fresh evidence for changed requirements. Resume only the recorded next eligible unit <ID>, under the recorded permissions and checks. Stop if the ledger conflicts with repository evidence.
```

## Independent reviewer prompt
```text
In a fresh context, resolve <repository root>, read its applicable instructions, then inspect the relevant requirements, diff, and recorded test evidence. Check behavior, regressions, scope, and missing coverage; run only safe checks authorized by the repository. Return concrete findings with file/line and evidence, or state none found and limitations. Separate this technical verdict from any human release/GO decision and follow native review consent/policy. A reviewer verdict is not human approval.
```
