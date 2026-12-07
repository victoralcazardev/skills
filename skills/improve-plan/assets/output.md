# Report template

````markdown
## Improved plan
<the full plan, or "updated in <path>" plus a concise wave outline>

Format the plan with the Orchestrator v2 schema:
- Embed `## Execution Protocol` (exact block below).
- Group tasks under `### Wave N \`[parallel]\` — <title>` (strictly disjoint write-sets) or `### Wave N \`[serial]\` — <title>`.
- Write each atomic task (1–3 tightly coupled files) as:
  - [ ] **N. <Action>** | files: `<1–3 paths>` | check: `<command or observable check>` | done when: <observable acceptance>
    - Prohibited: <sibling write-sets or protected paths; omit if obvious>
    - Precaution: <only where an executor could go wrong; omit if none>
    - Human gate: <omit unless explicit user confirmation is required>

## Changes
| # | Finding (evidence) | Change | Impact |
| --- | --- | --- | --- |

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
/goal Execute docs/plans/<slug>.md wave by wave per Execution Protocol; print a 2-line <lang> update after each wave. Pause at human gates; stop on 2 failures.
```

**Plain / without `/goal` (supervised — Claude Code, Cursor, or direct run):**
```text
Execute docs/plans/<slug>.md wave by wave per Execution Protocol; print a 2-line <lang> update after each wave. Pause at human gates; stop on 2 failures.
```
````

## Embedded `## Execution Protocol` block (copy into the plan file)

```markdown
## Execution Protocol

- **Wave execution:** Execute waves in order. For every `[parallel]` wave, launch all tasks in that wave simultaneously in a single turn using one subagent per task, passing each subagent its exact write-set, prohibited paths, and acceptance check. Run `[serial]` wave tasks directly.
- **Mandatory visible progress update (hard gate):** After every completed wave — **before invoking any tool for the next wave** — mark completed tasks `[x]` in this plan file and emit 2 short visible lines in `<user language>` in your response text (pair the text with the plan edit or the next wave's tool call so the loop does not pause for user input):
  - `Hecho: <wave y tareas> — <resultado/check>` (or localized equivalent, e.g. `Done: <wave and tasks> — <result/check>`)
  - `Siguiente: <próxima wave o fin>` (or localized equivalent, e.g. `Next: <next wave or done>`)
- **Stop & human gates:** Stop as blocked if any check fails twice or an unplanned decision arises. Pause for explicit user confirmation at any task marked `human gate`.
- **Repo & state:** Read the nearest `AGENTS.md` / `CLAUDE.md` and check `git status --short` before Wave 1; if the repo disagrees with the plan, the repo wins (note the delta in the plan before editing).
```

## Handoff rules

- Both handoffs MUST stay **one single line and `<220` chars**.
- Omit redundant repository paths and `Read AGENTS.md` boilerplate — those belong in `## Execution Protocol` inside the plan file.
- Replace `docs/plans/<slug>.md` with the actual plan path (or `the plan above` for a small inline chat plan) and `<lang>` with the user's language.
