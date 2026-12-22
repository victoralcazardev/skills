# Git recipes for close-session

`<default>` is the default branch, `<main>` the main checkout, `<skill>` this skill's directory.

## 1. Gentle Shell: the push in sight of its guard

Gentle Shell inspects the `git push` an agent types, and `finish.sh` hides that push inside a script. Under Gentle Shell run this instead, as **one** shell call: in separate calls the `EXIT` trap would release the lock before the next step. Remote authorization applies as in SKILL.md. `<gate>` is the documented test command, or `:` when a pre-push hook exists, because the hook runs with the push.

```bash
set -euo pipefail
LOCK_OWNER=$(<skill>/scripts/repo-lock.sh acquire <main> --pid $$)
trap '<skill>/scripts/repo-lock.sh release <main> "$LOCK_OWNER"' EXIT
<skill>/scripts/integrate.sh prepare <worktree> <default> '<gate>'   # prints the tested SHA; exit codes in its header
cd <worktree>
git push origin HEAD:refs/heads/<default>   # literal, unpiped, never --force; HEAD is the tested SHA: the lock is held
<skill>/scripts/integrate.sh sync-main <main> <default>   # only reached when the push worked
```

Then, from outside the worktree, run `finish.sh <worktree>`: with everything already in origin it pushes nothing and only deploys (`--deploy`) and cleans up. Reviewer models: `<skill>/scripts/resolve-reviewer-model.sh jd-judge-a` and `jd-judge-b`; the same provider prefix (before `/`) counts as one provider.

## 2. Parked marker

`finish.sh` writes it when it stops and removes it when it pushes. Stopping earlier (open finding, missing review, the user continues later), write it yourself; `cleanup-worktree.sh` then shows `parked: <path> (<reason>)`:

```bash
printf '%s %s\n' "$(date +%F)" "review missing" > "$(git -C <worktree> rev-parse --path-format=absolute --git-dir)/close-session-parked"
```

## 3. What cleanup refuses

- **Ignored files:** `git worktree remove` deletes them without warning, so `finish.sh` removes a worktree only when they are caches, symlinks or identical to the copy in `<main>`.
- **Submodules:** git refuses to remove such a worktree without `--force`, which would also delete commits and stashes that live only in the submodule. It stays: Pending.
- **Other worktrees** belong to other sessions. `cleanup-worktree.sh <main>` lists them; `--apply` removes only the `ready-to-remove` ones, and only when the user asks. `missing` ones are not pruned either.
