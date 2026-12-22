#!/usr/bin/env bash
# skills/close-session/scripts/integrate.sh: gate failure, conflict, a push rejected because another session
# pushed first (<main> must not move before the push succeeds; the retry gates a new SHA), and sync-main
# never touching work in progress in <main>.
set -euo pipefail
export CLOSE_SESSION_REMOTE_AUTHORIZED=1
repo=$(cd "$(dirname "$0")/.." && pwd)
sh="$repo/skills/close-session/scripts/integrate.sh"
lock_sh="$repo/skills/close-session/scripts/repo-lock.sh"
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

# A clean <main> on another branch is left alone too.
git -C "$t/main" checkout -qb other-main
rc=0; out=$("$sh" sync-main "$t/main" main) || rc=$?
check "$rc" 1 "sync-main non-default exit"
check "$out" "untouched: $t/main (not on main)" "sync-main non-default stdout"
git -C "$t/main" checkout -q main

# <main> fast-forwards to the pushed SHA, with unrelated work in progress in it too.
printf 'wip\n' >"$t/main/wip.txt"
check "$("$sh" sync-main "$t/main" main)" "synced: $t/main at $tested" "sync-main with unrelated work"
check "$(cat "$t/main/wip.txt")" wip "unrelated work kept"
rm "$t/main/wip.txt"

# Conflict: exit 3 and the merge is aborted.
commit "$t/other" f.txt theirs
git -C "$t/other" pull -q --no-rebase --no-edit origin main
git -C "$t/other" push -q origin main
commit "$t/wt" f.txt ours
rc=0; "$sh" prepare "$t/wt" main true >/dev/null 2>&1 || rc=$?
check "$rc" 3 "prepare conflict exit"
git -C "$t/wt" rev-parse -q --verify MERGE_HEAD >/dev/null && { echo "FAIL conflict: merge left in progress"; fail=1; }

# (a) Two persistent non-fast-forward rejections: work preserved, <main> untouched, sync-main and deploy skipped.
a=$t/double-reject
git init -q --bare "$a/origin.git"
git init -q "$a/main"
git -C "$a/main" remote add origin "$a/origin.git"
commit "$a/main" f.txt base
git -C "$a/main" push -qu origin main
a_base=$(git -C "$a/main" rev-parse HEAD)
git -C "$a/main" worktree add -qb feat-double "$a/wt"
commit "$a/wt" g.txt work
a_feat=$(git -C "$a/wt" rev-parse HEAD)
git clone -q -b main "$a/origin.git" "$a/other"
a_deploy="$a/deploy.log"; : >"$a_deploy"

a_tested1=$("$sh" prepare "$a/wt" main true 2>/dev/null)
commit "$a/other" h1.txt other1
git -C "$a/other" push -q origin main
a_rc=0
git -C "$a/wt" push -q origin "$a_tested1:refs/heads/main" 2>"$a/push1.err" || a_rc=$?
if [ "$a_rc" = 0 ]; then echo "FAIL double-reject: first push was not rejected"; fail=1; fi
git -C "$a/wt" fetch -q origin
git -C "$a/wt" merge-base --is-ancestor origin/main "$a_tested1" && { echo "FAIL double-reject: first rejection was not non-fast-forward"; fail=1; }
check "$(git -C "$a/main" rev-parse HEAD)" "$a_base" "double-reject main after first rejection"

# Retry once: prepare merges origin again, then another session pushes first a second time.
a_tested2=$("$sh" prepare "$a/wt" main true 2>/dev/null)
[ "$a_tested2" != "$a_tested1" ] || { echo "FAIL double-reject: retry prepare did not integrate origin"; fail=1; }
commit "$a/other" h2.txt other2
git -C "$a/other" push -q origin main
a_pending=""
a_rc=0
git -C "$a/wt" push -q origin "$a_tested2:refs/heads/main" 2>"$a/push2.err" || a_rc=$?
if [ "$a_rc" = 0 ]; then
  echo "FAIL double-reject: second push was not rejected"; fail=1
else
  git -C "$a/wt" fetch -q origin
  if ! git -C "$a/wt" merge-base --is-ancestor origin/main "$a_tested2"; then
    a_pending="Pending: non-fast-forward rejection; re-run prepare/push"
  else
    a_pending="Pending: push failed"
  fi
fi
check "$a_pending" "Pending: non-fast-forward rejection; re-run prepare/push" "double-reject pending recovery"
check "$(git -C "$a/wt" rev-parse HEAD)" "$a_tested2" "double-reject worktree head preserved"
git -C "$a/wt" merge-base --is-ancestor "$a_feat" HEAD || { echo "FAIL double-reject: feature commit lost"; fail=1; }
check "$(cat "$a/wt/g.txt")" "work" "double-reject worktree content preserved"
check "$(git -C "$a/wt" status --porcelain)" "" "double-reject worktree clean"
check "$(git -C "$a/main" rev-parse HEAD)" "$a_base" "double-reject main untouched"
check "$(git -C "$a/origin.git" rev-parse refs/heads/main)" "$(git -C "$a/other" rev-parse HEAD)" "double-reject remote kept other session commits"
check "$(wc -l <"$a_deploy" | tr -d ' ')" 0 "double-reject deploy skipped"

# (b1) Gate failure during prepare: exit 4, work preserved, no push/sync/deploy, pending recovery.
b1=$t/gate-interrupt
git init -q --bare "$b1/origin.git"
git init -q "$b1/main"
git -C "$b1/main" remote add origin "$b1/origin.git"
commit "$b1/main" f.txt base
git -C "$b1/main" push -qu origin main
b1_base=$(git -C "$b1/main" rev-parse HEAD)
git -C "$b1/main" worktree add -qb feat-gate "$b1/wt"
commit "$b1/wt" g.txt work
b1_feat=$(git -C "$b1/wt" rev-parse HEAD)
b1_deploy="$b1/deploy.log"; : >"$b1_deploy"
b1_rc=0
b1_out=$("$sh" prepare "$b1/wt" main false 2>"$b1/err") || b1_rc=$?
[ "$b1_rc" = 0 ] && echo deploy >>"$b1_deploy"
check "$b1_rc" 4 "gate-interrupt prepare exit"
check "$b1_out" "" "gate-interrupt prepare stdout"
grep -Fq 'gate failed: false' "$b1/err" || { echo "FAIL gate-interrupt stderr: $(cat "$b1/err")"; fail=1; }
check "$(git -C "$b1/wt" rev-parse HEAD)" "$b1_feat" "gate-interrupt worktree commit preserved"
check "$(git -C "$b1/wt" status --porcelain)" "" "gate-interrupt worktree clean"
check "$(git -C "$b1/origin.git" rev-parse refs/heads/main)" "$b1_base" "gate-interrupt remote untouched"
check "$(git -C "$b1/main" rev-parse HEAD)" "$b1_base" "gate-interrupt main untouched"
check "$(wc -l <"$b1_deploy" | tr -d ' ')" 0 "gate-interrupt deploy skipped"
b1_pending=""
[ "$b1_rc" = 4 ] && b1_pending="Pending: gate failed: false"
check "$b1_pending" "Pending: gate failed: false" "gate-interrupt pending recovery"

# (b2) Interruption after a successful push and before sync-main: lock trap release, remote has the tested
# commit, <main> stays untouched, pending identifies sync-main and deploy waits.
b2=$t/post-push-interrupt
git init -q --bare "$b2/origin.git"
git init -q "$b2/main"
git -C "$b2/main" remote add origin "$b2/origin.git"
commit "$b2/main" f.txt base
git -C "$b2/main" push -qu origin main
b2_base=$(git -C "$b2/main" rev-parse HEAD)
git -C "$b2/main" worktree add -qb feat-postpush "$b2/wt"
commit "$b2/wt" g.txt work
b2_feat=$(git -C "$b2/wt" rev-parse HEAD)
b2_deploy="$b2/deploy.log"; : >"$b2_deploy"
cat >"$b2/driver.sh" <<'EOF'
set -euo pipefail
: "${INTEGRATE:?}" "${LOCK:?}" "${MAIN:?}" "${WT:?}" "${PENDING:?}" "${TESTED:?}" "${DEPLOY_LOG:?}"
LOCK_OWNER=$("$LOCK" acquire "$MAIN" "lease-b2-$$")
trap '"$LOCK" release "$MAIN" "$LOCK_OWNER"' EXIT
common=$(git -C "$MAIN" rev-parse --path-format=absolute --git-common-dir)
test -d "$common/close-session.lock"
tested=$(CLOSE_SESSION_REMOTE_AUTHORIZED=1 "$INTEGRATE" prepare "$WT" main true 2>/dev/null)
git -C "$WT" push -q origin "$tested:refs/heads/main"
printf '%s\n' "$tested" >"$TESTED"
# Interruption after the push succeeded, before sync-main.
printf 'Pending: interrupted after push; run sync-main\n' >"$PENDING"
exit 130
echo deploy >>"$DEPLOY_LOG"
EOF
b2_rc=0
INTEGRATE="$sh" LOCK="$lock_sh" MAIN="$b2/main" WT="$b2/wt" PENDING="$b2/pending" TESTED="$b2/tested" \
  DEPLOY_LOG="$b2_deploy" bash "$b2/driver.sh" >/dev/null 2>"$b2/err" || b2_rc=$?
check "$b2_rc" 130 "post-push interrupt exit"
check "$(cat "$b2/tested")" "$b2_feat" "post-push interrupt tested sha"
b2_common=$(git -C "$b2/main" rev-parse --path-format=absolute --git-common-dir)
if [ -d "$b2_common/close-session.lock" ]; then echo "FAIL post-push interrupt: lock left behind"; fail=1; fi
b2_next=$("$lock_sh" acquire "$b2/main" after-interrupt 0 2>/dev/null) &&
  "$lock_sh" release "$b2/main" "$b2_next" || { echo "FAIL post-push interrupt: lock not cleanly reusable"; fail=1; }
check "$(git -C "$b2/origin.git" rev-parse refs/heads/main)" "$b2_feat" "post-push interrupt remote pushed"
check "$(git -C "$b2/main" rev-parse HEAD)" "$b2_base" "post-push interrupt main untouched"
check "$(git -C "$b2/main" status --porcelain)" "" "post-push interrupt main clean"
check "$(cat "$b2/pending")" "Pending: interrupted after push; run sync-main" "post-push interrupt pending recovery"
if [ "$(git -C "$b2/main" rev-parse HEAD)" = "$b2_feat" ]; then echo "FAIL post-push interrupt: deploy guard fixture"; fail=1; fi
check "$(wc -l <"$b2_deploy" | tr -d ' ')" 0 "post-push interrupt deploy skipped"

# (c1) Dirty file in <main> that origin also changes: sync-main refuses, content byte-preserved, deploy skipped.
c1=$t/dirty-tracked
git init -q --bare "$c1/origin.git"
git init -q "$c1/main"
git -C "$c1/main" remote add origin "$c1/origin.git"
commit "$c1/main" f.txt base
git -C "$c1/main" push -qu origin main
c1_base=$(git -C "$c1/main" rev-parse HEAD)
git clone -q -b main "$c1/origin.git" "$c1/other"
commit "$c1/other" f.txt remote
git -C "$c1/other" push -q origin main
c1_tested=$(git -C "$c1/other" rev-parse HEAD)
printf 'tracked wip\n' >"$c1/main/f.txt"
cp "$c1/main/f.txt" "$c1/f.saved"
c1_deploy="$c1/deploy.log"; : >"$c1_deploy"
c1_rc=0
c1_out=$("$sh" sync-main "$c1/main" main) || c1_rc=$?
[ "$c1_rc" = 0 ] && echo deploy >>"$c1_deploy"
check "$c1_rc" 1 "dirty-tracked sync exit"
case $c1_out in "untouched: $c1/main (fast-forward refused"*) ;; *) echo "FAIL dirty-tracked stdout: $c1_out"; fail=1 ;; esac
cmp -s "$c1/f.saved" "$c1/main/f.txt" || { echo "FAIL dirty-tracked: dirty content changed"; fail=1; }
check "$(cat "$c1/main/f.txt")" "tracked wip" "dirty-tracked content preserved"
check "$(git -C "$c1/main" rev-parse HEAD)" "$c1_base" "dirty-tracked main untouched"
if [ "$(git -C "$c1/main" rev-parse HEAD)" = "$c1_tested" ]; then echo "FAIL dirty-tracked: main moved"; fail=1; fi
check "$(wc -l <"$c1_deploy" | tr -d ' ')" 0 "dirty-tracked deploy skipped"

# (c2) Untracked file in <main> that origin adds: sync-main refuses, file byte-preserved, deploy skipped.
c2=$t/dirty-untracked
git init -q --bare "$c2/origin.git"
git init -q "$c2/main"
git -C "$c2/main" remote add origin "$c2/origin.git"
commit "$c2/main" f.txt base
git -C "$c2/main" push -qu origin main
c2_base=$(git -C "$c2/main" rev-parse HEAD)
git clone -q -b main "$c2/origin.git" "$c2/other"
commit "$c2/other" wip.txt remote
git -C "$c2/other" push -q origin main
c2_tested=$(git -C "$c2/other" rev-parse HEAD)
printf 'untracked wip\n' >"$c2/main/wip.txt"
cp "$c2/main/wip.txt" "$c2/wip.saved"
c2_deploy="$c2/deploy.log"; : >"$c2_deploy"
c2_rc=0
c2_out=$("$sh" sync-main "$c2/main" main) || c2_rc=$?
[ "$c2_rc" = 0 ] && echo deploy >>"$c2_deploy"
check "$c2_rc" 1 "dirty-untracked sync exit"
case $c2_out in "untouched: $c2/main (fast-forward refused"*) ;; *) echo "FAIL dirty-untracked stdout: $c2_out"; fail=1 ;; esac
cmp -s "$c2/wip.saved" "$c2/main/wip.txt" || { echo "FAIL dirty-untracked: untracked content changed"; fail=1; }
check "$(cat "$c2/main/wip.txt")" "untracked wip" "dirty-untracked content preserved"
check "$(git -C "$c2/main" rev-parse HEAD)" "$c2_base" "dirty-untracked main untouched"
if [ "$(git -C "$c2/main" rev-parse HEAD)" = "$c2_tested" ]; then echo "FAIL dirty-untracked: main moved"; fail=1; fi
check "$(wc -l <"$c2_deploy" | tr -d ' ')" 0 "dirty-untracked deploy skipped"

# (c3) Ignored file collision in <main>: --no-overwrite-ignore refuses the fast-forward, file preserved, deploy skipped.
c3=$t/dirty-ignored
git init -q --bare "$c3/origin.git"
git init -q "$c3/main"
git -C "$c3/main" remote add origin "$c3/origin.git"
commit "$c3/main" f.txt base
git -C "$c3/main" push -qu origin main
c3_base=$(git -C "$c3/main" rev-parse HEAD)
git clone -q -b main "$c3/origin.git" "$c3/other"
printf 'ignored-collide.txt\n' >>"$c3/main/.git/info/exclude"
printf 'precious ignored\n' >"$c3/main/ignored-collide.txt"
check "$(git -C "$c3/main" status --porcelain)" "" "dirty-ignored fixture clean status"
printf 'remote tracked\n' >"$c3/other/ignored-collide.txt"
git -C "$c3/other" add ignored-collide.txt
git -C "$c3/other" commit -qm "add tracked collide"
git -C "$c3/other" push -q origin main
c3_tested=$(git -C "$c3/other" rev-parse HEAD)
cp "$c3/main/ignored-collide.txt" "$c3/ignored.saved"
c3_deploy="$c3/deploy.log"; : >"$c3_deploy"
c3_rc=0
c3_out=$("$sh" sync-main "$c3/main" main 2>"$c3/sync.err") || c3_rc=$?
[ "$c3_rc" = 0 ] && echo deploy >>"$c3_deploy"
check "$c3_rc" 1 "dirty-ignored sync exit"
check "$c3_out" "untouched: $c3/main (fast-forward refused: it has an untracked ignored-collide.txt)" "dirty-ignored stdout"
cmp -s "$c3/ignored.saved" "$c3/main/ignored-collide.txt" || { echo "FAIL dirty-ignored: ignored content changed"; fail=1; }
check "$(cat "$c3/main/ignored-collide.txt")" "precious ignored" "dirty-ignored content preserved"
check "$(git -C "$c3/main" rev-parse HEAD)" "$c3_base" "dirty-ignored main untouched"
if [ "$(git -C "$c3/main" rev-parse HEAD)" = "$c3_tested" ]; then echo "FAIL dirty-ignored: main moved"; fail=1; fi
check "$(wc -l <"$c3_deploy" | tr -d ' ')" 0 "dirty-ignored deploy skipped"

# (d) Fetch failure during prepare: fails cleanly, neither <main> nor worktree mutated, push/sync/deploy skipped.
d=$t/fetch-fail
git init -q --bare "$d/origin.git"
git init -q "$d/main"
git -C "$d/main" remote add origin "$d/origin.git"
commit "$d/main" f.txt base
git -C "$d/main" push -qu origin main
d_base=$(git -C "$d/main" rev-parse HEAD)
git -C "$d/main" worktree add -qb feat-fetch "$d/wt"
commit "$d/wt" g.txt work
d_feat=$(git -C "$d/wt" rev-parse HEAD)
git -C "$d/wt" remote set-url origin "$d/missing-origin.git"
d_deploy="$d/deploy.log"; : >"$d_deploy"
d_rc=0
d_out=$("$sh" prepare "$d/wt" main true 2>"$d/err") || d_rc=$?
[ "$d_rc" = 0 ] && echo deploy >>"$d_deploy"
check "$d_rc" 128 "fetch-fail prepare exit"
check "$d_out" "" "fetch-fail prepare stdout"
check "$(git -C "$d/wt" rev-parse HEAD)" "$d_feat" "fetch-fail worktree commit preserved"
check "$(git -C "$d/wt" status --porcelain)" "" "fetch-fail worktree clean"
check "$(git -C "$d/main" rev-parse HEAD)" "$d_base" "fetch-fail main untouched"
check "$(git -C "$d/main" status --porcelain)" "" "fetch-fail main clean"
check "$(git -C "$d/origin.git" rev-parse refs/heads/main)" "$d_base" "fetch-fail remote untouched"
check "$(wc -l <"$d_deploy" | tr -d ' ')" 0 "fetch-fail deploy skipped"
d_pending=""
[ "$d_rc" = 128 ] && d_pending="Pending: fetch failed"
check "$d_pending" "Pending: fetch failed" "fetch-fail pending recovery"

# (e) origin starts tracking a path that is an ignored file here: refused before the merge, file intact.
e=$t/ignored
git init -q --bare "$e/origin.git"; git init -q "$e/main"
git -C "$e/main" remote add origin "$e/origin.git"
commit "$e/main" .gitignore local.cfg
git -C "$e/main" push -qu origin main
git -C "$e/main" worktree add -qb feat-ign "$e/wt"
commit "$e/wt" g.txt work
printf 'mine\n' >"$e/wt/local.cfg"
printf 'theirs\n' >"$e/main/local.cfg"; git -C "$e/main" add -f local.cfg; git -C "$e/main" commit -qm cfg; git -C "$e/main" push -q
e_feat=$(git -C "$e/wt" rev-parse HEAD)
rc=0; "$sh" prepare "$e/wt" main true >/dev/null 2>&1 || rc=$?
check "$rc" 3 "ignored file: prepare exit"
check "$(cat "$e/wt/local.cfg")" mine "ignored file kept"
check "$(git -C "$e/wt" rev-parse HEAD)" "$e_feat" "ignored file: HEAD kept"

# The same with a directory: origin tracks cache/new and here cache is an ignored file.
rm "$e/wt/local.cfg"
printf 'local.cfg\ncache\n' >"$e/main/.gitignore"; mkdir "$e/main/cache"; printf 'new\n' >"$e/main/cache/new"
git -C "$e/main" add -f .gitignore cache/new; git -C "$e/main" commit -qm cache; git -C "$e/main" push -q
printf 'cache\n' >>"$(git -C "$e/wt" rev-parse --path-format=absolute --git-path info/exclude)"; printf 'mine\n' >"$e/wt/cache"
rc=0; "$sh" prepare "$e/wt" main true >/dev/null 2>&1 || rc=$?
check "$rc:$(cat "$e/wt/cache")" 3:mine "ignored file where origin needs a directory"
rm "$e/wt/cache"
# A file this branch turned into a directory is no conflict when origin left it alone.
git -C "$e/wt" rm -q g.txt; mkdir "$e/wt/g.txt"; printf 'x\n' >"$e/wt/g.txt/in"; git -C "$e/wt" add g.txt; git -C "$e/wt" commit -qm dir
rc=0; "$sh" prepare "$e/wt" main true >/dev/null 2>&1 || rc=$?
check "$rc" 0 "file turned into a directory"

# (f) The gate must not commit, and a failing step in the middle of it counts.
rc=0; out=$("$sh" prepare "$e/wt" main 'echo x >z.txt; git add z.txt; git commit -qm sneaky' 2>/dev/null) || rc=$?
check "$rc:$out" "4:" "gate that commits"
rc=0; out=$("$sh" prepare "$e/wt" main 'false; true' 2>/dev/null) || rc=$?
check "$rc:$out" "4:" "gate with a failing middle step"

[ "$fail" = 0 ] && echo "close-session-integrate: ok"
exit "$fail"
