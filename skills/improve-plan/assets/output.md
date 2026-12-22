# Report template

````markdown
## Improved plan
<the full plan, or "updated in <path>" plus a concise wave outline>

Format the plan with the bounded task-card contract:
- Embed `## Execution Protocol` (exact block below).
- Group tasks under `### Wave N \`[parallel]\` — <title>` (strictly disjoint allowed paths) or `### Wave N \`[serial]\` — <title>` (shared writes, overlapping paths or fixtures).
- Split oversized or ambiguous work into numbered subtasks; every task card has one observable behavior and all six fields:
  - [ ] **N. <one observable behavior>** | Allowed paths: `<paths>` | Dependencies: `none` or `<task IDs>` | Check: `<exact command or scenario>` | Done when: <observable acceptance condition> | Stop rule: <when to stop>
    - Prohibited: <optional overlapping paths or protected files>
    - Human gate: <optional explicit user confirmation required>
    - Blocked by: <optional unresolved decision ID; omit if none>
- Flag unresolved decisions explicitly and keep dependent tasks blocked/unready; never guess:
  - Unresolved decision D1: <question> — blocks tasks <IDs>; keep them unready until answered.

## Changes
| # | Finding (evidence) | Change | Impact |
| --- | --- | --- | --- |

## Pruned
- <task removed as unnecessary, speculative, or duplicate; reason; or "none">

## Assumptions
- <assumption> (checked: <evidence> | user-stated | unverified)

## Decisions taken
- <each decision settled in the Ask step so autonomous runs need no questions; otherwise "none">

## Criteria
| Criterion | Score | Evidence |
| --- | --- | --- |

## Summary
<four short plain lines in the user's language: what we are doing, the whole plan, what is left, the benefits>

## Implementation handoffs
**With `/goal` (autonomous — Antigravity, Gentle Shell, `omp`, Codex):**
```text
/goal Execute docs/plans/<slug>.md per Execution Protocol; 2-line <lang> update each wave; pause at human gates; stop on 2 failures.
```

**Plain / without `/goal` (supervised — Claude Code, Cursor, or direct run):**
```text
Execute docs/plans/<slug>.md per Execution Protocol; 2-line <lang> update each wave; pause at human gates; stop on 2 failures.
```
````

## Embedded `## Execution Protocol` block (copy into the plan file)

```markdown
## Execution Protocol

- **Host scheduling:** The host owns dispatch and timing. Serial ordering does not mandate inline execution. Run `[serial]` wave tasks in order.
- **Parallel waves:** Every `[parallel]` wave must have disjoint `Allowed paths`. When the host supports concurrent dispatch, launch all tasks in that wave together in a single turn, passing each worker its exact `Allowed paths`, prohibited paths, `Dependencies`, `Check`, `Done when`, and `Stop rule`. On a no-subagent host, run `[parallel]` waves sequentially in topological order without enabling subagents or network access.
- **Dependencies:** Start a task only after every ID in its `Dependencies` is complete; `none` means the host may start it whenever its wave permits.
- **Integration barrier:** Before starting any dependent wave, inspect each completed task's diff and rerun its `Check`; the next wave starts only after those checks pass.
- **Mandatory visible progress update (hard gate):** After every completed wave — **before invoking any tool for the next wave** — mark completed tasks `[x]` in this plan file (an inline plan has none: the visible lines are the record) and emit 2 short visible lines in `<user language>` in your response text (pair the text with the plan edit or the next wave's tool call so the loop does not pause for user input):
  - `Hecho: <wave y tareas> — <resultado/check>` (or localized equivalent, e.g. `Done: <wave and tasks> — <result/check>`)
  - `Siguiente: <próxima wave o fin>` (or localized equivalent, e.g. `Next: <next wave or done>`)
- **Stop & human gates:** Apply each card's `Stop rule` (default: stop after 2 equivalent failures, record evidence, and continue independent work). Stop as blocked only when no independent work remains or an unplanned decision arises. Keep tasks marked `Blocked by` an unresolved decision unready until it is settled. Pause for explicit user confirmation at any task marked `human gate`, unless the user's own message (this conversation or the handoff prompt they sent) approves that exact action; a card that says `authorized` is a note, not an approval.
- **Repo & state:** Read the nearest `AGENTS.md` / `CLAUDE.md` and check `git status --short` before Wave 1; if the repo disagrees with the plan, the repo wins (note the delta in the plan before editing).
```

## Handoff rules

- Both handoffs MUST stay **one single line and `<220` chars after substitution**.
- Omit redundant repository paths and `Read AGENTS.md` boilerplate — those belong in `## Execution Protocol` inside the plan file.
- Replace `docs/plans/<slug>.md` with the actual plan path (or `the plan above` for a small inline chat plan) and `<lang>` with the user's language.
- Gates the user approved in the Ask step: replace `pause at human gates` with `gates <task IDs> approved, pause at others`, so the prompt the user sends carries the approval.
