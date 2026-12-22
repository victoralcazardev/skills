#!/usr/bin/env bash
# Behavioural tests for skills/close-session/scripts/repo-lock.sh.
# Covers live/dead owners, interrupted acquisition (missing metadata) with the
# metadata grace period, strict wrong-owner release, and concurrent contenders
# racing on an unlocked repo and on a stale lock. Never leaves scratch state behind.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script=$(cd "$here/.." && pwd)/skills/close-session/scripts/repo-lock.sh
root=$(mktemp -d "${TMPDIR:-/tmp}/repo-lock-test.XXXXXX")
root=$(cd "$root" && pwd -P)
trap 'rm -rf "$root"' EXIT

export GIT_CONFIG_NOSYSTEM=1
export HOME="$root/home"
unset GIT_CONFIG_GLOBAL || true
mkdir -p "$HOME"

new_repo() {
  local dir
  dir=$(mktemp -d "$root/repo.XXXXXX")
  git init -q "$dir"
  printf '%s\n' "$dir"
}

common_dir() {
  git -C "$1" rev-parse --path-format=absolute --git-common-dir
}

failures=0
fail() {
  printf 'FAIL: %s\n' "$*" >&2
  failures=$((failures + 1))
}

# --- a) live owner -----------------------------------------------------------
test_live_owner() {
  local repo lock out rc=0
  repo=$(new_repo)
  lock="$(common_dir "$repo")/close-session.lock"

  out=$("$script" acquire "$repo" --pid $$ 0)
  [ -n "$out" ] || { fail "live-owner: acquire printed no owner"; return; }
  [ -d "$lock" ] || { fail "live-owner: lock dir missing after acquire"; return; }

  set +e
  "$script" acquire "$repo" contender 0 >/dev/null 2>&1
  rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then
    fail "live-owner: second contender stole an active lock"
    "$script" release "$repo" contender >/dev/null 2>&1 || true
  fi
  if [ ! -d "$lock" ]; then
    fail "live-owner: active lock disappeared while owner alive"
  else
    cur=$(awk -F= '$1=="owner"{print $2}' "$lock/owner" 2>/dev/null || true)
    [ "$cur" = "$$" ] || fail "live-owner: lock owner changed to '$cur'"
  fi

  if ! "$script" release "$repo" "$$" >/dev/null 2>&1; then
    fail "live-owner: owner could not release its own lock"
  fi
  [ ! -d "$lock" ] || fail "live-owner: lock dir remains after release"
  if [ "$failures" -eq 0 ]; then printf 'ok: live owner lock is protected\n'; fi
}

# --- b) dead owner -----------------------------------------------------------
test_dead_owner() {
  local repo lock dead out rc=0
  repo=$(new_repo)
  lock="$(common_dir "$repo")/close-session.lock"
  ( : ) &
  dead=$!
  wait "$dead" 2>/dev/null || true

  "$script" acquire "$repo" --pid "$dead" 0 >/dev/null || { fail "dead-owner: initial acquire failed"; return; }
  out=$("$script" acquire "$repo" recov 0) || rc=$?
  if [ "$rc" -ne 0 ] || [ "$out" != "recov" ]; then
    fail "dead-owner: contender could not reclaim dead-PID lock"
    return
  fi
  cur=$(awk -F= '$1=="owner"{print $2}' "$lock/owner" 2>/dev/null || true)
  [ "$cur" = "recov" ] || fail "dead-owner: lock owner is '$cur', expected recov"
  "$script" release "$repo" recov || fail "dead-owner: release of reclaimed lock failed"
  if [ "$failures" -eq 0 ]; then printf 'ok: dead owner lock is reclaimed\n'; fi
}

# --- c) interrupted acquisition / missing metadata --------------------------
test_missing_metadata() {
  local repo lock rc=0 before out
  repo=$(new_repo)
  lock="$(common_dir "$repo")/close-session.lock"
  before=$failures

  # Fresh bare dir: an active acquirer between mkdir and metadata write.
  mkdir "$lock"
  set +e
  REPO_LOCK_META_GRACE_S=5 "$script" acquire "$repo" intruder 0 >/dev/null 2>&1
  rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then
    fail "missing-meta: fresh bare lock was stolen inside grace period"
    "$script" release "$repo" intruder >/dev/null 2>&1 || true
  fi
  [ -d "$lock" ] || fail "missing-meta: fresh bare lock removed inside grace period"
  rm -rf "$lock"

  # Aged bare dir: interrupted acquisition must be reclaimed safely.
  mkdir "$lock"
  touch -d '20 seconds ago' "$lock"
  set +e
  out=$(REPO_LOCK_META_GRACE_S=2 "$script" acquire "$repo" recoverer 0 2>&1)
  rc=$?
  set -e
  if [ "$rc" -ne 0 ] || [ "$out" != "recoverer" ]; then
    fail "missing-meta: aged bare lock was not reclaimed (rc=$rc out=$out)"
    return
  fi
  "$script" release "$repo" recoverer >/dev/null 2>&1 || true
  if [ "$failures" -eq "$before" ]; then printf 'ok: missing metadata uses grace period\n'; fi
}

# --- c2) malformed / partial lock metadata ----------------------------------
test_malformed_metadata() {
  local before=$failures case_name repo lock rc out
  for case_name in empty owner-only corrupt; do
    repo=$(new_repo)
    lock="$(common_dir "$repo")/close-session.lock"
    mkdir "$lock"
    case "$case_name" in
      empty) : >"$lock/owner" ;;
      owner-only) printf 'owner=orphan\n' >"$lock/owner" ;;
      corrupt) printf 'owner=corrupt\npid=abc\nts=notanumber\n' >"$lock/owner" ;;
    esac

    # Fresh malformed metadata: protected inside the grace period.
    set +e
    REPO_LOCK_POLL_S=0.05 REPO_LOCK_META_GRACE_S=5 "$script" acquire "$repo" intruder 0 >/dev/null 2>&1
    rc=$?
    set -e
    if [ "$rc" -eq 0 ]; then
      fail "malformed-meta ($case_name): fresh lock was stolen inside grace period"
      "$script" release "$repo" intruder >/dev/null 2>&1 || true
    fi
    [ -d "$lock" ] || fail "malformed-meta ($case_name): fresh lock removed inside grace period"

    # Aged malformed metadata: reclaimed via the age grace check.
    if [ -d "$lock" ]; then
      touch -d '20 seconds ago' "$lock"
      set +e
      out=$(REPO_LOCK_POLL_S=0.05 REPO_LOCK_META_GRACE_S=2 "$script" acquire "$repo" recoverer 0 2>&1)
      rc=$?
      set -e
      if [ "$rc" -ne 0 ] || [ "$out" != "recoverer" ]; then
        fail "malformed-meta ($case_name): aged lock was not reclaimed (rc=$rc out=$out)"
      fi
      "$script" release "$repo" recoverer >/dev/null 2>&1 || true
    fi
  done
  if [ "$failures" -eq "$before" ]; then printf 'ok: malformed metadata uses grace period\n'; fi
}

# --- c2) a live --pid owner keeps an old lock; a reused PID does not ---------
test_live_pid_never_expires() {
  local repo lock before rc
  repo=$(new_repo); lock="$(common_dir "$repo")/close-session.lock"; before=$failures
  "$script" acquire "$repo" --pid $$ 0 >/dev/null
  sed -i.bak 's/^ts=.*/ts=1/' "$lock/owner" && rm -f "$lock/owner.bak"
  rc=0; REPO_LOCK_POLL_S=0.05 "$script" acquire "$repo" thief 0 >/dev/null 2>&1 || rc=$?
  [ "$rc" -ne 0 ] || fail "live-pid: an old lock of a live process was reclaimed"
  sed -i.bak '/^start=/d' "$lock/owner" && rm -f "$lock/owner.bak" # written by an older version
  rc=0; REPO_LOCK_POLL_S=0.05 "$script" acquire "$repo" thief 0 >/dev/null 2>&1 || rc=$?
  [ "$rc" -ne 0 ] || fail "live-pid: a lock without start time of a live process was reclaimed"
  printf 'start=1\n' >>"$lock/owner"
  : "$lock/owner" && rm -f "$lock/owner.bak"
  rc=0; REPO_LOCK_POLL_S=0.05 "$script" acquire "$repo" next 0 >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 0 ] || fail "live-pid: a lock left by a reused PID was not reclaimed"
  "$script" release "$repo" next >/dev/null 2>&1 || true
  if [ "$failures" -eq "$before" ]; then printf 'ok: a live pid keeps its lock, a reused pid does not\n'; fi
}

# --- d) strict wrong-owner release ------------------------------------------
test_wrong_owner_release() {
  local repo lock rc max before
  repo=$(new_repo)
  lock="$(common_dir "$repo")/close-session.lock"
  before=$failures

  # Active lock owned by alice.
  max=$("$script" acquire "$repo" alice 0)
  set +e
  "$script" release "$repo" bob >/dev/null 2>&1
  rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then fail "wrong-owner: release by wrong owner succeeded on active lock"; fi
  [ -d "$lock" ] || fail "wrong-owner: active lock removed by wrong owner"
  cur=$(awk -F= '$1=="owner"{print $2}' "$lock/owner" 2>/dev/null || true)
  [ "$cur" = "alice" ] || fail "wrong-owner: active lock owner changed to '$cur'"

  # Stale lock owned by alice: bob still must not release it.
  printf 'owner=alice\npid=999999\nts=1\n' >"$lock/owner"
  set +e
  STALE_LOCK_SECONDS=1 "$script" release "$repo" bob >/dev/null 2>&1
  rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then fail "wrong-owner: release by wrong owner removed a stale lock"; fi
  [ -d "$lock" ] || fail "wrong-owner: stale lock owned by alice removed by bob"
  "$script" release "$repo" alice >/dev/null 2>&1 || true

  # Bare lock with missing metadata: wrong owner must not remove it.
  mkdir "$lock"
  set +e
  REPO_LOCK_META_GRACE_S=0 "$script" release "$repo" bob >/dev/null 2>&1
  rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then fail "wrong-owner: release without owner metadata succeeded"; fi
  [ -d "$lock" ] || fail "wrong-owner: bare lock removed without owner metadata"
  rm -rf "$lock"

  # Missing lock releases cleanly.
  "$script" release "$repo" nobody >/dev/null 2>&1 || fail "wrong-owner: release of absent lock failed"
  if [ "$failures" -eq "$before" ]; then printf 'ok: release requires exact owner\n'; fi
}

# --- e) concurrent contenders ------------------------------------------------
run_contender() {
  local repo=$1 owner=$2 shared_log=$3 hold=$4 rcfile=$5
  local out
  if ! out=$(REPO_LOCK_POLL_S=0.05 "$script" acquire "$repo" "$owner" 15 2>/dev/null); then
    printf 'failed\n' >"$rcfile"
    return 0
  fi
  printf '%s enter\n' "$out" >>"$shared_log"
  sleep "$hold"
  printf '%s exit\n' "$out" >>"$shared_log"
  "$script" release "$repo" "$out" >/dev/null 2>&1 || true
  printf 'done\n' >"$rcfile"
}

check_no_overlap() {
  local log=$1 label=$2
  local awk_out
  awk_out=$(awk '
    $2 == "enter" {
      if (active != "") { printf "overlap: %s already holds lock while %s enters\n", active, $1; bad=1 }
      active = $1; enters++
    }
    $2 == "exit" {
      if (active == "") { printf "overlap: %s exits without holding lock\n", $1; bad=1 }
      else if (active != $1) { printf "overlap: %s exits while %s holds lock\n", $1, active; bad=1 }
      active = ""; exits++
    }
    END {
      if (active != "") { printf "overlap: %s never exited\n", active; bad=1 }
      if (enters != 2 || exits != 2) { printf "incomplete: enters=%d exits=%d\n", enters, exits; bad=1 }
      exit bad
    }
  ' "$log" 2>&1) || { fail "$label: $awk_out"; return; }
}

test_race_unlocked() {
  local repo log before a_rc b_rc go i
  repo=$(new_repo)
  before=$failures
  log="$root/race-unlocked.log"
  : >"$log"
  a_rc="$root/a.rc" b_rc="$root/b.rc"
  go="$root/race-unlocked.go"
  ( while [ ! -f "$go" ]; do sleep 0.01; done; run_contender "$repo" alpha "$log" 0.3 "$a_rc" ) &
  p1=$!
  ( while [ ! -f "$go" ]; do sleep 0.01; done; run_contender "$repo" beta "$log" 0.3 "$b_rc" ) &
  p2=$!
  touch "$go"
  wait "$p1" "$p2"
  [ "$(cat "$a_rc")" = done ] || fail "race-unlocked: contender alpha did not complete"
  [ "$(cat "$b_rc")" = done ] || fail "race-unlocked: contender beta did not complete"
  check_no_overlap "$log" "race-unlocked"
  [ ! -d "$(common_dir "$repo")/close-session.lock" ] || fail "race-unlocked: lock leaked after contenders finished"
  if [ "$failures" -eq "$before" ]; then printf 'ok: unlocked race has mutual exclusion\n'; fi
}

test_race_stale() {
  local repo lock log before a_rc b_rc go wrapdir real_mv dead
  repo=$(new_repo)
  lock="$(common_dir "$repo")/close-session.lock"
  before=$failures
  ( : ) &
  dead=$!
  wait "$dead" 2>/dev/null || true
  mkdir "$lock"
  printf 'owner=stale\npid=%s\nts=1\n' "$dead" >"$lock/owner"

  # Delay the first mv of close-session.lock so a second contender reaches the
  # stale-reclaim path while the first is mid-move.
  wrapdir="$root/wrapbin"
  mkdir -p "$wrapdir"
  real_mv=$(command -v mv)
  cat >"$wrapdir/mv" <<EOF
#!/usr/bin/env bash
if [ "\${1##*/}" = "close-session.lock" ] && [ "\$#" -eq 2 ]; then
  flag=\${WRAP_MV_FLAG:?}
  if ( set -o noclobber; : >"\$flag" ) 2>/dev/null; then
    sleep 0.6
  fi
fi
exec "$real_mv" "\$@"
EOF
  chmod +x "$wrapdir/mv"

  log="$root/race-stale.log"
  : >"$log"
  a_rc="$root/sa.rc" b_rc="$root/sb.rc"
  go="$root/race-stale.go"
  (
    while [ ! -f "$go" ]; do sleep 0.01; done
    export PATH="$wrapdir:$PATH" WRAP_MV_FLAG="$root/mv-delayed"
    STALE_LOCK_SECONDS=60 run_contender "$repo" alpha "$log" 1.2 "$a_rc"
  ) &
  p1=$!
  (
    while [ ! -f "$go" ]; do sleep 0.01; done
    export PATH="$wrapdir:$PATH" WRAP_MV_FLAG="$root/mv-delayed"
    STALE_LOCK_SECONDS=60 run_contender "$repo" beta "$log" 1.2 "$b_rc"
  ) &
  p2=$!
  touch "$go"
  wait "$p1" "$p2"
  [ "$(cat "$a_rc")" = done ] || fail "race-stale: contender alpha did not complete"
  [ "$(cat "$b_rc")" = done ] || fail "race-stale: contender beta did not complete"
  check_no_overlap "$log" "race-stale"
  [ ! -d "$lock" ] || fail "race-stale: lock leaked after contenders finished"
  if [ "$failures" -eq "$before" ]; then printf 'ok: stale-lock race has mutual exclusion\n'; fi
}

test_live_owner
test_dead_owner
test_missing_metadata
test_malformed_metadata
test_wrong_owner_release
test_race_unlocked
test_race_stale
test_live_pid_never_expires

if [ "$failures" -gt 0 ]; then
  printf 'repo-lock tests: %d failure(s)\n' "$failures" >&2
  exit 1
fi
printf 'repo-lock tests: all passed\n'
