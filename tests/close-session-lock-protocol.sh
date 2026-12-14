#!/usr/bin/env bash
# Static + behavioural tests for the close-session lock protocol.
# Verifies SKILL.md and references/git-safety.md use repo-lock.sh as the single
# lock protocol (direct integration and parent handoff, transfer, trap release,
# no double acquisition) and exercises transfer/release/error/wrong-owner/direct
# flows against repo-lock.sh in temporary git repos. Never leaves scratch state.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd "$here/.." && pwd)
script="$repo_root/skills/close-session/scripts/repo-lock.sh"
integrate="$repo_root/skills/close-session/scripts/integrate.sh"
skill="$repo_root/skills/close-session/SKILL.md"
safety="$repo_root/skills/close-session/references/git-safety.md"
root=$(mktemp -d "${TMPDIR:-/tmp}/close-session-lock-protocol.XXXXXX")
root=$(cd "$root" && pwd -P)
trap 'rm -rf "$root"' EXIT

export GIT_CONFIG_NOSYSTEM=1
export HOME="$root/home"
unset GIT_CONFIG_GLOBAL || true
mkdir -p "$HOME"
git config --global user.email test@example.com
git config --global user.name Test
git config --global init.defaultBranch main

failures=0
fail() {
  printf 'FAIL: %s\n' "$*" >&2
  failures=$((failures + 1))
}

new_repo() {
  local dir
  dir=$(mktemp -d "$root/repo.XXXXXX")
  git init -q "$dir"
  printf '%s\n' "$dir"
}

common_dir() {
  git -C "$1" rev-parse --path-format=absolute --git-common-dir
}

wait_for_file() {
  local f=$1 i=0
  while [ ! -e "$f" ]; do
    i=$((i + 1))
    [ "$i" -le 200 ] || return 1
    sleep 0.05
  done
}

# --- a) static protocol contract --------------------------------------------
test_static_contract() {
  local f before
  before=$failures
  for f in "$skill" "$safety"; do
    if grep -Fq 'mkdir "$lock"' "$f"; then
      fail "static: $(basename "$f") still documents raw mkdir lock ownership"
    fi
    if grep -Fq 'rmdir "$lock"' "$f"; then
      fail "static: $(basename "$f") still documents raw rmdir lock ownership"
    fi
    grep -Fq 'repo-lock.sh' "$f" || fail "static: $(basename "$f") does not reference repo-lock.sh"
    grep -Fq 'LOCK_OWNER' "$f" || fail "static: $(basename "$f") does not document LOCK_OWNER transfer"
    grep -qi 'transfer' "$f" || fail "static: $(basename "$f") does not describe lock transfer"
    grep -qi 'double acquisition' "$f" || fail "static: $(basename "$f") does not forbid double acquisition"
    grep -Eq 'trap .*repo-lock\.sh release.*EXIT' "$f" || fail "static: $(basename "$f") lacks trap release on EXIT"
    grep -Fq 'LOCK_OWNER=$(<skill dir>/scripts/repo-lock.sh acquire <main> --pid $$)' "$f" || \
      fail "static: $(basename "$f") lacks single-shell acquire <main> --pid \$\$ command"
    grep -qi 'single-shell critical section' "$f" || \
      fail "static: $(basename "$f") lacks single-shell critical section rule"
    grep -Fq 'separate shell call' "$f" || \
      fail "static: $(basename "$f") lacks separate-shell-call warning"
    grep -qi 'does not hold a lock across its own exit' "$f" || \
      fail "static: $(basename "$f") lacks child-exit lock lifetime rule"
  done
  if grep -Fq 'LOCK_OWNER=<LOCK_OWNER>' "$safety"; then
    fail "static: git-safety.md still defaults parent handoff to a pre-acquired token"
  fi
  if [ "$failures" -eq "$before" ]; then printf 'ok: static protocol contract\n'; fi
}

# --- b) transfer without double acquisition ---------------------------------
test_transfer_clean_exit() {
  local repo lock before parent ready go rc owner token
  repo=$(new_repo)
  lock="$(common_dir "$repo")/close-session.lock"
  before=$failures
  token="lease-transfer-$$"
  ready="$root/transfer.ready"
  go="$root/transfer.go"
  rc="$root/transfer.rc"

  owner=$("$script" acquire "$repo" "$token" 0)
  [ "$owner" = "$token" ] || { fail "transfer: acquire returned '$owner'"; return; }

  cat >"$root/parent-transfer.sh" <<'EOF'
set -euo pipefail
: "${LOCK_OWNER:?LOCK_OWNER must be transferred from the session}"
: "${REPO:?}" ; : "${LOCK_SCRIPT:?}" ; : "${READY:?}" ; : "${GO:?}"
trap '"$LOCK_SCRIPT" release "$REPO" "$LOCK_OWNER"' EXIT
touch "$READY"
while [ ! -e "$GO" ]; do sleep 0.02; done
EOF

  REPO="$repo" LOCK_OWNER="$owner" LOCK_SCRIPT="$script" READY="$ready" GO="$go" \
    bash -euo pipefail "$root/parent-transfer.sh" &
  parent=$!
  if ! wait_for_file "$ready"; then
    fail "transfer: parent never reached ready state"
    kill "$parent" 2>/dev/null || true
    wait "$parent" 2>/dev/null || true
    return
  fi

  # A second contender must be blocked while the parent holds the transferred lock.
  set +e
  REPO_LOCK_POLL_S=0.05 "$script" acquire "$repo" contender 0 >/dev/null 2>&1
  rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then fail "transfer: contender acquired while parent held transferred lock"; fi
  [ -d "$lock" ] || fail "transfer: lock vanished while parent held it"

  # Double acquisition by the parent must fail (would deadlock/time out).
  set +e
  REPO_LOCK_POLL_S=0.05 "$script" acquire "$repo" "$owner" 0 >/dev/null 2>&1
  rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then fail "transfer: re-acquiring the same token was not blocked"; fi

  touch "$go"
  wait "$parent"
  [ ! -d "$lock" ] || fail "transfer: trap did not release the lock on normal exit"
  "$script" acquire "$repo" next 0 >/dev/null || { fail "transfer: next contender could not acquire after parent exit"; return; }
  "$script" release "$repo" next >/dev/null || fail "transfer: next contender release failed"
  if [ "$failures" -eq "$before" ]; then printf 'ok: transferred lock blocks contenders and releases on EXIT\n'; fi
}

# --- c) release on error / abort --------------------------------------------
test_transfer_error_exit() {
  local repo lock before rc owner token
  repo=$(new_repo)
  lock="$(common_dir "$repo")/close-session.lock"
  before=$failures
  token="lease-abort-$$"
  owner=$("$script" acquire "$repo" "$token" 0)

  cat >"$root/parent-abort.sh" <<'EOF'
set -euo pipefail
: "${LOCK_OWNER:?}" ; : "${REPO:?}" ; : "${LOCK_SCRIPT:?}"
trap '"$LOCK_SCRIPT" release "$REPO" "$LOCK_OWNER"' EXIT
echo "step before failure"
false
echo "must not be reached"
EOF

  set +e
  REPO="$repo" LOCK_OWNER="$owner" LOCK_SCRIPT="$script" \
    bash -euo pipefail "$root/parent-abort.sh" >/dev/null 2>&1
  rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then fail "abort: parent script unexpectedly succeeded"; fi
  [ ! -d "$lock" ] || fail "abort: trap did not release the lock on non-zero exit"
  "$script" acquire "$repo" after-abort 0 >/dev/null || { fail "abort: next contender could not acquire"; return; }
  "$script" release "$repo" after-abort >/dev/null || fail "abort: release failed"
  if [ "$failures" -eq "$before" ]; then printf 'ok: transferred lock releases on error exit\n'; fi
}

# --- d) wrong-owner transfer safety -----------------------------------------
test_wrong_owner_transfer() {
  local repo lock before rc owner token cur
  repo=$(new_repo)
  lock="$(common_dir "$repo")/close-session.lock"
  before=$failures
  token="lease-owner-$$"
  owner=$("$script" acquire "$repo" "$token" 0)

  set +e
  "$script" release "$repo" "wrong-owner" >/dev/null 2>&1
  rc=$?
  set -e
  if [ "$rc" -ne 1 ]; then fail "wrong-owner: release exited $rc, expected 1"; fi
  [ -d "$lock" ] || fail "wrong-owner: live lock was removed"
  cur=$(awk -F= '$1=="owner"{print $2}' "$lock/owner" 2>/dev/null || true)
  [ "$cur" = "$owner" ] || fail "wrong-owner: live lock owner changed to '$cur'"

  "$script" release "$repo" "$owner" >/dev/null || fail "wrong-owner: real owner release failed"
  [ ! -d "$lock" ] || fail "wrong-owner: lock remained after real owner release"
  if [ "$failures" -eq "$before" ]; then printf 'ok: wrong-owner transfer is refused\n'; fi
}

# --- e) direct parent acquisition (no pre-acquired lock) --------------------
test_direct_parent_acquisition() {
  local repo lock before parent ready go rc
  repo=$(new_repo)
  lock="$(common_dir "$repo")/close-session.lock"
  before=$failures
  ready="$root/direct.ready"
  go="$root/direct.go"

  cat >"$root/parent-direct.sh" <<'EOF'
set -euo pipefail
: "${REPO:?}" ; : "${LOCK_SCRIPT:?}" ; : "${READY:?}" ; : "${GO:?}"
LOCK_OWNER=$("$LOCK_SCRIPT" acquire "$REPO" --pid $$)
trap '"$LOCK_SCRIPT" release "$REPO" "$LOCK_OWNER"' EXIT
touch "$READY"
while [ ! -e "$GO" ]; do sleep 0.02; done
EOF

  REPO="$repo" LOCK_SCRIPT="$script" READY="$ready" GO="$go" \
    bash -euo pipefail "$root/parent-direct.sh" &
  parent=$!
  if ! wait_for_file "$ready"; then
    fail "direct: parent never reached ready state"
    kill "$parent" 2>/dev/null || true
    wait "$parent" 2>/dev/null || true
    return
  fi
  [ -d "$lock" ] || fail "direct: parent did not hold lock"
  set +e
  REPO_LOCK_POLL_S=0.05 "$script" acquire "$repo" contender 0 >/dev/null 2>&1
  rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then fail "direct: contender acquired while parent held lock"; fi
  touch "$go"
  wait "$parent"
  [ ! -d "$lock" ] || fail "direct: trap did not release lock on EXIT"
  "$script" acquire "$repo" after-direct 0 >/dev/null || { fail "direct: next contender could not acquire"; return; }
  "$script" release "$repo" after-direct >/dev/null || fail "direct: release failed"
  if [ "$failures" -eq "$before" ]; then printf 'ok: direct parent acquisition holds and releases on EXIT\n'; fi
}

# --- f) child exits cleanly, parent handoff acquires once and releases on EXIT --------------
new_handoff_fixture() { # <dir>: bare origin + main checkout + feature worktree
  local dir=$1
  mkdir -p "$dir"
  git init -q --bare "$dir/origin.git"
  git init -q "$dir/main"
  git -C "$dir/main" remote add origin "$dir/origin.git"
  printf 'base\n' >"$dir/main/base.txt"
  git -C "$dir/main" add base.txt
  git -C "$dir/main" commit -qm base
  git -C "$dir/main" push -qu origin main
  git -C "$dir/main" worktree add -qb feat "$dir/wt"
  printf 'work\n' >"$dir/wt/work.txt"
  git -C "$dir/wt" add work.txt
  git -C "$dir/wt" commit -qm work
}

contender_blocked() { # <repo>: succeeds when a contender cannot acquire
  local repo=$1 rc=0
  REPO_LOCK_POLL_S=0.05 "$script" acquire "$repo" contender 0 >/dev/null 2>&1 || rc=$?
  [ "$rc" -ne 0 ]
}

test_child_exits_before_parent_handoff() {
  local fixtures=$root/handoff-fixture repo_main repo_wt lock tested parent ready go owner rc
  local ready2 before=$failures
  new_handoff_fixture "$fixtures"
  repo_main=$fixtures/main repo_wt=$fixtures/wt
  lock="$(common_dir "$repo_main")/close-session.lock"

  cat >"$root/child-prepare.sh" <<'EOF'
set -euo pipefail
: "${INTEGRATE:?}" "${WT:?}" "${TESTED_FILE:?}"
tested=$(CLOSE_SESSION_REMOTE_AUTHORIZED=1 "$INTEGRATE" prepare "$WT" main true 2>/dev/null)
printf '%s\n' "$tested" >"$TESTED_FILE"
EOF
  if ! INTEGRATE="$integrate" WT="$repo_wt" TESTED_FILE="$root/handoff.tested" \
      bash -euo pipefail "$root/child-prepare.sh"; then
    fail "child-exit: child prepare failed"
    return
  fi
  tested=$(cat "$root/handoff.tested")
  [ -n "$tested" ] || { fail "child-exit: child produced no tested sha"; return; }
  [ ! -d "$lock" ] || fail "child-exit: child left a lock behind after exiting"

  cat >"$root/parent-handoff.sh" <<'EOF'
set -euo pipefail
: "${REPO:?}" "${MAIN:?}" "${WT:?}" "${LOCK_SCRIPT:?}" "${INTEGRATE:?}" "${TESTED:?}" "${READY:?}" "${GO:?}"
LOCK_OWNER=$("$LOCK_SCRIPT" acquire "$REPO" --pid $$)
trap '"$LOCK_SCRIPT" release "$REPO" "$LOCK_OWNER"' EXIT
test "$(git -C "$MAIN" branch --show-current)" = main
test "$(git -C "$WT" rev-parse HEAD)" = "$TESTED"
touch "$READY"
while [ ! -e "$GO" ]; do sleep 0.02; done
git -C "$WT" push -q origin "$TESTED:refs/heads/main"
CLOSE_SESSION_REMOTE_AUTHORIZED=1 "$INTEGRATE" sync-main "$MAIN" main >/dev/null
test "$(git -C "$MAIN" rev-parse HEAD)" = "$TESTED"
test -z "$(git -C "$MAIN" status --porcelain)"
EOF

  ready="$root/handoff.ready"
  go="$root/handoff.go"
  rm -f "$ready" "$go"
  REPO="$repo_main" MAIN="$repo_main" WT="$repo_wt" LOCK_SCRIPT="$script" INTEGRATE="$integrate" \
    TESTED="$tested" READY="$ready" GO="$go" \
    bash -euo pipefail "$root/parent-handoff.sh" &
  parent=$!
  if ! wait_for_file "$ready"; then
    fail "child-exit: parent handoff never reached ready state"
    kill "$parent" 2>/dev/null || true
    wait "$parent" 2>/dev/null || true
    return
  fi
  if ! contender_blocked "$repo_main"; then
    fail "child-exit: contender acquired while parent checked HEAD before push/sync-main"
  fi
  owner=$(awk -F= '$1=="owner"{print $2}' "$lock/owner" 2>/dev/null || true)
  [ "$owner" = "$parent" ] || fail "child-exit: lock owner is '$owner', expected parent PID '$parent'"
  touch "$go"
  wait "$parent"
  [ ! -d "$lock" ] || fail "child-exit: parent EXIT trap did not release lock after normal finish"
  [ "$(git -C "$repo_main" rev-parse HEAD)" = "$tested" ] || \
    fail "child-exit: main was not fast-forwarded to tested sha"
  [ "$(git -C "$fixtures/origin.git" rev-parse refs/heads/main)" = "$tested" ] || \
    fail "child-exit: origin main was not pushed"

  cat >"$root/parent-error.sh" <<'EOF'
set -euo pipefail
: "${REPO:?}" "${LOCK_SCRIPT:?}" "${READY:?}"
LOCK_OWNER=$("$LOCK_SCRIPT" acquire "$REPO" --pid $$)
trap '"$LOCK_SCRIPT" release "$REPO" "$LOCK_OWNER"' EXIT
touch "$READY"
false
EOF
  ready2="$root/handoff-error.ready"
  rm -f "$ready2"
  set +e
  REPO="$repo_main" LOCK_SCRIPT="$script" READY="$ready2" \
    bash -euo pipefail "$root/parent-error.sh" >/dev/null 2>&1
  rc=$?
  set -e
  [ "$rc" -ne 0 ] || fail "child-exit: error handoff unexpectedly exited 0"
  [ -e "$ready2" ] || fail "child-exit: error handoff did not run past acquire"
  [ ! -d "$lock" ] || fail "child-exit: parent EXIT trap did not release lock on error exit"
  if ! "$script" acquire "$repo_main" after-handoff 0 >/dev/null; then
    fail "child-exit: next contender could not acquire after parent handoff"
  else
    "$script" release "$repo_main" after-handoff >/dev/null || fail "child-exit: release failed"
  fi
  if [ "$failures" -eq "$before" ]; then
    printf 'ok: child exits cleanly and parent handoff acquires once and releases on EXIT\n'
  fi
}

# --- g) single-shell critical section vs separate-shell trap pitfall -----------------------
test_single_shell_critical_section() {
  local fixtures=$root/single-shell-fixture repo_main repo_wt lock before tested blocked log
  local pit_repo pit_lock
  before=$failures
  new_handoff_fixture "$fixtures"
  repo_main=$fixtures/main repo_wt=$fixtures/wt
  lock="$(common_dir "$repo_main")/close-session.lock"
  blocked="$root/single-shell.blocked"
  : >"$blocked"

  cat >"$root/single-shell.sh" <<'EOF'
set -euo pipefail
: "${REPO:?}" "${MAIN:?}" "${WT:?}" "${LOCK_SCRIPT:?}" "${INTEGRATE:?}" "${TESTED_FILE:?}" "${BLOCK_LOG:?}"
LOCK_OWNER=$("$LOCK_SCRIPT" acquire "$REPO" --pid $$)
trap '"$LOCK_SCRIPT" release "$REPO" "$LOCK_OWNER"' EXIT
step() {
  local label=$1 rc=0
  REPO_LOCK_POLL_S=0.05 "$LOCK_SCRIPT" acquire "$REPO" contender 0 >/dev/null 2>&1 || rc=$?
  printf '%s=%s\n' "$label" "$rc" >>"$BLOCK_LOG"
  [ "$rc" -ne 0 ]
}
step after_acquire
tested=$(CLOSE_SESSION_REMOTE_AUTHORIZED=1 "$INTEGRATE" prepare "$WT" main true 2>/dev/null)
step after_prepare
git -C "$WT" push -q origin "$tested:refs/heads/main"
step after_push
CLOSE_SESSION_REMOTE_AUTHORIZED=1 "$INTEGRATE" sync-main "$MAIN" main >/dev/null
step after_sync_main
printf '%s\n' "$tested" >"$TESTED_FILE"
EOF
  if ! REPO="$repo_main" MAIN="$repo_main" WT="$repo_wt" LOCK_SCRIPT="$script" INTEGRATE="$integrate" \
      TESTED_FILE="$root/single-shell.tested" BLOCK_LOG="$blocked" \
      bash -euo pipefail "$root/single-shell.sh"; then
    fail "single-shell: fail-fast critical section shell failed"
    return
  fi
  tested=$(cat "$root/single-shell.tested")
  while IFS= read -r line; do
    case "$line" in
      after_acquire=0|after_prepare=0|after_push=0|after_sync_main=0)
        fail "single-shell: contender acquired at $line" ;;
    esac
  done <"$blocked"
  for step in after_acquire after_prepare after_push after_sync_main; do
    if ! grep -q "^${step}=1$" "$blocked"; then
      fail "single-shell: contender was not blocked at $step"
    fi
  done
  [ ! -d "$lock" ] || fail "single-shell: EXIT trap did not release lock after shell exit"
  [ "$(git -C "$repo_main" rev-parse HEAD)" = "$tested" ] || \
    fail "single-shell: main was not fast-forwarded to tested sha"

  # Separate-shell pitfall: acquire + EXIT trap in a short shell releases the lock on shell
  # exit, so the next shell call can be stolen from (why acquire/trap through deploy must be one shell).
  pit_repo=$(new_repo)
  pit_lock="$(common_dir "$pit_repo")/close-session.lock"
  cat >"$root/separate-shell.sh" <<'EOF'
set -euo pipefail
: "${REPO:?}" "${LOCK_SCRIPT:?}"
LOCK_OWNER=$("$LOCK_SCRIPT" acquire "$REPO" --pid $$)
trap '"$LOCK_SCRIPT" release "$REPO" "$LOCK_OWNER"' EXIT
EOF
  REPO="$pit_repo" LOCK_SCRIPT="$script" bash -euo pipefail "$root/separate-shell.sh"
  [ ! -d "$pit_lock" ] || fail "single-shell: separate-shell pitfall fixture did not release on exit"
  if ! "$script" acquire "$pit_repo" contender 0 >/dev/null 2>&1; then
    fail "single-shell: separate-shell trap pitfall was not detected"
  else
    "$script" release "$pit_repo" contender >/dev/null || fail "single-shell: pitfall release failed"
  fi
  if [ "$failures" -eq "$before" ]; then
    printf 'ok: single-shell critical section keeps lock held across every step\n'
  fi
}

# --- h) lease token transferred from child without EXIT trap survives child exit -----------
test_lease_token_transfer_after_child_exit() {
  local repo lock before owner ready go parent
  before=$failures
  repo=$(new_repo)
  lock="$(common_dir "$repo")/close-session.lock"
  ready="$root/lease-parent.ready"
  go="$root/lease-parent.go"

  cat >"$root/lease-child.sh" <<'EOF'
set -euo pipefail
: "${REPO:?}" "${LOCK_SCRIPT:?}" "${TOKEN_FILE:?}"
owner=$("$LOCK_SCRIPT" acquire "$REPO" "lease-child-$$" 0)
# No EXIT trap on the child: the token is transferred to the still-running parent.
printf '%s\n' "$owner" >"$TOKEN_FILE"
EOF
  REPO="$repo" LOCK_SCRIPT="$script" TOKEN_FILE="$root/lease.token" \
    bash -euo pipefail "$root/lease-child.sh"
  owner=$(cat "$root/lease.token")
  [ -n "$owner" ] || { fail "lease-transfer: child produced no owner token"; return; }
  [ -d "$lock" ] || fail "lease-transfer: lock vanished when child exited without EXIT trap"
  if ! contender_blocked "$repo"; then
    fail "lease-transfer: contender acquired after child exited"
  fi

  cat >"$root/lease-parent.sh" <<'EOF'
set -euo pipefail
: "${REPO:?}" "${LOCK_SCRIPT:?}" "${LOCK_OWNER:?}" "${READY:?}" "${GO:?}"
trap '"$LOCK_SCRIPT" release "$REPO" "$LOCK_OWNER"' EXIT
touch "$READY"
while [ ! -e "$GO" ]; do sleep 0.02; done
EOF
  rm -f "$ready" "$go"
  REPO="$repo" LOCK_SCRIPT="$script" LOCK_OWNER="$owner" READY="$ready" GO="$go" \
    bash -euo pipefail "$root/lease-parent.sh" &
  parent=$!
  if ! wait_for_file "$ready"; then
    fail "lease-transfer: parent never reached ready state"
    kill "$parent" 2>/dev/null || true
    wait "$parent" 2>/dev/null || true
    return
  fi
  if ! contender_blocked "$repo"; then
    fail "lease-transfer: contender acquired while parent held transferred token"
  fi
  touch "$go"
  wait "$parent"
  [ ! -d "$lock" ] || fail "lease-transfer: parent EXIT trap did not release transferred token"
  if ! "$script" acquire "$repo" after-lease 0 >/dev/null; then
    fail "lease-transfer: next contender could not acquire after parent exit"
  else
    "$script" release "$repo" after-lease >/dev/null || fail "lease-transfer: release failed"
  fi
  if [ "$failures" -eq "$before" ]; then
    printf 'ok: child without EXIT trap transfers lease token that parent releases on EXIT\n'
  fi
}

test_static_contract
test_transfer_clean_exit
test_transfer_error_exit
test_wrong_owner_transfer
test_direct_parent_acquisition
test_child_exits_before_parent_handoff
test_single_shell_critical_section
test_lease_token_transfer_after_child_exit

if [ "$failures" -gt 0 ]; then
  printf 'close-session lock protocol tests: %d failure(s)\n' "$failures" >&2
  exit 1
fi
printf 'close-session lock protocol tests: all passed\n'
