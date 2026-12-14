# Hardening templates

## Findings table (Phase 1 proposal, before any edit)

```markdown
| ID | Severity | Evidence | Consequence | Fix | Risk | Route | Check |
| --- | --- | --- | --- | --- | --- | --- | --- |
| F1 | high | <path:line or command output> | <concrete impact or failure mode> | <smallest fix that works> | <regression or change risk> | fast path | <exact verification command or scenario> |
| F2 | medium | <path:line or command output> | <concrete impact or failure mode> | <fix> | public API contract | plan | <exact verification command or scenario> |

Baseline: <test command>: <observed result>
Reply with accepted finding IDs only (for example: "accept F1"; "reject F2").
No edits are made before acceptance; only accepted IDs are applied.
```

Fields (every finding requires all five; omit or drop the finding if any is missing):
- **Evidence**: `path:line` or command output proving the problem exists.
- **Consequence**: concrete impact or failure mode if left unfixed.
- **Fix**: proposed change.
- **Risk**: regression or change risk.
- **Check**: exact verification command or scenario, rerun after applying the finding.

Severity:
- `high`: wrong behavior, data loss or a security gap.
- `medium`: likely failure under realistic conditions, or a missing test for important behavior.
- `low`: maintainability or readability with a clear payoff.

## Final report

```markdown
**Problems found:** <count by severity; each one-line with evidence>
**Changes made:** <accepted finding ID: what changed>
**Modified files:** <paths>
**Validations:** <command: observed result>, one per line; each accepted finding's Check included; recommended checks marked "not run"
**Assumptions:** <assumption (unverified | user-stated | checked)>
**Remaining risks:** <risk, or "none known">
**Pending:** <rejected, deferred or planned findings; link to `docs/plans/<slug>.md` or repo-local notes when written>
```
