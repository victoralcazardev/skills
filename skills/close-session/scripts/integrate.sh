#!/usr/bin/env bash
# The two halves of close-session's worktree-first integration. The push between them stays a literal
# `git push origin <tested-sha>:refs/heads/<default>` run by the agent, so Gentle Shell's push guard sees it.
#
#   integrate.sh prepare <worktree> <default> <gate command>
#     In the session's clean worktree: fetch, merge origin/<default> (never rebase: the SHA is what gets
#     gated), run the gate (bash -eo pipefail), print the tested SHA on stdout. Exit 2 dirty, 3 conflict (merge
#     aborted, or not started when it would replace an ignored file), 4 gate,
#     5 remote operations not authorized (set CLOSE_SESSION_REMOTE_AUTHORIZED=1 after explicit user
#     authorization; nothing remote runs without it).
#   integrate.sh sync-main <main> <default>
#     Only after the push exited 0: fast-forward <main> to origin/<default> when it is on <default> and clean.
#     Prints "synced: ..." (exit 0) or "untouched: <main> (<reason>)" (exit 1); a failed fetch exits with git's
#     status. Never moves busy work. Exit 5 before any fetch when remote operations are not authorized.
set -euo pipefail
usage() { echo "usage: integrate.sh prepare <worktree> <default> <gate command> | sync-main <main> <default>" >&2; exit 2; }
require_remote_auth() {
  if [ "${CLOSE_SESSION_REMOTE_AUTHORIZED:-0}" != "1" ]; then
    echo "remote operations not authorized: verify explicit user authorization, then set CLOSE_SESSION_REMOTE_AUTHORIZED=1" >&2
    exit 5
  fi
}
cmd=${1:-}
[ $# -gt 0 ] && shift
case $cmd in
  prepare)
    [ $# -eq 3 ] || usage
    wt=$1 default=$2 gate=$3
    require_remote_auth
    [ -z "$(git -C "$wt" status --porcelain)" ] || { echo "dirty: $wt (commit the session work first)" >&2; exit 2; }
    git -C "$wt" fetch -q origin
    # A merge silently replaces an ignored file (.env, local.cfg) that origin now tracks; --no-overwrite-ignore
    # only covers fast-forwards. The worktree is clean, so an incoming new path that already exists is ignored.
    while IFS= read -r -d '' f; do
      if [ -e "$wt/$f" ] || [ -L "$wt/$f" ]; then
        echo "conflict: origin/$default adds $f, which exists as an ignored file in $wt" >&2; exit 3
      fi
    done < <(git -C "$wt" diff -z --name-only --no-renames --diff-filter=A HEAD "origin/$default")
    if ! git -C "$wt" merge -q --no-edit "origin/$default" >&2; then
      git -C "$wt" merge --abort >&2 2>&1 || true
      echo "conflict: merge of origin/$default aborted in $wt" >&2
      exit 3
    fi
    tested=$(git -C "$wt" rev-parse HEAD)
    (cd "$wt" && bash -eo pipefail -c "$gate") >&2 || { echo "gate failed: $gate" >&2; exit 4; }
    # A gate that leaves changes or commits behind did not test the commit about to be pushed.
    left=$(git -C "$wt" status --porcelain) || { echo "gate failed: cannot read the state of $wt" >&2; exit 4; }
    [ -z "$left" ] || { echo "gate failed: it left $wt dirty" >&2; exit 4; }
    [ "$(git -C "$wt" rev-parse HEAD)" = "$tested" ] || { echo "gate failed: it moved HEAD of $wt" >&2; exit 4; }
    echo "$tested"
    ;;
  sync-main)
    [ $# -eq 2 ] || usage
    main=$1 default=$2
    require_remote_auth
    git -C "$main" fetch -q origin
    [ "$(git -C "$main" branch --show-current)" = "$default" ] || { echo "untouched: $main (not on $default)"; exit 1; }
    # Another session's work, untracked included: never move <main> under it.
    [ -z "$(git -C "$main" status --porcelain)" ] || { echo "untouched: $main (busy/dirty; run git -C $main pull --ff-only when free)"; exit 1; }
    git -C "$main" merge -q --ff-only --no-overwrite-ignore "origin/$default" >&2 ||
      { echo "untouched: $main (fast-forward refused)"; exit 1; }
    echo "synced: $main at $(git -C "$main" rev-parse HEAD)"
    ;;
  *) usage ;;
esac
