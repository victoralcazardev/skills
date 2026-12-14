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
skill="$repo_root/skills/close-session/SKILL.md"
safety="$repo_root/skills/close-session/references/git-safety.md"
root=$(mktemp -d "${TMPDIR:-/tmp}/close-session-lock-protocol.XXXXXX")
root=$(cd "$root" && pwd -P)
trap 'rm -rf "$root"' EXIT

export GIT_CONFIG_NOSYSTEM=1
export HOME="$root/home"
unset GIT_CONFIG_GLOBAL || true
mkdir -p "$HOME"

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
  done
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

test_static_contract
test_transfer_clean_exit
test_transfer_error_exit
test_wrong_owner_transfer
test_direct_parent_acquisition

if [ "$failures" -gt 0 ]; then
  printf 'close-session lock protocol tests: %d failure(s)\n' "$failures" >&2
  exit 1
fi
printf 'close-session lock protocol tests: all passed\n'
