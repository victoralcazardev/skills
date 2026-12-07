#!/usr/bin/env bash
# Crash-safe repo lock for close-session across worktrees of the same git repo.
# Usage:
#   repo-lock.sh acquire <repo-path> [--pid <live-pid> | <lease-token>] [timeout-seconds]
#   repo-lock.sh release <repo-path> <owner-id>
# Prints "<owner-id>" on stdout on acquire.
# Stale locks (older than STALE_LOCK_SECONDS, default 1800, or dead --pid) are reclaimed atomically via mv.
set -euo pipefail
[ $# -ge 2 ] || { echo "usage: repo-lock.sh acquire|release <repo-path> [--pid <pid>|<owner>] [timeout-s]" >&2; exit 2; }
action=$1 repo=$2; shift 2
pid_mode=0 owner="" timeout=900
if [ "${1:-}" = "--pid" ]; then
  [ $# -ge 2 ] || { echo "repo-lock: --pid requires a numeric PID" >&2; exit 2; }
  pid_mode=1 owner=$2; shift 2
elif [ $# -ge 1 ]; then
  owner=$1; shift
fi
[ $# -eq 0 ] || timeout=$1
stale_after=${STALE_LOCK_SECONDS:-1800}

common=$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)
lock="$common/close-session.lock"
meta="$lock/owner"

is_stale() {
  [ -f "$meta" ] || return 1
  local pid ts now
  pid=$(awk -F= '$1=="pid"{print $2}' "$meta" 2>/dev/null || true)
  ts=$(awk -F= '$1=="ts"{print $2}' "$meta" 2>/dev/null || true)
  now=$(date +%s)
  if [[ $pid =~ ^[0-9]+$ ]] && ! kill -0 "$pid" 2>/dev/null; then
    return 0
  fi
  if [[ $ts =~ ^[0-9]+$ ]] && [ $((now - ts)) -ge "$stale_after" ]; then
    return 0
  fi
  return 1
}

reclaim_stale() {
  # Atomic rename avoids TOCTOU race where two waiters delete a freshly acquired lock.
  local graveyard="${lock}.stale.$$"
  if mv "$lock" "$graveyard" 2>/dev/null; then
    rm -rf "$graveyard" 2>/dev/null || true
  fi
}

case "$action" in
  acquire)
    [ -n "$owner" ] || owner="lease-$(date +%s)-$$-${RANDOM:-0}"
    deadline=$(( $(date +%s) + timeout ))
    while true; do
      if mkdir "$lock" 2>/dev/null; then
        {
          printf 'owner=%s\n' "$owner"
          [ "$pid_mode" = 1 ] && printf 'pid=%s\n' "$owner"
          printf 'ts=%s\n' "$(date +%s)"
        } >"$meta"
        echo "$owner"
        exit 0
      fi
      if is_stale; then
        reclaim_stale
        continue
      fi
      if [ "$(date +%s)" -ge "$deadline" ]; then
        echo "lock held: $lock (owner: $(tr '\n' ' ' <"$meta" 2>/dev/null || echo unknown))" >&2
        exit 1
      fi
      sleep 2
    done
    ;;
  release)
    [ -n "$owner" ] || { echo "repo-lock: release requires <owner-id>" >&2; exit 2; }
    if [ ! -d "$lock" ]; then exit 0; fi
    cur=$(awk -F= '$1=="owner"{print $2}' "$meta" 2>/dev/null || true)
    if [ -z "$cur" ] || [ "$cur" = "$owner" ] || is_stale; then
      reclaim_stale
    else
      echo "refusing to release lock owned by '$cur' (ours: '$owner')" >&2
      exit 1
    fi
    ;;
  *)
    echo "usage: repo-lock.sh acquire|release <repo-path> [--pid <pid>|<owner>] [timeout-s]" >&2
    exit 2
    ;;
esac
