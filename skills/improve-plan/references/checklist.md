# Plan analysis checklist

Ask each question of every plan step. Skip lenses that do not apply, and never pad the findings.

## Analysis lenses

| Lens | Question |
| --- | --- |
| Bugs | Would a step, done exactly as written, produce wrong behavior? |
| Fragile assumptions | What does the plan assume about the repo, data, environment or user that nobody checked? |
| Silent failures | Where can a step fail without anyone noticing? Look for a swallowed error, a skipped check, or an empty result treated as success. |
| Edge cases | Does the step handle empty, missing, duplicate, very large, concurrent and non-ASCII input? Windows paths, the first run, a re-run? |
| Weak typing / contracts | Are inputs, outputs and formats defined precisely enough to test? |
| Tests | Does each behavior have a test that fails before and passes after? Is any test weakened? |
| Validations | Is input checked at every trust boundary: user, network, file, other process? |
| Docs | Which README, help text, `AGENTS.md` or changelog line goes stale? |
| Redundancy | Does a step rebuild something the repo, the standard library or an installed dependency already has? |
| Ownership | Is it clear which file, module or person owns each change and each decision? |
| Hidden dependencies | Does a step depend on ordering, migrations, env vars, secrets, services, other repos or generated files? |
| Session lessons | What failed or got corrected in this session that the plan should prevent next time? |
| Security / performance | Security: data exposure, injection, permissions. Performance: quadratic loops, unbounded reads, N+1 calls. |

## Evaluation criteria

Score each criterion `strong` or `weak`, with one line of evidence:

1. Correctness
2. Simplicity
3. Robustness
4. Security
5. Maintainability
6. Implementability by weaker agents: explicit, atomic, deterministic, no hidden context
7. Clarity of the final output
