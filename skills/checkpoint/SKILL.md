---
name: checkpoint
description: "Trigger: running out of tokens, quota or context; strategic stop; seguimos mañana; me voy a dormir; punto de control. Measure remaining quota, save work and hand off a resume prompt (Linux / experimental)."
license: Apache-2.0
metadata:
  author: "victor"
  version: "1.0"
  status: "Linux / experimental"
---

> **Status:** Linux / experimental — designed for solo-developer Linux + git workflows with an optional local quota hook.

## Activation Contract

Use when the session must stop soon and the work has to survive into a new session with another agent. The handoff is saved first, always; the skill then measures the remaining quota itself and does the extras only with confirmed headroom: the user's wording never decides it. It saves and hands off; it does not publish.

Use something else when the work is finished and should be pushed or deployed: `close-session`.

## Hard Rules

- Never push, deploy, open a PR or commit on the default branch: on the default branch, create `checkpoint/<yyyy-mm-dd>` first.
- Treat the quota hook as read-only: never pass flags or run commands that spend or reset real usage.
- Stage explicit paths only, scan them for secrets without printing them, and use a Conventional Commit without AI attribution.
- The resume prompt points to files; it never copies plan content.

## Step 1: Measure

Run one shell call using the optional local quota hook:

```bash
hook="${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/quota-check.sh"
if [ -x "$hook" ]; then
  "$hook"
else
  echo "unmeasured"
fi
```

When present and executable, `quota-check.sh` prints JSON with `five_hour` and `seven_day` objects (each with `utilization` 0–100 and `resets_at`), or `{error}` / `unmeasured`.

- **Headroom** only when the reading is valid, `five_hour.utilization < 90` and `seven_day.utilization < 95`, and no context-full or compaction warning shows.
- **No headroom** otherwise — including when `quota-check.sh` is absent or non-executable, returns `unmeasured`, errors, or returns a cached reading: an unmeasured session is treated as nearly exhausted. Other sessions may drain the same window.

Done when the headroom answer and the numbers (or `unmeasured`) are known. Do not argue for continuing: the invocation is the stop signal.

## Step 2: Save the handoff (always, first)

Start no new work, run no checks.

1. Commit this session's files in progress (explicit paths, secret scan as in Hard Rules) as `wip(<scope>): checkpoint <what is half done>`.
2. Append to the feature ledger (`odd/tasks/<feature>.md` `## Log`), or create `docs/plans/checkpoint-<branch, `/` replaced by `-`>.md` when there is none: three to six lines (what is done, what is half done with `path` and the next edit, the next step, any failing check, and `To document:` with every discovery, decision or gotcha of this session that no doc holds yet), then the resume prompt below.
3. Commit that note.
4. If Engram is available, one `mem_save` (type `session_summary`) with the same lines and the note path.

Done when the note with the prompt is committed. Without headroom, go to Step 4.

## Step 3: Extras (only with headroom)

1. Finish the step in progress, not the phase. If it needs more than a few edits, stop at the last state whose check passed.
2. Run that step's check once and record `<command>: <result>`.
3. Commit work units with `work-unit-commits`.
4. Measure again. Still headroom: persist each `To document:` item with `document-knowledge` (`docs/DECISIONS.md`, a runbook, `AGENTS.md`) and remove it from the line; otherwise leave the line for the next session.
5. Refresh the ledger entry and its prompt (tasks checked only with observed evidence), commit ledger and docs.
6. If Engram is available, `mem_save` each durable discovery or decision, then `mem_session_summary` (Goal, Discoveries, Accomplished, Next Steps, Relevant Files).

## Step 4: Report

Reply in the user's language, short, then repeat the saved prompt in one code block:

```markdown
**Quota:** <5h N% resets HH:MM, weekly N% resets <day>; or "unmeasured"> -> <extras done | handoff only>
**Saved:** <branch, commit SHAs, note path, docs updated, Engram: saved | unavailable>
**Pending:** <half-done work, `To document:` items, failing or skipped checks>
**Resume:** paste this in a new session, tonight or after the quota renews:
```

## Resume prompt

In English:

```text
/goal Repository: <absolute path>, branch <branch>. Read <AGENTS.md path>, then <note path> until its last Log entry; recover context with Engram `mem_context` and `mem_search "<feature>"`. If the note has a `To document:` line, document those items first with `document-knowledge`.
Check the real state first: `git status --short` and `git log --oneline -15`; if the note disagrees with the repo, the repo wins: record it in the note.
Continue from the next unfinished task: <task id and one line>. Follow the ledger's checks; after each task commit, update the ledger and give me a two- or three-line report in <user language>.
Do not push or deploy. If a check fails twice or a step needs a decision the ledger does not make, end the goal as blocked and report why.
```
