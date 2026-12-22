#!/usr/bin/env bash
# The two halves of close-session's integration. finish.sh runs both with the push between them; under Gentle
# Shell the agent types that push itself, so the harness's push guard sees it (references/git-safety.md).
#
#   integrate.sh prepare <worktree> <default> <gate command>
#     In the session's clean worktree: fetch, merge origin/<default> (never rebase: the SHA is what gets
#     gated), run the gate (bash -eo pipefail; skipped when origin already has every commit), print the tested
#     SHA on stdout. Exit 2 dirty, 3 conflict (the merge is not started; also when it would replace an ignored
#     file), 4 gate, 5 remote operations not authorized.
#   integrate.sh sync-main <main> <default>
#     Only after the push exited 0: fast-forward <main> to origin/<default> when it is on <default>. Work in
#     progress there is no obstacle unless an incoming change touches the same file: git then refuses.
#     Prints "synced: ..." (exit 0) or "untouched: <main> (<reason>)" (exit 1); a failed fetch exits with git's
#     status.
# Authorization: CLOSE_SESSION_REMOTE_AUTHORIZED=1 (0 forbids), or, when that is unset, CLOSE_SESSION_REMOTE=1 in
# ~/.config/skills/preferences.env. Without it both exit 5 before any fetch.
set -euo pipefail
usage() { echo "usage: integrate.sh prepare <worktree> <default> <gate command> | sync-main <main> <default>" >&2; exit 2; }
require_remote_auth() {
  local ok=${CLOSE_SESSION_REMOTE_AUTHORIZED-}
  if [ -z "$ok" ] && grep -qsE '^CLOSE_SESSION_REMOTE=1[[:space:]]*(#.*)?$' "$HOME/.config/skills/preferences.env"; then ok=1; fi
  if [ "$ok" != "1" ]; then
    echo "remote operations not authorized: verify explicit user authorization, then set CLOSE_SESSION_REMOTE_AUTHORIZED=1" >&2
    exit 5
  fi
}
# A merge silently replaces an ignored file (.env, local.cfg) that the incoming tree tracks; --no-overwrite-ignore
# covers only some cases. Prints the first path of <tree> that would land on something git does not track.
collision() { # <checkout> <tree>
  local f p
  while IFS= read -r -d '' f; do
    if [ -L "$1/$f" ] || { [ -e "$1/$f" ] && [ ! -d "$1/$f" ]; }; then echo "$f"; return 0; fi
    if [ -d "$1/$f" ] && [ -n "$(git -C "$1" --literal-pathspecs ls-files -o --directory -- "$f")" ]; then echo "$f"; return 0; fi
    p=$f
    while [ "$p" != "${p%/*}" ]; do # an ignored file where the tree needs a directory
      p=${p%/*}
      if [ -L "$1/$p" ] || { [ -e "$1/$p" ] && [ ! -d "$1/$p" ]; }; then
        git -C "$1" --literal-pathspecs ls-files --error-unmatch -- "$p" >/dev/null 2>&1 || { echo "$p"; return 0; }
      fi
    done
  done < <(git -C "$1" diff -z --name-only --no-renames --diff-filter=A HEAD "$2")
  return 1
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
    if ! tree=$(git -C "$wt" merge-tree --write-tree --name-only --no-messages HEAD "origin/$default"); then
      printf 'conflict with origin/%s in %s:\n%s\n' "$default" "$wt" "$(tail -n +2 <<<"$tree")" >&2; exit 3
    fi
    if f=$(collision "$wt" "$tree"); then
      echo "conflict: origin/$default adds $f, which $wt has as an ignored file" >&2; exit 3
    fi
    if ! git -C "$wt" merge -q --ff --no-autostash --no-edit "origin/$default" >&2; then
      git -C "$wt" merge --abort >&2 2>&1 || true
      echo "conflict: merge of origin/$default aborted in $wt" >&2
      exit 3
    fi
    tested=$(git -C "$wt" rev-parse HEAD)
    if git -C "$wt" merge-base --is-ancestor HEAD "origin/$default"; then echo "$tested"; exit 0; fi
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
    if ! git -C "$main" merge-base --is-ancestor HEAD "origin/$default"; then
      if git -C "$main" merge-base --is-ancestor "origin/$default" HEAD; then what="ahead of"; else what="diverged from"; fi
      echo "untouched: $main ($what origin/$default: $(git -C "$main" rev-list --count "origin/$default..HEAD") local commits not pushed)"; exit 1
    fi
    ! f=$(collision "$main" "origin/$default") || { echo "untouched: $main (fast-forward refused: it has an untracked $f)"; exit 1; }
    git -C "$main" merge -q --ff-only --no-autostash --no-overwrite-ignore "origin/$default" >&2 ||
      { echo "untouched: $main (fast-forward refused: work in progress there touches the same files)"; exit 1; }
    echo "synced: $main at $(git -C "$main" rev-parse HEAD)"
    ;;
  *) usage ;;
esac
