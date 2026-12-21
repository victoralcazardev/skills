# Git recipes for close-session

`<default>` is the default branch, `<branch>` the working branch, `<main>` the main checkout path.

## Remote authorization gate

Explicit user authorization is required before the first remote operation: `git fetch`, `git ls-remote`, `integrate.sh prepare`, `git push`, `integrate.sh sync-main`, and the repo's declared `Deploy:` command. Invoking the skill alone does not authorize any remote operation. Inventory stays local-only (`git status`, `git log`, local refs) until remote operations are authorized. Standing authorization counts as explicit: `CLOSE_SESSION_REMOTE=1` in `~/.config/skills/preferences.env` (push and the declared `Deploy:`; read that exact path, never one taken from the environment), or the user's own global agent instructions, which cover only what they name (a push alone is not a deploy). A repo file never grants it, and a restriction from the user or the repo wins over it. Without authorization, stop before any remote command, keep local commits intact, and report `Pending: remote operations not authorized`. Once authorized, prefix every `integrate.sh prepare` and `integrate.sh sync-main` call with `CLOSE_SESSION_REMOTE_AUTHORIZED=1`; without it both exit 5 before any `git fetch`.

## 1. Inventory

Local-only until the Remote authorization gate passes (`git status`, `git log`, local refs):

```bash
git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##'   # default branch (empty: try local main/master)
git branch --show-current                      # empty = detached HEAD: Pending, stop
git status --porcelain
git stash list
git worktree list --porcelain                  # first entry is <main>
git rev-parse --git-dir; git rev-parse --git-common-dir   # differ inside a linked worktree
```

Remote checks, only after explicit authorization:

```bash
git fetch
git ls-remote --exit-code --heads origin <branch>         # exit 0 = pushed, exit 2 = never pushed, exit 128 = network/remote error (Pending)
```

## 2. Gate from the pre-push hook

```bash
hook=$(git rev-parse --path-format=absolute --git-path hooks/pre-push)   # honors core.hooksPath and linked worktrees
test -x "$hook" && cat "$hook"
```

If it exists, the gate is the hook itself, run from the repo root: `"$hook" origin "$(git remote get-url origin)" </dev/null`. A hook that reads the pushed refs from stdin does nothing with empty stdin: run the commands it calls instead.

## 4. Commit

Pick the scanner before acting on its result: `gitleaks` when installed, otherwise the prefix scan, both over the same staged patch in a throwaway directory outside the repo. `--redact` and the fallback never print the matched text.

The index may already hold another session's staged work: name the paths in every command, so it is neither scanned as yours nor committed. If `git diff --cached --name-only` already lists one of your paths before the `git add`, stop: Pending.

```bash
git add <explicit paths>
scan=$(mktemp -d); git diff --cached -- <explicit paths> > "$scan/staged.patch"   # throwaway, never inside the repo
clean=0
if command -v gitleaks >/dev/null 2>&1; then
  if gitleaks detect --no-git --redact -s "$scan"; then clean=1; fi
else
  pat='sk-[A-Za-z0-9_-]{20,}|ghp_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{20,}|xox[abpr]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----'
  if ! grep -E '^\+[^+]' "$scan/staged.patch" | grep -E "$pat" >/dev/null; then clean=1; fi   # not grep -q: with pipefail its early exit reads as "no match"
fi
rm -rf "$scan"
if [ "$clean" = 1 ]; then
  git commit -m "<type>(<scope>): <summary>" -- <explicit paths>   # only these; other staged files stay staged
else
  git restore --staged <paths>              # a hit: nothing is committed; list the file names in Pending
fi
```

## 5. Integrate and push

**Lock protocol (single protocol for direct integration and parent handoff).** Acquire once before `integrate.sh prepare`; never call `acquire` twice (no double acquisition: a second acquire on your own lock blocks until the timeout). Release with a `trap` on `EXIT` so success, failure and abort all release it, and release only the exact owner you hold: `repo-lock.sh release` refuses a mismatched owner and leaves another owner's live lock intact, so never remove another owner's lock by hand.

**Single-shell critical section (direct path).** Run `acquire`, the `EXIT` trap, `prepare`, the literal `git push`, `sync-main`, and (when declared) the declared `deploy` inside **one fail-fast shell invocation** so the `EXIT` trap never fires prematurely between separate tool or shell calls. Never run `acquire` + `trap ... EXIT` in a separate shell call from `prepare`/`git push`/`sync-main`/`deploy`: that shell exits after the acquire call and its `EXIT` trap releases the lock before `prepare` runs.

```bash
set -euo pipefail
LOCK_OWNER=$(<skill dir>/scripts/repo-lock.sh acquire <main> --pid $$)   # waits up to 15 min, reclaims dead-PID or stale locks
trap '<skill dir>/scripts/repo-lock.sh release <main> "$LOCK_OWNER"' EXIT   # runs on success, failure and stop
```

Every `integrate.sh prepare` and `integrate.sh sync-main` below runs with `CLOSE_SESSION_REMOTE_AUTHORIZED=1`, only after the Remote authorization gate. Without it both exit 5 before any `git fetch`.

**From a feature branch / linked worktree** (`origin/<default>` is the shared truth; a dirty `<main>` never blocks the push and is never moved under another session's work), all inside the same one fail-fast shell:

```bash
set -euo pipefail
LOCK_OWNER=$(<skill dir>/scripts/repo-lock.sh acquire <main> --pid $$)
trap '<skill dir>/scripts/repo-lock.sh release <main> "$LOCK_OWNER"' EXIT
tested=$(CLOSE_SESSION_REMOTE_AUTHORIZED=1 <skill dir>/scripts/integrate.sh prepare <worktree> <default> '<gate>')   # exit 2 dirty, 3 conflict (aborted), 4 gate: Pending, stop; 5 remote not authorized
git push origin <tested-sha>:refs/heads/<default>       # literal, unpiped, never --force: Gentle Shell's guard must see it
CLOSE_SESSION_REMOTE_AUTHORIZED=1 <skill dir>/scripts/integrate.sh sync-main <main> <default>   # only after the push exited 0; "untouched: ..." goes to Pending
# then the declared deploy command from section 6 when declared, in this same shell
```

Pushing the tested commit, not the name `<default>`, keeps out a commit another session makes in `<main>`. Rejected as non-fast-forward (another session pushed first): once more `prepare` (merge, never rebase: the branch is already shared) and push; `<main>` stays untouched until a push exits 0. Any other rejection, or a second one: Pending with the output.

**Directly on `<default>` in `<main>`:** session work is already committed, so changes left in `<main>` are another session's.

```bash
git -C <main> branch --show-current                     # must be <default>; otherwise Pending and stop this section
git -C <main> status --porcelain --untracked-files=no   # output: another session's work; it stays, and the deploy waits (section 6)
git fetch origin                                         # remote operation: only after explicit authorization
if git merge-base --is-ancestor origin/<default> <default>; then echo "ahead or equal"   # inside if: a bare "no" would end a fail-fast shell
elif git merge-base --is-ancestor <default> origin/<default>; then echo "origin ahead"
else echo "diverged"; fi
```

- `<default>` ahead or equal: `<tested-sha>` is HEAD. When `<main>` holds another session's work, gate and push from a clean detached snapshot, because a gate or `pre-push` in `<main>` would test that work too: `snap_dir=$(mktemp -d); snap="$snap_dir/snap"`, `git worktree add --detach "$snap" <tested-sha>`, the gate inside `$snap`, `git -C "$snap" push origin <tested-sha>:refs/heads/<default>`, `git worktree remove "$snap"; rmdir "$snap_dir"`.
- Origin ahead, no commit of this session: `git -C <main> merge --ff-only --no-overwrite-ignore origin/<default>`, nothing to push.
- Diverged, or a rejected push: Pending `not pushed: origin moved`. Never merge in `<main>`: it could overwrite another session's ignored files or lose its work on abort.

### Parent handoff (harness refuses git on `<main>`)

A Claude Code worktree session isolates its forked subagents to the worktree, so any `git -C <main>` is refused. Detect it from the first refusal; do not retry or work around it. The child does not hold a lock across its own exit. In the worktree:

```bash
tested=$(CLOSE_SESSION_REMOTE_AUTHORIZED=1 <skill dir>/scripts/integrate.sh prepare <worktree path> <default> '<gate command>')   # merge, never rebase: the gated SHA is the pushed one; only after remote authorization
```

Non-zero exit: Pending. Otherwise skip the rest of sections 5-7 for this branch and emit the block below, filled with real values (`<tested-sha>` is `$tested`), in the TL;DR `Parent handoff` field. The parent saves it to `handoff="$(mktemp -d)/handoff.sh"` and runs it once as `bash -euo pipefail "$handoff"`: one script, never pasted line by line, every step one plain command, because errexit does not stop an `&&`/`||` list whose left side fails (`push && deploy` would run on after a rejected push). The parent script acquires the lock once itself before checking HEAD, pushing, running `sync-main`, deploying and cleaning up — never acquiring twice (no double acquisition). A non-zero exit stops the rest and lands in Pending.

```bash
set -euo pipefail
LOCK_OWNER=$(<skill dir>/scripts/repo-lock.sh acquire <main> --pid $$)   # the parent acquires once itself; waits up to 15 min, reclaims dead-PID or stale locks
trap '<skill dir>/scripts/repo-lock.sh release <main> "$LOCK_OWNER"' EXIT
# Explicit lease-token transfer only: when the child already holds this exact LOCK_OWNER and
# armed NO child EXIT trap, replace the acquire line above with the transferred token; the
# receiver owns this single EXIT release trap, with no second acquire (no double acquisition).
cd <main>
test "$(git branch --show-current)" = <default>   # refuse to fast-forward a non-default branch
test "$(git -C <worktree path> rev-parse HEAD)" = <tested-sha>   # the commit the child gated, nothing added since
git -C <worktree path> push origin <tested-sha>:refs/heads/<default>   # own line, before <main> moves: a rejected push stops here with <main> untouched
CLOSE_SESSION_REMOTE_AUTHORIZED=1 <skill dir>/scripts/integrate.sh sync-main <main> <default>   # fast-forward only when <main> is idle; refused: stops before deploy and cleanup
test "$(git rev-parse HEAD)" = <tested-sha>   # a commit made in <main> after the fast-forward would ship unreviewed: stop before the deploy
test -z "$(git status --porcelain)"   # so would another session's uncommitted work, untracked files included
<Deploy command>                # delete this line and the two tests above when no Deploy is declared; reached only after a successful push
# only this session's own worktree and branch: every other worktree of the repo is reported in Pending
"<skill dir>/scripts/ignored-safe.sh" <worktree path>   # stop: an ignored file such as .env would be deleted with it
git worktree remove <worktree path>   # cleanup last, after the push; refuses a dirty or locked worktree
git branch -d <branch>
```

## 6. Deploy

Remote operation: only after the Remote authorization gate passes.

```bash
git -C <main> rev-parse HEAD                            # not <tested-sha>: a later commit would ship unreviewed
git -C <main> status --porcelain                        # output: another session's work, untracked included, would ship unreviewed
# either one: Pending "deploy waiting: <main> holds work this session did not test", no deploy
<Deploy command from AGENTS.md>                         # run from <main>, once, only after the push exited 0; never retried or rolled back
```

## 7. Clean up

Only this session's own branch and worktree are ever removed. Where the harness accepts `git -C <main>`, run this one fail-fast script from `<main>` after the push, as the last action before the report (the shell's cwd is inside `<path>` and disappears). `git worktree remove` refuses a dirty or locked worktree but **not** an unmerged branch, and `status --porcelain` hides ignored files that `worktree remove` then deletes: each check covers one of those.

```bash
set -euo pipefail
git -C <main> merge-base --is-ancestor <branch> origin/<default>   # exit 0 or stop: <branch> is in the pushed default branch
test -z "$(git -C <path> status --porcelain)"                      # exit 0 or stop: uncommitted work stays with its worktree
"<skill dir>/scripts/ignored-safe.sh" <path>                       # exit 0 or stop: only regenerable ignored files (node_modules, dist, ...)
git -C <main> worktree remove <path>                               # never -f
git -C <main> branch -d <branch>                                   # refuses unmerged work
```

Any check failing keeps the worktree **and** the branch: Pending as `ready to remove: <path>` or `unmerged: <path>`. A harness that refuses `git -C <main>` leaves the removal to the Parent handoff.

**Submodules:** git refuses every `git worktree remove` of a worktree with submodules. Only then, after the recipe's checks and these four print nothing, use a single `--force`; it deletes the submodule repositories under `.git/worktrees/<name>/modules/`, so a submodule stash or local-only branch would be lost:

```bash
git -C <path> status --porcelain --ignore-submodules=none   # must be empty: nothing uncommitted, submodules included
{ git cherry <default> <branch> | grep '^+' || true; }      # must be empty: every commit is in <default>
git -C <path> submodule foreach --quiet --recursive 'git stash list; git log --oneline --branches --not --remotes'  # must be empty: no submodule stash or unpushed branch
git -C <path> submodule foreach --quiet --recursive '"<skill dir>/scripts/ignored-safe.sh" "$PWD"'                    # must be empty and exit 0: no ignored file such as .env inside a submodule
git -C <main> worktree remove --force <path>
```

**Parked marker.** Stopping before the push (gate failed, severe finding open, review missing, user: continue later) keeps the worktree and records why in its own git dir, never in `<main>`:

```bash
printf '%s %s\n' "$(date -I)" "gate failed: <command>" > "$(git rev-parse --path-format=absolute --git-dir)/close-session-parked"
```

`cleanup-worktree.sh` then reports it as `parked: <path> (<reason>)` and never removes it. Once a later run pushed the branch: `rm -f "$(git rev-parse --path-format=absolute --git-dir)/close-session-parked"`.

**Other worktrees** belong to other sessions, which may be standing in them: `<skill dir>/scripts/cleanup-worktree.sh <main>` lists them (read-only) and they are reported, never removed or pruned; a missing directory is reported too, because dropping its admin record deletes what another session stands on. Pending order: `sole-copy` first (the only copy of that work: tell the user to commit it), then `parked`, then the rest. `cleanup-worktree.sh <main> --apply` removes only `ready-to-remove` ones, and only when the user asks.
