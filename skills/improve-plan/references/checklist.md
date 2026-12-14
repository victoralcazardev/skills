# Plan analysis checklist

Ask each question of every wave and task. Skip lenses that do not apply, and never pad findings.

## Bounded task-card contract checks

| Check | Question |
| --- | --- |
| Bounded numbered task cards | Does every task carry a numbered ID, one observable behavior, and all fields: `Allowed paths`, `Dependencies`, `Check`, `Done when`, `Stop rule` (optional `Prohibited` / `Human gate` / `Blocked by`)? Split oversized or ambiguous tasks into numbered subtasks. |
| Shared writes and `[serial]` waves | Are `[parallel]` waves strictly disjoint by `Allowed paths`? Flag shared writes or overlapping paths or fixtures, and move overlapping tasks to a `[serial]` wave. |
| Unresolved decisions | Is every unresolved decision listed explicitly, with dependent tasks kept blocked/unready rather than guessing an answer? |
| Pruning | Is any unnecessary, speculative, or duplicate task removed and reported under `Pruned`? |
| Embedded `## Execution Protocol` | Does the plan embed `## Execution Protocol` with: (1) host owns dispatch and timing; serial ordering does not mandate inline execution; on a no-subagent host, `[parallel]` waves run sequentially in topological order without enabling subagents or network, (2) hard-gate 2-line visible progress update after each wave paired with the `[x]` plan edit or next wave's tool call so the loop never stalls, (3) 2-failure / unplanned-decision stop & `human gate` pause, and (4) repo/state check? |
| Human gates | Are all irreversible, paid, deploy, publish, or external-config tasks explicitly marked `human gate`? |
| Assumptions tagged | Is every assumption explicitly marked `checked: <evidence>`, `user-stated`, or `unverified` (zero silent assumptions)? |
| `<220`-char handoffs | Are both `/goal` and plain handoff prompts single-line, `<220` chars, and free of redundant repo path or `Read AGENTS.md` boilerplate? |

## Engineering lenses

| Lens | Question |
| --- | --- |
| Bugs | Would a task, done exactly as written, produce wrong behavior? |
| Fragile assumptions | What does the plan assume about the repo, data, environment, or user that nobody verified? |
| Silent failures | Where can a task fail without anyone noticing? Look for swallowed errors, skipped checks, or empty results treated as success. |
| Edge cases | Does the task handle empty, missing, duplicate, very large, concurrent, and non-ASCII input? First run, re-run, non-interactive shell env? |
| Weak typing / contracts | Are inputs, outputs, and formats defined precisely enough to test? |
| Tests | Does each behavior have a check or test that fails before and passes after? Is any test weakened? |
| Validations | Is input checked at every trust boundary: user, network, file, other process? |
| Docs | Which README, help text, `AGENTS.md`, or changelog line goes stale? |
| Redundancy | Does a task rebuild something the repo, standard library, or an installed dependency already has? Is any task unnecessary or duplicate and ready to prune? |
| Ownership | Is it clear which file, module, or wave owns each change and each decision? |
| Hidden dependencies | Does a task depend on ordering, migrations, env vars, secrets, services, other repos, or generated files? |
| Session lessons | What failed or got corrected in this session that the plan should prevent next time? |
| Security / performance | Security: data exposure, injection, permissions, secret leaks. Performance: quadratic loops, unbounded reads, N+1 calls. |

## Evaluation criteria

Score each criterion `strong` or `weak`, with one line of evidence:

1. Correctness
2. Simplicity
3. Robustness
4. Security
5. Maintainability
6. Bounded-card readiness: numbered one-behavior cards with all six fields, split oversized or ambiguous tasks, disjoint `[parallel]` waves, shared writes moved to `[serial]`, unresolved decisions flagged with blocked tasks unready, unnecessary work pruned under `Pruned`, embedded `## Execution Protocol`, marked `human gate`s, `<220`-char handoffs
7. Clarity of the final output
