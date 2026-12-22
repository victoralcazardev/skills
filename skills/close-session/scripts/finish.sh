#!/usr/bin/env bash
# Everything close-session does after commit and review, in one command per repo: lock, merge origin, gate,
# push, fast-forward the main checkout, deploy, remove the session's worktree and branch.
#
#   finish.sh [--sha <reviewed commit>] [--gate '<cmd>'] [--deploy '<cmd>'] [--default <branch>] <path>
#
# <path> is the session's worktree, or the main checkout when the work was committed there; the main checkout is
# never tested in place but in a fresh checkout of --sha, so what others do in it stays out. An executable pre-push
# hook runs once, with the push: pass --gate only for a repo without one, or to install what the hook needs in a
# fresh checkout. --sha defaults to HEAD.
# Every step prints one line on stdout; gate, hook and deploy output goes to stderr. Safe to run again.
# Exit 0 all done. 1 pushed, but a printed step is left. 2 usage, uncommitted work, or HEAD is not --sha.
# 3 conflict with origin. 4 the gate, the hook or the remote refused it. 5 remote operations not authorized.
# 6 no lock, no network, or origin moved on every try. From 2 to 6 nothing was pushed.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export GIT_TERMINAL_PROMPT=0
usage() { sed -n '5p' "${BASH_SOURCE[0]}" | cut -c3- >&2; exit 2; }
gate="" deploy="" default="" sha="" path=""
while [ $# -gt 0 ]; do
  case $1 in
    --gate | --deploy | --default | --sha) [ $# -ge 2 ] || usage; printf -v "${1#--}" '%s' "$2"; shift 2 ;;
    -*) usage ;;
    *) [ -z "$path" ] || usage; path=$1; shift ;;
  esac
done
[ -n "$path" ] || usage
path=$(git -C "$path" rev-parse --show-toplevel) || exit 2
main=$(git -C "$path" worktree list --porcelain | awk '/^worktree / && !seen {print substr($0,10); seen=1}')
if [ -z "$default" ]; then
  default=$(git -C "$main" symbolic-ref --quiet --short refs/remotes/origin/HEAD | sed 's#^origin/##') || default=""
  if [ -z "$default" ]; then # only one of the two names is an answer; both would be a guess
    for b in main master; do
      ! git -C "$main" show-ref --verify -q "refs/remotes/origin/$b" || default=$default$b
    done
    [ "$default" != mainmaster ] || default=""
  fi
  [ -n "$default" ] || { echo "stopped: cannot tell the default branch; pass --default <branch>"; exit 2; }
fi
marker=""
[ "$path" = "$main" ] || marker=$(git -C "$path" rev-parse --path-format=absolute --git-dir)/close-session-parked
stop() { # <exit code> <reason>
  echo "stopped: $2"
  [ -z "$marker" ] || printf '%s %s\n' "$(date +%F)" "$2" >"$marker"
  exit "$1"
}
in_origin() { git -C "$main" merge-base --is-ancestor "$1" "refs/remotes/origin/$default"; }

owner=$("$here/repo-lock.sh" acquire "$main" --pid $$) || stop 6 "another close-session holds the repo lock"
snap=""
release() {
  # Our own throwaway checkout: --force only drops what the gate generated in it.
  [ -z "$snap" ] || { git -C "$main" worktree remove --force "$snap" && rmdir "${snap%/*}"; } >&2 || true
  "$here/repo-lock.sh" release "$main" "$owner" || true
}
trap release EXIT

branch=$(git -C "$path" branch --show-current)
head=$(git -C "$path" rev-parse HEAD)
sha=$(git -C "$path" rev-parse --verify -q "${sha:-HEAD}^{commit}") || stop 2 "--sha is not a commit"
# An earlier run that stopped after merging origin left that merge on top of the reviewed commit. It holds nothing
# to review when git produces the same merge on its own.
only_origin_merges() {
  local m
  [ -z "$(git -C "$path" rev-list --no-merges "$sha..$head" --not "origin/$default")" ] || return 1
  for m in $(git -C "$path" rev-list "$sha..$head" --not "origin/$default"); do
    [ "$(git -C "$path" merge-tree --write-tree "$m^1" "$m^2" 2>/dev/null)" = "$(git -C "$path" rev-parse "$m^{tree}")" ] || return 1
  done
}
wt=$path
if [ "$path" = "$main" ] && [ "$branch" = "$default" ]; then
  # Other sessions work and commit in here at any moment: test and push the reviewed commit from a checkout of our own.
  snap=$(mktemp -d)/snap
  git -C "$main" worktree add -q --detach "$snap" "$sha" >&2
  wt=$snap
else
  [ -z "$(git -C "$path" status --porcelain)" ] || stop 2 "uncommitted work in $path"
  [ "$head" = "$sha" ] || only_origin_merges || stop 2 "HEAD of $path is not the reviewed commit $sha"
fi

if [ -z "$gate" ] && [ ! -x "$(git -C "$wt" rev-parse --path-format=absolute --git-path hooks/pre-push)" ]; then
  echo "gate: none (unverified)"
fi
done_=0
for _ in 1 2 3; do # origin moves while the gate runs: merge it and test again
  rc=0; tested=$("$here/integrate.sh" prepare "$wt" "$default" "${gate:-:}") || rc=$?
  case $rc in
    0) ;;
    2) stop 2 "uncommitted work in $wt" ;;
    3) stop 3 "conflict with origin/$default" ;;
    4) stop 4 "gate failed: $gate" ;;
    5) stop 5 "remote operations not authorized" ;;
    *) stop 6 "could not fetch or merge origin/$default (exit $rc)" ;;
  esac
  if in_origin "$tested"; then echo "pushed: nothing new, $tested is already in origin/$default"; done_=1; break; fi
  if git -C "$wt" push origin "$tested:refs/heads/$default" >&2; then
    echo "pushed: $tested to origin/$default"; done_=1; break
  fi
  git -C "$wt" fetch -q origin || stop 6 "push failed and origin does not answer"
  if in_origin "$tested"; then echo "pushed: $tested to origin/$default"; done_=1; break; fi
  # origin did not move, so it was not a race: the hook or the remote said no.
  ! git -C "$wt" merge-base --is-ancestor "origin/$default" "$tested" || stop 4 "the pre-push hook or the remote refused the push"
done
[ "$done_" = 1 ] || stop 6 "origin/$default moved on every try"
[ -z "$marker" ] || rm -f "$marker"

left=0
if [ "$path" = "$main" ] && [ -n "$branch" ] && [ "$branch" != "$default" ]; then
  git -C "$main" switch -q --no-overwrite-ignore "$default" >&2 || true # refused: sync-main says so
fi
"$here/integrate.sh" sync-main "$main" "$default" || left=1

if [ -n "$deploy" ]; then
  if [ "$(git -C "$main" rev-parse HEAD)" != "$tested" ] || [ -n "$(git -C "$main" status --porcelain)" ]; then
    echo "deploy waiting: $main holds work this session did not test"; left=1
  else
    # A rerun, or a run killed halfway, must not deploy the same commit twice.
    record=$(git -C "$main" rev-parse --path-format=absolute --git-common-dir)/close-session-deploy
    last=$(cat "$record" 2>/dev/null || true)
    if [ "$last" = "ok $tested $deploy" ]; then echo "deployed: already, $deploy"
    elif [ "$last" = "failed $tested $deploy" ]; then echo "deploy FAILED before, not repeated: $deploy"; left=1
    else
      printf 'failed %s %s\n' "$tested" "$deploy" >"$record"
      rc=0; (cd "$main" && bash -eo pipefail -c "$deploy") >&2 || rc=$?
      if [ "$rc" = 0 ]; then printf 'ok %s %s\n' "$tested" "$deploy" >"$record"; echo "deployed: $deploy"
      else echo "deploy FAILED (exit $rc): $deploy"; left=1; fi
    fi
  fi
fi

keep() { echo "kept: $path ($1)"; exit 1; }
if [ "$path" != "$main" ]; then
  cd "$main"
  in_origin "$(git -C "$path" rev-parse HEAD)" || keep "new commits after the push"
  [ -z "$(git -C "$path" status --porcelain --ignore-submodules=none)" ] || keep "new uncommitted work"
  ignored=$("$here/ignored-safe.sh" "$path") || keep "ignored files only it has: $ignored"
  why=$(git -C "$main" worktree remove "$path" 2>&1) || keep "$why"
  echo "removed: $path"
fi
if [ -n "$branch" ] && [ "$branch" != "$default" ]; then
  # -d checks against the upstream, so a main checkout that lags behind origin does not block it.
  if git -C "$main" branch -q --set-upstream-to="origin/$default" "$branch" >&2 && git -C "$main" branch -d "$branch" >&2; then
    echo "removed: branch $branch"
  else
    echo "kept: branch $branch"; left=1
  fi
  ! git -C "$main" show-ref --verify -q "refs/remotes/origin/$branch" || echo "note: origin still has the branch $branch"
fi
exit "$left"
