#!/usr/bin/env bash
# Inspect (and optionally clean up) inactive, fully-integrated git worktrees of a repo.
# Never touches the main checkout, dirty worktrees, unmerged branches, or any worktree with a live process
# whose cwd is inside it (/proc/*/cwd).
# Classes, in precedence order:
#   missing       the directory is gone (never pruned)
#   active        a live process has its cwd inside
#   sole-copy     no commit over <default> but uncommitted/untracked work: the only copy; never removed.
#                 With a parked marker the line keeps both facts: "sole-copy: <path> (branch: <b>) parked: <reason>"
#   parked        a close-session-parked marker in the worktree's git dir (date and reason); never removed
#   dirty         uncommitted/untracked work on a branch with commits of its own, or ignored files that are
#                 not regenerable, reported as "dirty: <path> (branch: <b>) ignored: <first 3 paths>"
#   unmerged      commits <default> does not have, merge commits included (`git cherry` omits merges)
#   ready-to-remove  inactive, clean and integrated: the only class --apply removes
# Worktrees under <git-common-dir>/gentle-ai/ are gentle-ai's own (RDD review candidate-views): skipped.
# Usage:
#   cleanup-worktree.sh <repo-path> [--default <branch>] [--apply]
set -euo pipefail
[ $# -ge 1 ] || { echo "usage: cleanup-worktree.sh <repo-path> [--default <branch>] [--apply]" >&2; exit 2; }
repo=$1; shift
default_branch="" apply=0
while [ $# -gt 0 ]; do
  case "$1" in
    --default) default_branch=$2; shift 2 ;;
    --apply) apply=1; shift ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

# Read every line: closing the pipe after the first one makes git die on SIGPIPE and `pipefail` aborts.
main=$(git -C "$repo" worktree list --porcelain | awk '/^worktree / && !seen {print substr($0,10); seen=1}')
[ -n "$main" ] || { echo "could not resolve main worktree for $repo" >&2; exit 1; }
# gentle-ai keeps its RDD review worktrees (candidate-views) here; they are not sessions to clean up.
common=$(git -C "$main" rev-parse --path-format=absolute --git-common-dir)
common=${common%/}
# The ignored-file check shared with finish.sh.
helper=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/ignored-safe.sh
[ -f "$helper" ] || { echo "missing $helper" >&2; exit 1; }
if [ -z "$default_branch" ]; then
  default_branch=$(git -C "$main" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##' || true)
fi
if [ -z "$default_branch" ]; then # no origin/HEAD: only a main/master checkout names the default unambiguously
  current=$(git -C "$main" branch --show-current 2>/dev/null || true)
  case "$current" in
    main | master) default_branch=$current ;;
    *)
      if [ -n "$current" ]; then state="on '$current'"; else state="on a detached HEAD"; fi
      echo "could not resolve the default branch for $main: no origin/HEAD and the main checkout is $state; pass --default <branch>" >&2
      exit 1
      ;;
  esac
fi
ref="origin/$default_branch"
git -C "$main" rev-parse --verify "$ref" >/dev/null 2>&1 || ref="$default_branch"
# A base branch that does not resolve would make every commit look integrated: refuse instead.
git -C "$main" rev-parse --verify "$ref" >/dev/null 2>&1 ||
  { echo "could not resolve the base branch $ref for $main; pass --default <branch>" >&2; exit 1; }

# Collect live process cwds on Linux so we never remove a worktree another session stands in.
live_cwds=$(mktemp); trap 'rm -f "$live_cwds"' EXIT
for p in /proc/[0-9]*/cwd; do
  readlink -f "$p" 2>/dev/null || true
done | sort -u >"$live_cwds"

is_in_use() {
  local wt=$1
  awk -v w="$wt" '$0 == w || index($0, w "/") == 1 { found=1; exit } END { exit !found }' "$live_cwds"
}

# commits of <target> that <ref> does not have; 0 when the target cannot be resolved (the safe answer:
# the worktree is then reported by a class --apply never removes).
commits_out() {
  local n
  n=$(git -C "$main" rev-list --count "$ref..$1" 2>/dev/null) || n=0
  printf '%s' "${n:-0}"
}

cur_wt="" cur_branch=""
process_entry() {
  local wt=$1 br=$2
  [ -n "$wt" ] && [ "$wt" != "$main" ] || return 0
  case "$wt" in # gentle-ai's own review worktrees, neither listed nor removed
    "$common"/gentle-ai|"$common"/gentle-ai/*) return 0 ;;
  esac
  if [ ! -d "$wt" ]; then
    echo "missing: $wt (branch: ${br:-detached}) — never pruned automatically"
    return 0
  fi
  if is_in_use "$wt"; then
    echo "active: $wt (branch: ${br:-detached})"
    return 0
  fi
  local marker reason
  marker=$(git -C "$wt" rev-parse --path-format=absolute --git-dir 2>/dev/null || true)
  marker=${marker:+$marker/close-session-parked}
  reason=""
  if [ -n "$marker" ] && [ -f "$marker" ]; then # a recorded reason, not abandoned work
    reason=$(head -n 1 "$marker" 2>/dev/null | tr -d '\r')
    reason=${reason:-no reason recorded}
  fi
  local target="$br" label="$br"
  if [ -z "$target" ]; then
    target=$(git -C "$wt" rev-parse HEAD 2>/dev/null || true)
    label="detached HEAD"
  fi
  local line
  if [ -n "$(git -C "$wt" status --porcelain --ignore-submodules=none 2>/dev/null)" ]; then
    if [ -n "$target" ] && [ "$(commits_out "$target")" = 0 ]; then # the only copy of that work
      line="sole-copy: $wt (branch: ${br:-detached})"
      [ -z "$reason" ] || line="$line parked: $reason" # the reason must not hide the loss risk
      echo "$line"
    elif [ -n "$reason" ]; then
      echo "parked: $wt ($reason)"
    else
      echo "dirty: $wt (branch: ${br:-detached})"
    fi
    return 0
  fi
  if [ -n "$reason" ]; then
    echo "parked: $wt ($reason)"
    return 0
  fi
  local ignored
  if ! ignored=$("$helper" "$wt"); then # worktree remove deletes ignored files, so only regenerable ones are safe
    echo "dirty: $wt (branch: ${br:-detached}) ignored: $ignored"
    return 0
  fi
  local unmerged merges
  # A comparison that fails proves nothing: never fall through to removal.
  if [ -z "$target" ] || ! unmerged=$(git -C "$main" cherry "$ref" "$target" 2>/dev/null) ||
    ! merges=$(git -C "$main" rev-list --count --merges "$target" --not "$ref" 2>/dev/null); then # cherry omits merges
    echo "unmerged: $wt (could not compare ${label:-HEAD} with $ref)"
    return 0
  fi
  unmerged=$(grep -c '^+' <<<"$unmerged" || true)
  if [ "$merges" -gt 0 ]; then
    echo "unmerged: $wt ($unmerged commits on $label not in $ref, $merges merge commits)"
    return 0
  fi
  if [ "$unmerged" -gt 0 ]; then
    echo "unmerged: $wt ($unmerged commits on $label not in $ref)"
    return 0
  fi
  if [ "$apply" = 1 ]; then
    if git -C "$main" worktree remove "$wt" 2>/dev/null; then
      # -d checks against the upstream, so a main checkout that lags behind origin does not block it.
      [ -z "$br" ] || { git -C "$main" branch --set-upstream-to="$ref" "$br" && git -C "$main" branch -d "$br"; } >/dev/null 2>&1 || true
      echo "removed: $wt (branch: ${br:-detached})"
    else
      echo "refused: $wt (branch: ${br:-detached})"
    fi
  else
    echo "ready-to-remove: $wt (branch: ${br:-detached})"
  fi
}

while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in
    "worktree "*)
      process_entry "$cur_wt" "$cur_branch"
      cur_wt=${line#worktree }; cur_branch=""
      ;;
    "branch refs/heads/"*)
      cur_branch=${line#branch refs/heads/}
      ;;
  esac
done < <(git -C "$main" worktree list --porcelain)
process_entry "$cur_wt" "$cur_branch"
