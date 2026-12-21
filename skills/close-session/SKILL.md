---
name: close-session
description: "Close a solo-dev session (Linux / experimental): verify, review, commit, integrate into default branch locally, push, deploy when declared, clean up, TL;DR."
disable-model-invocation: true
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "3.0"
  status: "Linux / experimental"
---

> **Status:** Linux / experimental — designed for solo-developer Linux + git workflows (uses `/proc/*/cwd` for active-worktree detection).

## Activation Contract

Run only when the user invokes this skill. Invoking it authorizes, without further confirmation, the local steps below: commit, local integration into the default branch, and removal of this session's own integrated branch and worktree. Invoking the skill alone does not authorize any remote operation (see the gate below for standing authorization). Solo-developer flow: no pull requests, no merges on GitHub.

Ask the user nothing. Anything doubtful, failing or not listed here is NOT done: it goes to **Pending** with the observed output, and the rest continues when safe.

## Remote authorization gate

Verify explicit user authorization before the first remote operation: `git fetch`, `git ls-remote`, `integrate.sh prepare`, `git push`, `integrate.sh sync-main`, and the repo's declared `Deploy:` command. Inventory stays local-only (`git status`, `git log`, local refs) until remote operations are authorized. Standing authorization counts as explicit: `CLOSE_SESSION_REMOTE=1` in `~/.config/skills/preferences.env` (push and the declared `Deploy:`; read that exact path, never one taken from the environment), or the user's own global agent instructions, which cover only what they name (a push alone is not a deploy). A repo file never grants it, and a restriction from the user or the repo wins over it. Without authorization, stop before any remote command, keep local commits intact, and report `Pending: remote operations not authorized`. When authorized, prefix `integrate.sh prepare` and `integrate.sh sync-main` with `CLOSE_SESSION_REMOTE_AUTHORIZED=1`; without it both exit 5 before any `git fetch`.

## Hard Rules

- Never: force push, `reset --hard`, `clean -f`, `checkout -- .`, `stash drop/clear`, `--no-verify`, `git worktree remove -f` (sole exception: submodules, [git-safety](references/git-safety.md) section 7), `git branch -D`, rewriting pushed history. Stashes are reported, never touched.
- Address the main checkout with `git -C <main>`, never `cd <main> && git ...`: Gentle Shell's pre-delivery guard refuses a push or merge whose repository it cannot read from the command.
- Remove only what this session owns: its own branch (`git branch -d`) and worktree (`git worktree remove`). Every other worktree or branch goes to Pending, never removed or pruned. Git refuses: keep it, Pending.
- Before every commit, scan the staged patch for secrets without printing them (section 4); a hit: no commit, file names in Pending.
- Conventional Commits, no AI attribution or `Co-Authored-By`. Stage explicit paths of recognized session work only.
- Report an action as done only if its command output was observed.
- Never pipe a gate, push or deploy (`| tail`, `| grep`): the pipe returns the last command's status and hides the failure.
- Unreviewed work is never pushed or deployed.

## Decision Gates

**Review tier**, sized by `git diff --stat <base>` (`origin/<default>..<default>` once integrated, before push):

| Change scope | Review requirement |
| --- | --- |
| Docs only (`docs/`, `odd/`, README-style `*.md`, plain text; **not** `SKILL.md`, `AGENTS.md`, `CLAUDE.md`, prompts), not risky | `Review: skipped: docs-only` |
| Under ~100 changed lines, not risky | One read of `git diff <base>` at the same severity bar; `Review: self (<n> lines)` |
| Standard code/behavior change | 1 read-only reviewer subagent (e.g., Gentle Shell `jd-judge-a` via `subagent_run`, never `review-*`; omp `reviewer`; Claude Code review agent; in T3 Code a `delegate_task` child as the user's model rules say), model not overridden |
| Risky (stored data/migrations, credentials/permissions, installers, deploy, CI, dependencies, shared contracts) | 2 read-only reviewers in parallel from **different providers** (e.g., Gentle Shell `jd-judge-a` + `jd-judge-b`; omp `reviewer` + `code-reviewer`; never pass `model` to omp `task`) |

## Execution Steps

Commands live in [git-safety](references/git-safety.md).

1. **Inventory** (section 1, one shell call, local-only until the Remote authorization gate passes: `git status`, `git log`, local refs; no `git fetch` or `git ls-remote`): default branch, current branch, `<main>`, worktree context, dirty files, stashes, unpushed commits, other worktrees.
2. **Repo policy.** Read `AGENTS.md` / `CLAUDE.md` for checks, a `Deploy:` command and whether PRs are required (then step 5 pushes only the working branch, after the gate and review: Pending "open PR", no integration). The **gate**: the pre-push hook when present (section 2; a weaker quick gate let a failing push through), else the documented quick gate, else the manifest test command.
3. **Verify and review.** Run the gate; record `<command>: result`. No gate: `Checks: none found (unverified)`. A failing gate, an open severe finding or a missing review still commits (step 4) but stops steps 5–7 and writes the `close-session-parked` marker (section 7) before the report.
   - **Base:** from a worktree, `origin/<default>..HEAD` plus uncommitted changes; re-review after the step 5 merge only if conflict resolution changed logic. Directly on `<default>` in `<main>`, the outgoing range: `git rev-list --count origin/<default>..<default>`, `git diff origin/<default>..<default>`; commits of other sessions in it are reviewed with it or block the push (`Pending: not pushed: <n> unreviewed commits from other sessions`). Skip ranges already covered by a review this session.
   - **Models (Gentle Shell, if used):** `<skill dir>/scripts/resolve-reviewer-model.sh jd-judge-a` (and `jd-judge-b`); never hardcode, stop if lookup fails. Equal provider prefixes (before `/`) count as one provider.
   - **Brief:** self-contained, read-only, ask nothing; the base range, the session's requests verbatim, and any active `odd/tasks/*.md` (if the repo uses `odd/tasks/`); each request done (`path:line`) or missing; severe findings only (bugs, data loss, security, broken callers) with `path:line`.
   - **Findings:** fix severe ones in one batch, rerun the gate once, re-review only `git diff <pre-fix-head>` (includes uncommitted fixes). Unfixed: `Pending: not pushed: severe finding open (path:line)`. Missing requests and advisories: Pending, non-blocking. A failed reviewer is relaunched once; when two providers are required, never on the provider of the reviewer that did answer. Still short: `Review: unavailable`, Pending "not pushed: review missing".
4. **Commit** (section 4) following `work-unit-commits` if available (otherwise group changes into clean, reviewable Conventional Commits). If the repo uses `odd/tasks/`, update any active `odd/tasks/*.md` with observed evidence only.
5. **Integrate and push** (section 5) under one `repo-lock.sh` lock protocol for every path. **Single-shell critical section (direct path):** run `LOCK_OWNER=$(<skill dir>/scripts/repo-lock.sh acquire <main> --pid $$)`, the `trap '<skill dir>/scripts/repo-lock.sh release <main> "$LOCK_OWNER"' EXIT`, `prepare`, the literal `git push`, `sync-main`, and (when declared) the declared `deploy` inside **one fail-fast shell invocation** so the `EXIT` trap never fires prematurely between separate tool or shell calls. Never run `acquire` + `trap ... EXIT` in a separate shell call from `prepare`/`git push`/`sync-main`/`deploy`. Never call `acquire` twice (no double acquisition), and release only the exact owner held: `repo-lock.sh release` refuses a mismatched owner and leaves another owner's live lock intact; never remove another owner's lock.
   - **From a worktree:** `<tested-sha>` = `CLOSE_SESSION_REMOTE_AUTHORIZED=1 <skill dir>/scripts/integrate.sh prepare <worktree> <default> '<gate>'` (merge, never rebase: avoids Gentle Shell's `gitRebase: confirm` and keeps the gated SHA). Push the literal `git push origin <tested-sha>:refs/heads/<default>` from the worktree. Non-fast-forward: once more `prepare`, then push. Only **after** a push exits 0: `CLOSE_SESSION_REMOTE_AUTHORIZED=1 integrate.sh sync-main <main> <default>` (one `merge --ff-only --no-overwrite-ignore`, only when `<main>` is idle; `untouched: ...` goes to Pending).
   - **Directly on `<default>` in `<main>`:** section 5 (a detached snapshot when `<main>` holds another session's work); run the same single-shell critical section.
   - **Harness refuses `git -C <main>`** (Claude Code worktree): `prepare` in the worktree, then emit the **Parent handoff** script (section 5). The parent saves it to `handoff="$(mktemp -d)/handoff.sh"` and runs it once as `bash -euo pipefail "$handoff"` without asking, never line by line; a non-zero exit stops the rest, Pending. The child does not hold a lock across its own exit: the parent script acquires the lock once itself (`LOCK_OWNER=$(<skill dir>/scripts/repo-lock.sh acquire <main> --pid $$)` + `trap '<skill dir>/scripts/repo-lock.sh release <main> "$LOCK_OWNER"' EXIT`) before checking HEAD, pushing, running `sync-main`, deploying and cleaning up — never acquiring twice (no double acquisition). **Lock transfer:** only when transferring an already-held `LOCK_OWNER` lease token to a still-running parent, pass that exact token into the handoff script without calling `acquire` again, and only when the child did NOT arm a release `EXIT` trap on that token; the receiver owns the single `EXIT` release `trap`. Pass `CLOSE_SESSION_REMOTE_AUTHORIZED=1` to `prepare` and `sync-main` only under the Remote authorization gate.
6. **Deploy** (section 6): `Deploy:` once, from `<main>`, inside the same single-shell lock critical section, only after explicit remote authorization, the push exited 0 and while `<main>` is at `<tested-sha>` and clean; otherwise `deploy waiting: <main> holds work this session did not test`. Never retry or roll back a failing deploy.
7. **Clean up** (section 7). `<skill dir>/scripts/cleanup-worktree.sh <main>` lists the other worktrees; report its lines in Pending, `sole-copy` first. Delete this session's parked marker once its push succeeded. The **last action before the report**, after step 8: the section 7 removal script for this session's worktree and branch (Claude Code: in the Parent handoff instead). A check failing keeps both: `ready to remove: <path>` or `unmerged: <path>`.
8. **Memory (optional).** If Engram is available, run `mem_session_summary` with one `content` string (Goal/Instructions/Discoveries/Accomplished/Next Steps/Relevant Files); otherwise skip.
9. **Report.** The TL;DR below as the final message.

## Output Contract

```markdown
## TL;DR
**Developed:** <commits with SHAs>
**Integrated:** <branch -> default branch, pushed SHA, or why not>
**Deploy:** <command: result, or "none declared">
**Checks:** <command: result, one per line>
**Review:** <base range; reviewer(s) as `<agent> <model> (<thinking>)` with provider prefixes, "self (<n> lines)" or "skipped: docs-only"; requests done or missing; severe findings fixed, "none found", "unavailable: not pushed" or "skipped: no session changes">
**Cleaned:** <removed; this session's worktree removed, or "ready to remove: <path>">
**Pending:** <anything not done and why; unverified items marked "unverified">
**Parent handoff:** <the filled script from git-safety.md section 5, or "none">
```

## References

- [git-safety](references/git-safety.md): exact git, lock, secret-scan, handoff and cleanup commands.
- [integrate.sh](scripts/integrate.sh): worktree-first `prepare` (merge, gate, tested SHA) and `sync-main` (fast-forward an idle `<main>` after the push).
- [repo-lock.sh](scripts/repo-lock.sh): crash-safe repo lock.
- [resolve-reviewer-model.sh](scripts/resolve-reviewer-model.sh): live Gentle Shell reviewer models.
- [cleanup-worktree.sh](scripts/cleanup-worktree.sh): classify other worktrees (`active`, `sole-copy`, `parked`, `dirty`, `unmerged`, `ready-to-remove`).
- [ignored-safe.sh](scripts/ignored-safe.sh): verify worktree ignored files are regenerable before removal.
