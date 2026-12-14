#!/usr/bin/env bash
# skills/close-session/scripts/integrate.sh: gate failure, conflict, a push rejected because another session
# pushed first (<main> must not move before the push succeeds; the retry gates a new SHA), and sync-main
# leaving a busy <main> alone.
set -euo pipefail
export CLOSE_SESSION_REMOTE_AUTHORIZED=1
repo=$(cd "$(dirname "$0")/.." && pwd)
sh="$repo/skills/close-session/scripts/integrate.sh"
t=$(mktemp -d)
t=$(cd "$t" && pwd -P)
trap 'rm -rf "$t"' EXIT
export HOME=$t/home GIT_CONFIG_GLOBAL=$t/gitconfig
mkdir -p "$HOME"
git config --global user.email test@example.com
git config --global user.name Test
git config --global init.defaultBranch main
fail=0
check() { [ "$1" = "$2" ] || { echo "FAIL $3: got '$1', want '$2'"; fail=1; }; }
commit() { printf '%s\n' "$3" >"$1/$2"; git -C "$1" add "$2"; git -C "$1" commit -qm "$3"; }

git init -q --bare "$t/origin.git"
git init -q "$t/main"
git -C "$t/main" remote add origin "$t/origin.git"
commit "$t/main" f.txt base
git -C "$t/main" push -qu origin main
base=$(git -C "$t/main" rev-parse HEAD)
git -C "$t/main" worktree add -qb feat "$t/wt"
commit "$t/wt" g.txt feat
feat=$(git -C "$t/wt" rev-parse HEAD)

# Failing gate: exit 4, nothing printed on stdout, nothing moved.
rc=0; out=$("$sh" prepare "$t/wt" main false 2>/dev/null) || rc=$?
check "$rc" 4 "prepare failing gate exit"
check "$out" "" "prepare failing gate stdout"
check "$(git -C "$t/main" rev-parse HEAD)" "$base" "main after failing gate"

# Dirty worktree: exit 2.
printf 'x\n' >"$t/wt/untracked.txt"
rc=0; "$sh" prepare "$t/wt" main true >/dev/null 2>&1 || rc=$?
check "$rc" 2 "prepare dirty exit"
rm "$t/wt/untracked.txt"

# Passing gate: the tested SHA is the worktree HEAD.
check "$("$sh" prepare "$t/wt" main true 2>/dev/null)" "$feat" "prepare tested sha"

# Gate output never pollutes the tested SHA; a gate that dirties the worktree did not pass.
check "$("$sh" prepare "$t/wt" main 'echo gate stdout' 2>/dev/null)" "$feat" "noisy gate tested sha"
rc=0; out=$("$sh" prepare "$t/wt" main 'printf x > generated.txt' 2>/dev/null) || rc=$?
check "$rc" 4 "mutating gate exit"
check "$out" "" "mutating gate stdout"
rm "$t/wt/generated.txt"

# Another session pushes first: the push of the tested SHA is rejected and <main> stays where it was.
git clone -q -b main "$t/origin.git" "$t/other"
commit "$t/other" h.txt other
git -C "$t/other" push -q origin main
if git -C "$t/wt" push -q origin "$feat:refs/heads/main" 2>/dev/null; then
  echo "FAIL fixture: push of a stale tested sha succeeded"; fail=1
fi
check "$(git -C "$t/main" rev-parse HEAD)" "$base" "main after rejected push"

# The retry merges origin, gates the merge commit and pushes that one.
tested=$("$sh" prepare "$t/wt" main 'test -f h.txt' 2>/dev/null)
[ "$tested" != "$feat" ] || { echo "FAIL retry: tested sha did not change after merging origin"; fail=1; }
git -C "$t/wt" push -q origin "$tested:refs/heads/main"

# A busy <main> is left alone.
printf 'wip\n' >"$t/main/wip.txt"
rc=0; out=$("$sh" sync-main "$t/main" main) || rc=$?
check "$rc" 1 "sync-main dirty exit"
case $out in "untouched: $t/main (busy/dirty"*) ;; *) echo "FAIL sync-main dirty stdout: $out"; fail=1 ;; esac
check "$(git -C "$t/main" rev-parse HEAD)" "$base" "main after dirty sync"
rm "$t/main/wip.txt"

# A clean <main> on another branch is left alone too.
git -C "$t/main" checkout -qb other-main
rc=0; out=$("$sh" sync-main "$t/main" main) || rc=$?
check "$rc" 1 "sync-main non-default exit"
check "$out" "untouched: $t/main (not on main)" "sync-main non-default stdout"
git -C "$t/main" checkout -q main

# An idle <main> fast-forwards to the pushed SHA.
check "$("$sh" sync-main "$t/main" main)" "synced: $t/main at $tested" "sync-main idle"

# Conflict: exit 3 and the merge is aborted.
commit "$t/other" f.txt theirs
git -C "$t/other" pull -q --no-rebase --no-edit origin main
git -C "$t/other" push -q origin main
commit "$t/wt" f.txt ours
rc=0; "$sh" prepare "$t/wt" main true >/dev/null 2>&1 || rc=$?
check "$rc" 3 "prepare conflict exit"
git -C "$t/wt" rev-parse -q --verify MERGE_HEAD >/dev/null && { echo "FAIL conflict: merge left in progress"; fail=1; }

[ "$fail" = 0 ] && echo "close-session-integrate: ok"
exit "$fail"
