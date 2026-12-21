#!/usr/bin/env bash
# Static + executable tests for close-session's remote authorization gate (T10).
# Offline: temp git repo, logging `git` wrapper and stubbed `deploy`.
# Asserts zero fetch/ls-remote/push/deploy calls without CLOSE_SESSION_REMOTE_AUTHORIZED=1,
# and the guarded authorized order prepare -> literal push -> sync-main -> deploy.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd "$here/.." && pwd)
script="$repo_root/skills/close-session/scripts/integrate.sh"
skill="$repo_root/skills/close-session/SKILL.md"
safety="$repo_root/skills/close-session/references/git-safety.md"
root=$(mktemp -d "${TMPDIR:-/tmp}/close-session-remote-auth.XXXXXX")
root=$(cd "$root" && pwd -P)
trap 'rm -rf "$root"' EXIT

failures=0
fail() { printf 'FAIL: %s\n' "$*" >&2; failures=$((failures + 1)); }
check() { [ "$1" = "$2" ] || fail "$3: got '$1', want '$2'"; }

export HOME="$root/home" GIT_CONFIG_GLOBAL="$root/gitconfig"
mkdir -p "$HOME"
git config --global user.email test@example.com
git config --global user.name Test
git config --global init.defaultBranch main

# --- a) static contract ------------------------------------------------------
test_static_contract() {
  local f base before push_line sync_after d1 d2 d3
  before=$failures
  for f in "$skill" "$safety"; do
    base=$(basename "$f")
    grep -qi 'remote authorization' "$f" || fail "static: $base lacks Remote authorization gate"
    grep -Fq 'before the first remote operation' "$f" || \
      fail "static: $base lacks authorization-before-first-remote-operation requirement"
    for op in fetch ls-remote push deploy; do
      grep -Fq "$op" "$f" || fail "static: $base does not name remote operation '$op'"
    done
    grep -Fq 'does not authorize any remote operation' "$f" || \
      fail "static: $base treats invocation as blanket remote authorization"
    if grep -Eq 'Invoking (it|the skill)[^.]*authorizes[^.]*(push|deploy|remote)' "$f"; then
      fail "static: $base still claims invocation authorizes remote operations"
    fi
    grep -Fq '`CLOSE_SESSION_REMOTE=1` in' "$f" || fail "static: $base lacks the standing authorization preference"
    grep -Fq 'A repo file never grants it' "$f" || fail "static: $base lets a repo file grant remote authorization"
    grep -Fq 'Pending: remote operations not authorized' "$f" || \
      fail "static: $base lacks unauthorized Pending report"
    grep -Fq 'CLOSE_SESSION_REMOTE_AUTHORIZED=1' "$f" || \
      fail "static: $base does not document CLOSE_SESSION_REMOTE_AUTHORIZED=1"
    grep -Fq 'git push origin <tested-sha>:refs/heads/<default>' "$f" || \
      fail "static: $base lost literal guarded push"
    push_line=$(grep -nF 'git push origin <tested-sha>:refs/heads/<default>' "$f" | head -1 | cut -d: -f1 || true)
    sync_after=$(awk -v n="${push_line:-0}" -v p='git push origin <tested-sha>:refs/heads/<default>' '
      NR < n { next }
      NR == n {
        i = index($0, p)
        if (i > 0 && substr($0, i + length(p)) ~ /integrate\.sh sync-main/) { print "yes"; exit }
        next
      }
      /integrate\.sh sync-main/ { print "yes"; exit }
    ' "$f")
    if [ -z "${push_line:-}" ] || [ "$sync_after" != "yes" ]; then
      fail "static: $base lost push-before-sync-main order"
    fi
    grep -q 'after.*push exit' "$f" || fail "static: $base lacks push-before-sync-main prose"
  done
  grep -B1 -F 'git worktree remove <worktree path>' "$safety" | grep -Fq 'ignored-safe.sh' || \
    fail "static: parent handoff removes the worktree without checking ignored files"
  grep -Fq 'while `<main>` is at `<tested-sha>` and clean' "$skill" || \
    fail "static: SKILL.md lost clean <main> at <tested-sha> before deploy"
  d1=$(grep -nF 'test "$(git rev-parse HEAD)" = <tested-sha>' "$safety" | head -1 | cut -d: -f1 || true)
  d2=$(grep -nF 'test -z "$(git status --porcelain)"' "$safety" | head -1 | cut -d: -f1 || true)
  d3=$(grep -nF '<Deploy command>' "$safety" | head -1 | cut -d: -f1 || true)
  if [ -z "$d1" ] || [ -z "$d2" ] || [ -z "$d3" ] || [ "$d1" -ge "$d2" ] || [ "$d2" -ge "$d3" ]; then
    fail "static: git-safety.md lost clean <main> at <tested-sha> check before deploy"
  fi
  if [ "$failures" -eq "$before" ]; then printf 'ok: static remote authorization contract\n'; fi
}

test_static_contract

# --- logging git + deploy stubs ---------------------------------------------
real_git=$(command -v git)
stub="$root/bin"
log="$root/remote.log"
mkdir -p "$stub"
: >"$log"
export REAL_GIT="$real_git" REMOTE_LOG="$log"

cat >"$stub/git" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
real_git=${REAL_GIT:?}
log=${REMOTE_LOG:?}
args=("$@")
sub=""
i=0
while [ "$i" -lt "${#args[@]}" ]; do
  a=${args[$i]}
  case $a in
    -C|-c|--git-dir|--work-tree|--namespace|--exec-path|--config-env)
      i=$((i + 2)); continue ;;
    -*) i=$((i + 1)); continue ;;
    *) sub=$a; break ;;
  esac
done
case $sub in
  fetch|ls-remote|push) printf '%s\t%s\n' "$sub" "${args[*]}" >>"$log" ;;
esac
exec "$real_git" "$@"
EOF

cat >"$stub/deploy" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'deploy\t%s\n' "$*" >>"${REMOTE_LOG:?}"
EOF
chmod +x "$stub/git" "$stub/deploy"

remote_count() {
  awk -F '\t' '$1 ~ /^(fetch|ls-remote|push|deploy)$/ {n++} END {print n+0}' "$log"
}

guarded_deploy() {
  local tested=$1
  if [ "$(git -C "$root/main" rev-parse HEAD)" = "$tested" ] && \
     [ -z "$(git -C "$root/main" status --porcelain)" ]; then
    PATH="$stub:$PATH" deploy >/dev/null 2>&1
    return 0
  fi
  return 1
}

# --- fixture ----------------------------------------------------------------
git init -q --bare "$root/origin.git"
git init -q "$root/main"
git -C "$root/main" remote add origin "$root/origin.git"
printf 'base\n' >"$root/main/f.txt"
git -C "$root/main" add f.txt
git -C "$root/main" commit -qm base
git -C "$root/main" push -qu origin main
base=$(git -C "$root/main" rev-parse HEAD)
git -C "$root/main" worktree add -qb feat "$root/wt"
printf 'feat\n' >"$root/wt/g.txt"
git -C "$root/wt" add g.txt
git -C "$root/wt" commit -qm feat
feat=$(git -C "$root/wt" rev-parse HEAD)

# --- b) unauthorized prepare/sync-main: exit 5 and zero remote calls --------
run_unauth() {
  local envmode=$1 cmd=$2 rc=0 out before after
  before=$(remote_count)
  case "$envmode:$cmd" in
    unset:prepare)
      out=$(unset CLOSE_SESSION_REMOTE_AUTHORIZED; PATH="$stub:$PATH" "$script" prepare "$root/wt" main true 2>&1) || rc=$? ;;
    zero:prepare)
      out=$(CLOSE_SESSION_REMOTE_AUTHORIZED=0 PATH="$stub:$PATH" "$script" prepare "$root/wt" main true 2>&1) || rc=$? ;;
    unset:sync-main)
      out=$(unset CLOSE_SESSION_REMOTE_AUTHORIZED; PATH="$stub:$PATH" "$script" sync-main "$root/main" main 2>&1) || rc=$? ;;
    zero:sync-main)
      out=$(CLOSE_SESSION_REMOTE_AUTHORIZED=0 PATH="$stub:$PATH" "$script" sync-main "$root/main" main 2>&1) || rc=$? ;;
  esac
  if [ "$rc" -eq 0 ]; then fail "unauthorized $cmd ($envmode): exited 0"; fi
  if [ "$rc" -ne 5 ]; then fail "unauthorized $cmd ($envmode): exit $rc, want 5"; fi
  case "$out" in
    *[Aa]uthoriz*) ;;
    *) fail "unauthorized $cmd ($envmode): output lacks authorization message: $out" ;;
  esac
  after=$(remote_count)
  if [ "$after" -ne "$before" ]; then
    fail "unauthorized $cmd ($envmode): logged a remote call ($before -> $after)"
  fi
  if [ "$after" -ne 0 ]; then
    fail "unauthorized $cmd ($envmode): expected zero remote calls, got $after"
  fi
  check "$(git -C "$root/main" rev-parse HEAD)" "$base" "unauthorized $cmd ($envmode): main moved"
  check "$(git -C "$root/wt" rev-parse HEAD)" "$feat" "unauthorized $cmd ($envmode): worktree moved"
}

for envmode in unset zero; do
  for cmd in prepare sync-main; do
    run_unauth "$envmode" "$cmd"
  done
done

# --- c) authorized guarded sequence -----------------------------------------
test_authorized_sequence() {
  local tested out kinds push_args deploys
  : >"$log"
  tested=$(CLOSE_SESSION_REMOTE_AUTHORIZED=1 PATH="$stub:$PATH" "$script" prepare "$root/wt" main true 2>/dev/null) || {
    fail "authorized prepare failed"; return
  }
  check "$tested" "$feat" "authorized prepare tested sha"
  ( cd "$root/wt" && PATH="$stub:$PATH" git push origin "$tested:refs/heads/main" >/dev/null 2>&1 ) || {
    fail "authorized literal push failed"
  }
  out=$(CLOSE_SESSION_REMOTE_AUTHORIZED=1 PATH="$stub:$PATH" "$script" sync-main "$root/main" main) || {
    fail "authorized sync-main failed"; return
  }
  check "$out" "synced: $root/main at $tested" "authorized sync-main output"

  guarded_deploy "$tested" || fail "deploy did not run on clean main at tested sha"
  kinds=$(awk -F '\t' '{print $1}' "$log" | paste -sd' ' -)
  check "$kinds" "fetch push fetch deploy" "authorized remote call order"
  push_args=$(awk -F '\t' '$1 == "push" {print $2}' "$log")
  check "$push_args" "push origin $tested:refs/heads/main" "literal tested-sha push"
  deploys=$(awk -F '\t' '$1 == "deploy" {n++} END {print n+0}' "$log")
  check "$deploys" "1" "deploy count before skipped checks"

  printf 'wip\n' >"$root/main/wip.txt"
  if guarded_deploy "$tested"; then fail "deploy ran with dirty main"; fi
  rm "$root/main/wip.txt"

  printf 'extra\n' >"$root/main/x.txt"
  git -C "$root/main" add x.txt
  git -C "$root/main" commit -qm extra
  if guarded_deploy "$tested"; then fail "deploy ran when main HEAD was not tested sha"; fi
  deploys=$(awk -F '\t' '$1 == "deploy" {n++} END {print n+0}' "$log")
  check "$deploys" "1" "deploy count after skipped cases"
}

test_authorized_sequence

if [ "$failures" -gt 0 ]; then
  printf 'close-session remote auth tests: %d failure(s)\n' "$failures" >&2
  exit 1
fi
printf 'close-session remote auth tests: all passed\n'
