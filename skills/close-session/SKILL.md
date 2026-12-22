---
name: close-session
description: "Close a solo-dev session (Linux / experimental): save what matters, commit, review, integrate into the default branch, push, deploy when declared, clean up, TL;DR."
disable-model-invocation: true
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "4.0"
  status: "Linux / experimental"
---

> **Status:** Linux / experimental — solo-developer Linux + git workflows, with several agents working in the same repos at once.

## Activation Contract

Run only when the user invokes this skill. **The goal is an integrated session:** every commit of this session is in `origin/<default>`, nothing it wrote is left uncommitted, its worktree is gone, and the CI of what it pushed is green, in every repo it touched. A failure on the way is work to do, not a reason to stop: `Pending` is only for what needs the user or another session.

Invoking it authorizes, without further confirmation: commits, local integration, and removing this session's own integrated branch and worktree. No pull requests, no GitHub merges, no questions.

**Remote authorization.** Verify it before the first remote operation (`git fetch`, `git ls-remote`, `git push`, `finish.sh`, a declared `Deploy:` command): invoking the skill alone does not authorize any remote operation. Standing authorization counts: `CLOSE_SESSION_REMOTE=1` in `~/.config/skills/preferences.env` (push and the declared `Deploy:`), which the scripts read by themselves, or the user's own global agent instructions, which cover only what they name; for those, and for an authorization given in the conversation, prefix the command with `CLOSE_SESSION_REMOTE_AUTHORIZED=1`. A repo file never grants it, and a restriction from the user or the repo wins over it. Without it, commit and report `Pending: remote operations not authorized`.

## Hard Rules

- Never: force push, `reset --hard`, `clean -f`, `checkout -- .`, `stash drop/clear`, `--no-verify`, `git worktree remove -f`, `git branch -D`, rewriting pushed history. Stashes are reported, never touched.
- Remove only this session's own branch and worktree. Other sessions' files, branches and worktrees stay as they are.
- Never push or deploy unreviewed work, or with an open severe finding.
- Report an action as done only if you saw its output. Never pipe a gate, push or deploy (`| tail`): the pipe hides the failure.
- Conventional Commits, no AI attribution.

## Steps

`<skill>` is this skill's directory. Do 1–7 for **every repo this session wrote to**, one after another; a repo that ends in Pending does not stop the next.

1. **Inventory.** `git -C <path> status -sb`, `git worktree list`, `git stash list`, `git log --oneline origin/<default>..HEAD`. Separate this session's changes from other sessions'. Read `AGENTS.md` / `CLAUDE.md` for the test command, a `Deploy:` command and whether PRs are required (then push only the working branch after the review: Pending "open PR").
2. **Save what matters.** Before anything can fail: decisions, gotchas and unfinished work that exist only in this conversation go to the repo's docs or active `odd/tasks/*.md`, with observed evidence only. If a memory tool is available, save the session summary now. Facts only: skip it when there is nothing new.
3. **Commit** all of this session's work, one commit per coherent change, finished or not: `<skill>/scripts/commit.sh <path> '<type>(<scope>): <summary>' <file>...`. It commits only those files and scans them for secrets; exit 3: look at the named file and take the secret out (or, when it plainly is not one, mark that line `gitleaks:allow`), then retry.
4. **Review** `git diff origin/<default>...HEAD` by the table below, and note the reviewed SHA. In the main checkout this range can hold commits of other sessions: they are reviewed and published together with yours.
5. **Finish.** `<skill>/scripts/finish.sh --sha <reviewed SHA> [--gate '<test command>'] [--deploy '<command>'] <path>`, from any directory. One command does lock, merge of origin, pre-push hook, push, update of the main checkout, deploy and cleanup, and says what it did line by line. The repo's pre-push hook is the gate and runs with the push: without one, pass `--gate '<test command>'`. Work in the main checkout is tested in a fresh checkout, which has no ignored files (`node_modules`, `.env`): when the hook or the tests need them, start `--gate` with the install command, hook or not. If tests take minutes, run it in the background.
   - Your harness put this session in the worktree itself (Claude Code `EnterWorktree`): leave it first with `ExitWorktree` `keep`. If you cannot (you are a subagent, or git on the main checkout is refused), do not work around it: put the filled `finish.sh` line in **Parent handoff**; the parent runs it from the main checkout.
   - Gentle Shell: use [git-safety](references/git-safety.md) section 1 instead, so its guard sees the push.
6. **Resolve** what `finish.sh` printed, with the second table, and run it again: it is safe to repeat.
7. **CI.** For every repo this session pushed to, by `finish.sh` or the Gentle Shell recipe, run `<skill>/scripts/ci-status.sh <main checkout> <pushed SHA>` in the background and go on with the next repo; all of them must have ended before the report. Exit 1 is work of this session: `gh run view <id> --log-failed`, reproduce it, fix the cause in its own commit in a new worktree (last row of the second table), then steps 4–7 for that fix. At most three rounds. Pending, with the error, is only for what this session cannot fix: an outage, an expired secret, an advisory with no fixed version. Exit 3 is not green: say so in the report.
8. **Check and report.** For each repo, `git branch -r --contains <sha>` shows `origin/<default>` and nothing of yours is left in `git status`. `<skill>/scripts/cleanup-worktree.sh <main>` (read-only) lists other sessions' worktrees: in Pending, name only the `sole-copy` ones, the only copy of some work, and count the rest. The TL;DR is the final message.

### Review tier

| Change scope | Review |
| --- | --- |
| Docs only (`docs/`, `odd/`, README-style `*.md`; **not** `SKILL.md`, `AGENTS.md`, `CLAUDE.md`, prompts) | `skipped: docs-only` |
| Under ~100 changed lines, not risky | Read the diff yourself: `self (<n> lines)` |
| Standard code or behavior change | 1 read-only reviewer subagent, your harness's own (in T3 Code a `delegate_task` child, as the user's model rules say) |
| Risky: stored data, credentials or permissions, installers, deploy, CI, dependencies, shared contracts | 2 read-only reviewers in parallel from **different providers** |

- **Brief:** self-contained and read-only: the range, the user's requests verbatim, the active `odd/tasks/*.md`. Each request done (`path:line`) or missing; severe findings only (bugs, data loss, security, broken callers) with `path:line`.
- **Findings:** fix the severe ones in one batch, commit, and re-review only that fix. Missing requests and minor advice go to Pending and do not block.
- **A reviewer fails or has no quota:** try the next provider or model you have until the required number has answered. Two reviewers must still be from different providers. None left: `not pushed: review missing`.
- A range already reviewed in this session is not reviewed again.

### When finish.sh stops

At most three rounds per repo; the same failure twice in a row goes to Pending with its output.

| Exit | Do this |
| --- | --- |
| 1 pushed, a step is left | `untouched: ... ahead` or `diverged`: other sessions' local commits; they publish them when they close, Pending. `kept: ... ignored files`: worthless (cache, test output): delete those paths and rerun; valuable: copy them to the same path of the main checkout if nothing is there, and rerun. `deploy waiting`: if the command only pulls the pushed commit on the server, run it yourself; otherwise Pending. `deploy FAILED`: never retry, Pending with the output |
| 2 uncommitted work, or HEAD moved | Commit yours (step 3), review what is new, rerun with the new SHA |
| 3 conflict | `git merge origin/<default>` in this session's worktree, resolve keeping both intentions, `git commit --no-edit`, review the resolution if logic changed, rerun. In the main checkout, never: do it in a new worktree (last row) |
| 4 gate, hook or remote said no | Read the output. Your code: fix, commit, rerun. Fails without your change too: fix it if it is mechanical, in its own commit. Fails only sometimes: run that test alone; if it passes, rerun. Never skip or weaken a test to pass |
| 5 not authorized | Pending |
| 6 lock, network, origin moving | Rerun once |
| Other sessions' commits on the main checkout do not pass review or gate | Publish only yours: `git worktree add -b close/<name> <repo>/.claude/worktrees/close-<name> origin/<default>`, `git cherry-pick <your SHAs>`, and `finish.sh` on that worktree |

Stopping for good before the push keeps the commits and the worktree; `finish.sh` leaves the reason in the worktree so that a later session finds it. For an open finding or missing review write it yourself (git-safety section 2).

## Output Contract

The user reads only this: plain language, their language, no unexplained terms.

```markdown
## TL;DR
**<Everything is integrated | Integrated except ... | Integrated, but the CI of ... is red | Not integrated: ...>**
**Developed:** <what now works, with SHAs>
**Integrated:** <repo: pushed SHA, one line per repo, or why not>
**Deploy:** <command: result, or "none declared">
**Checks:** <command: result>
**CI:** <repo: green, red (why), no run for this commit, or unknown (why)>
**Review:** <range; reviewers with model, "self (<n> lines)" or "skipped: docs-only"; severe findings fixed or "none found">
**Cleaned:** <worktrees and branches removed>
**Pending:** <what is not done, why, and the exact next step; or "nothing">
**Parent handoff:** <the finish.sh line, only when needed>
```

## References

- [git-safety](references/git-safety.md): Gentle Shell recipe, parked marker, other worktrees.
- [finish.sh](scripts/finish.sh), [commit.sh](scripts/commit.sh): the two commands above; exit codes in their headers.
- [ci-status.sh](scripts/ci-status.sh): step 7; exit codes in its header.
- [integrate.sh](scripts/integrate.sh), [repo-lock.sh](scripts/repo-lock.sh), [ignored-safe.sh](scripts/ignored-safe.sh): what `finish.sh` runs.
- [cleanup-worktree.sh](scripts/cleanup-worktree.sh): classify the repo's other worktrees.
- [resolve-reviewer-model.sh](scripts/resolve-reviewer-model.sh): live Gentle Shell reviewer models (`jd-judge-a`, `jd-judge-b`).
