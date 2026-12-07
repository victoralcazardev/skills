# Implementation Plan: <Feature or Change>

## Goal
<One or two sentences describing the observable outcome.>

## Execution Protocol

- **Wave execution:** Execute waves in order. For every `[parallel]` wave, launch all tasks in that wave simultaneously in a single turn using one subagent per task, passing each subagent its exact write-set, prohibited paths, and acceptance check. Run `[serial]` wave tasks directly.
- **Mandatory visible progress update (hard gate):** After every completed wave — **before invoking any tool for the next wave** — mark completed tasks `[x]` in this plan file and emit 2 short visible lines in `<user language>` in your response text (pair the text with the plan edit or the next wave's tool call so the loop does not pause for user input):
  - `Hecho: <wave y tareas> — <resultado/check>` (or localized equivalent, e.g. `Done: <wave and tasks> — <result/check>`)
  - `Siguiente: <próxima wave o fin>` (or localized equivalent, e.g. `Next: <next wave or done>`)
- **Stop & human gates:** Stop as blocked if any check fails twice or an unplanned decision arises. Pause for explicit user confirmation at any task marked `human gate`.
- **Repo & state:** Read the nearest `AGENTS.md` / `CLAUDE.md` and check `git status --short` before Wave 1; if the repo disagrees with the plan, the repo wins (note the delta in the plan before editing).

## Scope
- **In scope:** <concrete deliverables>
- **Out of scope:** <explicitly excluded items to prevent scope creep>

## Decisions & Assumptions
- <Settled decision (`user-stated` | `checked: <evidence>`)>
- <Conservative assumption (`checked: <evidence>` | `unverified`)>

## Execution Waves

### Wave 1 `[parallel]` — <Disjoint work units>
- [ ] **1. <Atomic task>** | files: `<1–3 tightly coupled paths>` | check: `<exact command or observable check>` | done when: <observable acceptance>
  - Prohibited: <sibling write-sets or protected paths; omit if obvious>
  - Precaution: <only where an executor could go wrong; omit if none>
- [ ] **2. <Atomic task>** | files: `<1–3 disjoint paths>` | check: `<exact command or observable check>` | done when: <observable acceptance>

### Wave 2 `[serial]` — <Dependent integration or verification>
- [ ] **3. <Atomic task (depends on Wave 1)>** | files: `<1–3 tightly coupled paths>` | check: `<exact command or observable check>` | done when: <observable acceptance>
  - Human gate: <omit unless this task needs explicit user confirmation (deploy, publish, paid run, external config)>

## Risks & Rollback (include when high-risk)
- **Risk:** <concrete failure mode>
- **Mitigation / Rollback:** <how to verify safely or revert>

## Final Verification
- `<full test / build / lint command>`

## Implementation Handoffs

Keep each handoff **one single line and `<220` chars** (omit redundant repo path and `Read AGENTS.md` boilerplate — those live in `## Execution Protocol` above). Replace `<slug>` and `<lang>` with the actual plan path and user language; for a small inline chat plan, replace `docs/plans/<slug>.md` with `the plan above`.

**With `/goal` (autonomous — Antigravity, Gentle Shell, `omp`, Codex):**
```text
/goal Execute docs/plans/<slug>.md wave by wave per Execution Protocol; print a 2-line <lang> update after each wave. Pause at human gates; stop on 2 failures.
```

**Plain / without `/goal` (supervised — Claude Code, Cursor, or direct run):**
```text
Execute docs/plans/<slug>.md wave by wave per Execution Protocol; print a 2-line <lang> update after each wave. Pause at human gates; stop on 2 failures.
```
