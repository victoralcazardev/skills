---
name: checkpoint
description: "Trigger: running out of tokens, quota or context; strategic stop; seguimos mañana; me voy a dormir; punto de control. Measure remaining quota, save work and hand off a resume prompt (Linux / experimental)."
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "1.1"
  status: "Linux / experimental"
---

> **Status:** Linux / experimental — designed for solo-developer Linux + git workflows with an optional `~/.config/skills/quota-check.sh` hook (falls back cleanly to `unmeasured`).

## Activation Contract

Use when the session must stop soon and the work has to survive into a new session with another agent. The handoff is always saved before any extra; the skill measures the remaining quota itself and does the extras only with confirmed headroom: the user's wording never decides it. It saves and hands off; it does not publish.

A session that changed no files has nothing to commit: skip Steps 1-3 and give the handoff in chat (goal, findings, next step). A plain goodbye with no unfinished work needs no checkpoint at all.

Use something else when the work is finished and should be pushed or deployed: `close-session`.

## Hard Rules

- Never push, deploy, open a PR or commit on the default branch: on the default branch, create `checkpoint/<yyyy-mm-dd>` first.
- Treat the quota hook as read-only: never pass flags or run commands that spend or reset real usage.
- Stage explicit paths only, scan them for secrets without printing them, and use a Conventional Commit without AI attribution.
- The resume prompt is a single line under 220 characters pointing to the checkpoint note; never paste plan content, absolute repo paths, or `Read AGENTS.md` boilerplate into it.
- Persisting `To document:` items keeps `document-knowledge`'s permission tiers even when that skill is absent: **Direct** — update an existing non-root repo doc or add one line to a nested area `AGENTS.md`, for verified non-derivable facts only; **Confirm** — new doc, structural change, deletion, root `AGENTS.md` / `CLAUDE.md` pointer, or skill proposal, only after explicit authorization; **Propose only** — read-only session, write nothing. Items needing Confirm or Propose only stay in `To document:` until authorized.

## Step 1: Measure

Run one shell call using the optional local quota hook:

```bash
hook="${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/quota-check.sh"
if [ -x "$hook" ]; then
  timeout 15 "$hook" || echo "unmeasured"   # a hung probe must never cost the handoff
else
  echo "unmeasured"
fi
```

When present and executable, `quota-check.sh` prints JSON with `five_hour` and `seven_day` objects (each with `utilization` 0–100 and `resets_at`), or `{error}` / `unmeasured`.

- **Headroom** only when the reading is valid (`five_hour` and `seven_day` objects with numeric `utilization` in 0–100 and `resets_at`), `five_hour.utilization < 90` and `seven_day.utilization < 95`, and no context-full or compaction warning shows.
- **No headroom** otherwise — including when `quota-check.sh` is absent or non-executable, exits non-zero, returns `unmeasured`, errors, returns malformed or partial JSON, non-numeric or out-of-range `utilization`, or an observable cached/stale reading: an unmeasured session is treated as nearly exhausted. Freshness is checked only when observable; when no cached or stale signal is present, do not assume stale and do not invent extra hook fields. Other sessions may drain the same window.

Done when the headroom answer and the numbers (or `unmeasured`) are known. Do not argue for continuing: the invocation is the stop signal.

## Step 2: Save the handoff (always, first)

Start no new work, run no checks.

1. Commit this session's files in progress (explicit paths, secret scan as in Hard Rules) as `wip(<scope>): checkpoint <what is half done>`.
2. Choose the checkpoint note: if the repo uses `odd/tasks/` and has an active feature ledger (`odd/tasks/<feature>.md`), append to its `## Log`; otherwise create or update `docs/plans/checkpoint-<branch, `/` replaced by `-`>.md`. Embed all resume context inside this note so the pasted resume prompt stays tiny (`< 220` chars); the note must contain every field below (only `Repo & memory cues` is optional):
   - **Goal:** session/feature goal.
   - **Branch & state:** current branch, HEAD SHA, what is done, and what is half done (`path` + exact next edit).
   - **Last valid check:** `<command>: <observed result>` (or `none run`).
   - **Outstanding work:** remaining unfinished tasks/waves.
   - **Blockers:** current blockers (or `none`).
   - **Decisions:** key decisions settled so far (or `none`).
   - **Next task:** next unfinished task (ID/title) and the verification command to run.
   - **Repo & memory cues (optional):** pointer to repo `AGENTS.md`/`CLAUDE.md` rules if relevant, "if the note disagrees with `git status`/`git log`, the repo wins — update the note", and optional Engram recovery (`mem_context` / `mem_search "<feature>"`) if available.
   - **`To document:`** every discovery, decision, or gotcha not yet in docs, tagged with its permission tier; the next session persists Direct items first (with `document-knowledge` if available, otherwise the same Direct tier) and keeps Confirm or Propose-only items here until authorized.
   - **`Safety & stop rules:`** do not push, publish, or deploy without explicit authorization; stop after 2 equivalent failures and report evidence; keep `To document:` permission tiers enforced (Confirm and Propose-only items stay unapplied until authorized); never fabricate checks or skip repo rules.
   - **Resume prompt:** the filled single-line prompt from `## Resume prompt` below.
3. Commit that note.
4. If Engram is available, run one `mem_save` (type `session_summary`) with the same summary and note path; otherwise skip.

Done when the note with the prompt is committed. Without headroom, go to Step 4.

## Step 3: Extras (only with headroom)

1. Finish the step in progress, not the phase. If it needs more than a few edits, stop at the last state whose check passed.
2. Run that step's check once and record `<command>: <result>`.
3. Commit completed work units with `work-unit-commits` if available; otherwise group them into clean, reviewable Conventional Commits.
4. Measure again. If headroom remains, persist `To document:` items under the Hard Rules permission tiers — with `document-knowledge` if installed, otherwise the same tiers directly. Write only Direct items and clear them; keep Confirm and Propose-only items in `To document:` until authorized.
5. Refresh the checkpoint note (or `odd/tasks/` ledger entry, if used) and its resume prompt — mark tasks done only with observed evidence — then commit the note and docs.
6. If Engram is available, `mem_save` each durable discovery or decision, then `mem_session_summary` (Goal, Discoveries, Accomplished, Next Steps, Relevant Files); otherwise skip.

## Step 4: Report

Reply in the user's language, short, then print the filled single-line resume pointer in a code block:

```markdown
**Quota:** <5h N% resets HH:MM, weekly N% resets <day>; or "unmeasured"> -> <extras done | handoff only>
**Saved:** <branch, commit SHAs, note path, docs updated, Engram: saved | unavailable>
**Pending:** <half-done work, `To document:` items, failing or skipped checks>
**Resume:** paste one of these in a new session, tonight or after the quota renews:
```

## Resume prompt

Emit **one filled single-line resume pointer** in English. Prefix `/goal ` only when autonomous continuation was requested (Antigravity, Gentle Shell, `omp`, Codex); omit it for supervised sessions (Claude Code, Cursor). Do not add absolute repo paths or `Read AGENTS.md` boilerplate — all context, checks, `To document:` items, safety/stop rules, and optional Engram cues live inside `<note-path>`.

```text
Resume <note-path> on <branch>. Verify git status, persist authorized docs, continue next task. Follow note safety/stop rules. Reply in <lang>.
```

After substitution, verify the final line is **under 220 characters**. If a long path pushes it over, shorten only non-essential phrasing — never drop `<note-path>` or `<branch>`.
