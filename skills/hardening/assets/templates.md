# Hardening templates

## Findings table (proposal, before any edit)

```markdown
| # | Severity | Finding (evidence) | Proposed fix | Route | Risk |
| --- | --- | --- | --- | --- | --- |
| 1 | high | <problem> (`path:line`) | <smallest fix that works> | fast path | none |
| 2 | medium | <problem> (`path:line`) | <fix> | plan | public API contract |

Baseline: <test command>: <observed result>
Reply with the numbers to apply, reject or discuss (for example: "apply 1, 3; discuss 2").
```

Severity:
- `high`: wrong behavior, data loss or a security gap.
- `medium`: likely failure under realistic conditions, or a missing test for important behavior.
- `low`: maintainability or readability with a clear payoff.

## Final report

```markdown
**Problems found:** <count by severity; each one-line with evidence>
**Changes made:** <finding #: what changed>
**Modified files:** <paths>
**Validations:** <command: observed result>, one per line; recommended checks marked "not run"
**Assumptions:** <assumption (unverified | user-stated | checked)>
**Remaining risks:** <risk, or "none known">
**Pending:** <rejected, deferred or planned findings; link to `docs/plans/<slug>.md` or repo-local notes when written>
```
