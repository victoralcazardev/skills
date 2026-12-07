# Autonomous mode (unattended run by a small local model)

Use only when the user asks for a plan that a small local model (Qwen class) executes alone, without
chat. You are the frontier planner. Do not ask questions: make conservative assumptions and record
them in the index. Requesting this mode authorizes local commits per task (never push); write that
permission into the index.

Inputs (take from the user message, otherwise infer from the repo and record the inference):
`{{REPO}}` repository path, `{{PLAN_SLUG}}` kebab-case name, `{{VERIFY_COMMANDS}}` commands that prove
the suite is green (tests, lint, typecheck).

## Layout

Create `odd/tasks/{{PLAN_SLUG}}/` or `docs/plans/{{PLAN_SLUG}}/` in `{{REPO}}` (matching whichever active task/plan folder the repo already uses; leave legacy folders untouched).

- `00-index.md`: mission, autonomy rules, session-start protocol, task order, status table (columns:
  id, phase, task, status, commit, notes), RUN-LOG schema, decision policy, failure policy, human
  gates, stop condition, final report. The status table here is the single authoritative ledger.
- `F<n>.md`: atomic phase tasks, one card per task.
- `RUN-LOG.md`: append-only, empty template.

Output only the plan, as concise imperative Markdown. Minimize context: the executor must be able to
work from the index plus one task file.

End your reply with one final prompt, in a code block, that starts with `/goal ` (persistent
autonomous goal mode in Antigravity, Gentle Shell, `omp`, or Codex; omit `/goal ` for plain
supervised harnesses) so the small local workhorse model can start its full implementation phase.
One paragraph: `{{REPO}}`, the index path, whether helpers are allowed (see Subagents), the
session-start protocol, the execution loop, the stop condition, and the final report. No plan
content beyond those pointers.

## Session start (also after compaction)

The executor reads, in order: `AGENTS.md` if present, index section 0, the last 40 lines of
`RUN-LOG.md`, `git log --oneline -15`. It picks the next unblocked task from the status table and
opens only that task file.

## Every task card specifies

Use the unit card from [templates](../assets/templates.md), plus three fields: exact expected
output, a smoke check, and a fallback. If no automated test is possible, define a concrete smoke or
inspection check.

## Execution loop (copy into the index)

Write or update the test first (when tests/TDD are configured), implement, run `{{VERIFY_COMMANDS}}`, smoke check, append to `RUN-LOG.md`, update the status
table, make one commit, continue. Commit and log after every task. State lives in files, not chat.

## Statuses

The states in [workflow](workflow.md), unchanged.

## Autonomy

- Never ask.
- Ambiguity: choose the smallest change that keeps the suite green, matches the vision/design, and
  stays reversible. Log the decision in `RUN-LOG.md`.
- Human gates: mark the task `waiting-human` and continue. Dependencies may treat `waiting-human` as
  satisfied; record that assumption in `RUN-LOG.md`.

## Failure budget

Same task failing 3 times: restore only that task's uncommitted files, mark the task and its
dependents `blocked`, continue with the next independent task. Never delete or weaken tests.

## Subagents

The executor writes all code itself. By default it uses no subagents and no web, so nothing leaves
the machine. Only when the user says so in the request ("puede usar scouts", "con ayuda"), allow
read-only scouts (repo or web) and one reviewer on the harness's configured models; write that
permission into the index.

Review checkpoint: collect scout findings, fix blockers, keep the task `done` and write `self-review`
in its notes column. The executor's own scouts are not an independent reviewer, so only a later
independent review moves it to `reviewed`.

## Safety

No push, no vendor changes, no destructive operations. Experiments only in `/tmp`. Docs and comments
in English; preserve existing user-facing copy language.

## Stop condition and final report

Stop only when every status row is `done`, `reviewed`, `waiting-human`, `blocked`, or `deferred`.
Then write a closing `RUN-LOG.md` entry and a final report in the user's language: done tasks with commits,
blocked reasons, `waiting-human` items, actions the human must take.
