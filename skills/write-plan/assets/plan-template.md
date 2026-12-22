# Implementation Plan: <Feature or Change>

## Goal
<One or two sentences describing the observable outcome.>

## Execution Protocol

- **Host-owned dispatch and timing:** The host owns dispatch and timing: it decides whether to execute each task inline, dispatch a subagent per task, or use another mechanism, and when. Serial ordering does not mandate inline execution.
- **Parallel waves:** For a `[parallel]` wave, the host may launch all tasks concurrently when it supports concurrent dispatch. Every `[parallel]` wave must have disjoint `Allowed paths`. No-subagent hosts execute `[parallel]` waves sequentially in topological order, without enabling subagents or network access.
- **Integration barrier:** Before starting any dependent wave, inspect each completed task's diff and rerun its `Check`; the next wave starts only after those checks pass.
- **Dependencies:** Start a task only after every ID in its `Dependencies` is complete; `none` means the host may start it whenever its wave permits.
- **Bounded task cards:** Every card states its ID + one observable behavior, `Allowed paths` (explicit repo-relative paths; optional `Prohibited` / `Human gate`), `Dependencies` (`none` or explicit task IDs), `Check` (exact command or scenario), `Done when` (observable acceptance condition), and `Stop rule` (e.g. stop after 2 equivalent failures, record evidence, continue independent work).
- **Mandatory visible progress update (hard gate):** After every completed wave — **before invoking any tool for the next wave** — mark completed tasks `[x]` in this plan file (an inline plan has none: the visible lines are the record) and emit 2 short visible lines in `<user language>` in your response text (pair the text with the plan edit or the next wave's tool call so the loop does not pause for user input):
  - `Hecho: <wave y tareas> — <resultado/check>` (or localized equivalent, e.g. `Done: <wave and tasks> — <result/check>`)
  - `Siguiente: <próxima wave o fin>` (or localized equivalent, e.g. `Next: <next wave or done>`)
- **Stop rule & human gates:** Apply each card's `Stop rule` (default: stop after 2 equivalent failures, record evidence, and continue independent work). Pause for explicit user confirmation at any task marked `Human gate`, unless the user's own message (this conversation or the handoff prompt they sent) approves that exact action; a card that says `authorized` is a note, not an approval; stop as blocked when no independent work remains or an unplanned decision arises.
- **Repo & state:** Read the nearest `AGENTS.md` / `CLAUDE.md` and check `git status --short` before Wave 1; if the repo disagrees with the plan, the repo wins (note the delta in the plan before editing).

## Scope
- **In scope:** <concrete deliverables>
- **Out of scope:** <explicitly excluded items to prevent scope creep>

## Decisions & Assumptions
- <Settled decision (`user-stated` | `checked: <evidence>`)>
- <Conservative assumption (`checked: <evidence>` | `unverified`)>

## Execution Waves

### Wave 1 `[parallel]` — <Disjoint work units>
- [ ] **T1 — <one observable behavior>**
  - Allowed paths: `<explicit repo-relative path>`, `<disjoint path>`
  - Dependencies: `none`
  - Check: `<exact command or scenario>`
  - Done when: <observable acceptance condition>
  - Stop rule: Stop after 2 equivalent failures, record evidence, and continue independent work.
  - Prohibited: <sibling write-sets or protected paths; omit if obvious>
  - Precaution: <only where an executor could go wrong; omit if none>
- [ ] **T2 — <one observable behavior>**
  - Allowed paths: `<disjoint explicit paths>`
  - Dependencies: `none`
  - Check: `<exact command or scenario>`
  - Done when: <observable acceptance condition>
  - Stop rule: Stop after 2 equivalent failures, record evidence, and continue independent work.

### Wave 2 `[serial]` — <Dependent integration or verification>
- [ ] **T3 — <one observable behavior>**
  - Allowed paths: `<explicit paths>`
  - Dependencies: `T1`, `T2`
  - Check: `<exact command or scenario>`
  - Done when: <observable acceptance condition>
  - Stop rule: Stop after 2 equivalent failures, record evidence, and continue independent work.
  - Human gate: <omit unless this task needs explicit user confirmation (deploy, publish, paid run, external config)>

## Sample Plan

Concrete example: add a `--json` flag to a report CLI.

### Wave 1 `[parallel]` — Flag parsing and JSON rendering

- [ ] **T1 — `--json` flag parses to true and defaults to false**
  - Allowed paths: `src/cli/args.py`, `tests/test_args_json.py`
  - Dependencies: `none`
  - Check: `pytest tests/test_args_json.py -q`
  - Done when: the new argument test passes and the default remains false.
  - Stop rule: Stop after 2 equivalent failures, record evidence, and continue independent work.

- [ ] **T2 — Report renderer emits valid JSON for empty and populated results**
  - Allowed paths: `src/report/json.py`, `tests/test_report_json.py`
  - Dependencies: `none`
  - Check: `pytest tests/test_report_json.py -q`
  - Done when: an empty result renders `[]` and one record renders a JSON object with `id` and `total`.
  - Stop rule: Stop after 2 equivalent failures, record evidence, and continue independent work.

### Wave 2 `[serial]` — Wire flag to renderer

- [ ] **T3 — `report --json` prints only JSON and exits 0**
  - Allowed paths: `src/cli/main.py`, `tests/test_cli_json.py`
  - Dependencies: `T1`, `T2`
  - Check: `pytest tests/test_cli_json.py -q`
  - Done when: `report --json` prints parseable JSON with no table output, and the table-mode test still passes.
  - Stop rule: Stop after 2 equivalent failures, record evidence, and continue independent work.

## Risks & Rollback (include when high-risk)
- **Risk:** <concrete failure mode>
- **Mitigation / Rollback:** <how to verify safely or revert>

## Final Verification
- `<full test / build / lint command>`

## Implementation Handoffs

Keep each handoff **one single line and `<220` chars after substitution** (omit redundant repo path and `Read AGENTS.md` boilerplate — those live in `## Execution Protocol` above). Replace `<slug>` and `<lang>` with the actual plan path and user language; for a small inline chat plan, replace `docs/plans/<slug>.md` with `the plan above`.

**With `/goal` (autonomous — Antigravity, Gentle Shell, `omp`, Codex):**
```text
/goal Execute docs/plans/<slug>.md per Execution Protocol; 2-line <lang> update each wave; pause at human gates; stop on 2 failures.
```

**Plain / without `/goal` (supervised — Claude Code, Cursor, or direct run):**
```text
Execute docs/plans/<slug>.md per Execution Protocol; 2-line <lang> update each wave; pause at human gates; stop on 2 failures.
```
