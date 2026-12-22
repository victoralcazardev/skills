#!/usr/bin/env bash
# Crash-safe repo lock for close-session across worktrees of the same git repo.
# Usage:
#   repo-lock.sh acquire <repo-path> [--pid <live-pid> | <lease-token>] [timeout-seconds]
#   repo-lock.sh release <repo-path> <owner-id>
# Prints "<owner-id>" on stdout on acquire.
# A --pid lock is stale only when that process is gone (its start time tells a reused PID apart), however
# long it runs. Stale locks (leases older than REPO_LOCK_STALE_S, default 1800, dead --pid, or missing metadata older than REPO_LOCK_META_GRACE_S, default 5) are reclaimed
# under a short-lived reclaim mutex via atomic rename.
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
stale_after=${STALE_LOCK_SECONDS:-${REPO_LOCK_STALE_S:-1800}}
meta_grace=${REPO_LOCK_META_GRACE_S:-5}
reclaim_after=${REPO_LOCK_RECLAIM_STALE_S:-$meta_grace}
poll=${REPO_LOCK_POLL_S:-2}

common=$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)
lock="$common/close-session.lock"
meta="$lock/owner"
reclaim="$lock.reclaim"

reclaim_held=0
current_tmp=""
cleanup() {
  if [ -n "$current_tmp" ]; then rm -f "$current_tmp" 2>/dev/null || true; fi
  if [ "$reclaim_held" = 1 ]; then
    rmdir "$reclaim" 2>/dev/null || true
    reclaim_held=0
  fi
}
trap cleanup EXIT

# The one atomic step. Not the mkdir command: the Rust coreutils of Ubuntu 26.04 let two racers both succeed.
if command -v perl >/dev/null 2>&1; then
  take_dir() { perl -e 'exit !mkdir $ARGV[0]' -- "$1" 2>/dev/null; }
else
  take_dir() { mkdir "$1" 2>/dev/null; }
fi

dir_age() {
  local m now
  now=$(date +%s)
  if m=$(stat -c %Y "$1" 2>/dev/null); then
    :
  elif m=$(stat -f %m "$1" 2>/dev/null); then
    :
  else
    return 1
  fi
  echo $((now - m))
}

pid_start() { # process start time: /proc on Linux, ps elsewhere; empty when unknown
  if [ -r "/proc/$1/stat" ]; then
    sed 's/.*) //' "/proc/$1/stat" 2>/dev/null | cut -d' ' -f20
  else
    ps -o lstart= -p "$1" 2>/dev/null | tr -s ' ' '_' || true
  fi
}

is_stale() {
  [ -d "$lock" ] || return 1
  if [ ! -f "$meta" ]; then
    local age
    age=$(dir_age "$lock") || return 1
    [ "$age" -ge "$meta_grace" ] && return 0
    return 1
  fi
  local pid ts now age
  pid=$(awk -F= '$1=="pid"{print $2}' "$meta" 2>/dev/null || true)
  ts=$(awk -F= '$1=="ts"{print $2}' "$meta" 2>/dev/null || true)
  if ! [[ $pid =~ ^[0-9]+$ ]] && ! [[ $ts =~ ^[0-9]+$ ]]; then
    # Malformed/incomplete owner metadata (empty, truncated, or owner-only):
    # apply the same age grace period as missing metadata.
    age=$(dir_age "$lock") || return 1
    [ "$age" -ge "$meta_grace" ] && return 0
    return 1
  fi
  if [[ $pid =~ ^[0-9]+$ ]]; then
    kill -0 "$pid" 2>/dev/null || return 0
    local start
    start=$(awk -F= '$1=="start"{print $2}' "$meta" 2>/dev/null || true)
    [ -n "$start" ] && [ "$(pid_start "$pid")" != "$start" ]
    return
  fi
  now=$(date +%s)
  if [[ $ts =~ ^[0-9]+$ ]] && [ $((now - ts)) -ge "$stale_after" ]; then
    return 0
  fi
  return 1
}

acquire_reclaim_mutex() {
  if take_dir "$reclaim"; then
    reclaim_held=1
    return 0
  fi
  local age
  age=$(dir_age "$reclaim") || return 1
  if [ "$age" -ge "$reclaim_after" ]; then
    local dead_reclaim="${reclaim}.stale.$$"
    if mv "$reclaim" "$dead_reclaim" 2>/dev/null; then
      rm -rf "$dead_reclaim" 2>/dev/null || true
    fi
  fi
  return 1
}

release_reclaim_mutex() {
  if [ "$reclaim_held" = 1 ]; then
    rmdir "$reclaim" 2>/dev/null || true
    reclaim_held=0
  fi
}

reclaim_stale() {
  # Serialize is_stale + rename behind the reclaim mutex, then re-check under
  # the mutex so two contenders can never steal a freshly acquired lock.
  is_stale || return 1
  acquire_reclaim_mutex || return 1
  local reclaimed=1
  if [ -d "$lock" ] && is_stale; then
    local graveyard="${lock}.stale.$$"
    if mv "$lock" "$graveyard" 2>/dev/null; then
      rm -rf "$graveyard" 2>/dev/null || true
      reclaimed=0
    fi
  fi
  release_reclaim_mutex
  return "$reclaimed"
}

write_metadata() {
  # Write to a temp file inside the lock dir, then rename atomically into place
  # so a partial owner file is never visible to contenders.
  current_tmp="$lock/.owner.$$"
  {
    printf 'owner=%s\n' "$owner"
    if [ "$pid_mode" = 1 ]; then printf 'pid=%s\nstart=%s\n' "$owner" "$(pid_start "$owner")"; fi
    printf 'ts=%s\n' "$(date +%s)"
  } >"$current_tmp"
  mv -f "$current_tmp" "$meta"
  current_tmp=""
}

lock_owner() {
  awk -F= '$1=="owner"{print $2}' "$meta" 2>/dev/null || true
}

case "$action" in
  acquire)
    [ -n "$owner" ] || owner="lease-$(date +%s)-$$-${RANDOM:-0}"
    deadline=$(( $(date +%s) + timeout ))
    while true; do
      if take_dir "$lock"; then
        write_metadata
        echo "$owner"
        exit 0
      fi
      if reclaim_stale; then
        continue
      fi
      if [ "$(date +%s)" -ge "$deadline" ]; then
        cur=$(lock_owner)
        echo "lock held: $lock (owner: ${cur:-unknown})" >&2
        exit 1
      fi
      sleep "$poll"
    done
    ;;
  release)
    [ -n "$owner" ] || { echo "repo-lock: release requires <owner-id>" >&2; exit 2; }
    if [ ! -d "$lock" ]; then exit 0; fi
    while ! acquire_reclaim_mutex; do
      sleep 0.05
    done
    cur=$(lock_owner)
    if [ -z "$cur" ] || [ "$cur" != "$owner" ] || [ ! -d "$lock" ]; then
      release_reclaim_mutex
      if [ ! -d "$lock" ]; then exit 0; fi
      echo "refusing to release lock owned by '${cur:-unknown}' (ours: '$owner')" >&2
      exit 1
    fi
    graveyard="${lock}.stale.$$"
    if mv "$lock" "$graveyard" 2>/dev/null; then
      rm -rf "$graveyard" 2>/dev/null || true
    fi
    release_reclaim_mutex
    ;;
  *)
    echo "usage: repo-lock.sh acquire|release <repo-path> [--pid <pid>|<owner>] [timeout-s]" >&2
    exit 2
    ;;
esac
