#!/usr/bin/env bash
# skills/close-session/scripts/finish.sh and commit.sh: a session ends integrated although the main checkout is
# busy, origin moves or a hook complains, and nothing that exists only once is ever removed.
set -euo pipefail
export CLOSE_SESSION_REMOTE_AUTHORIZED=1 REPO_LOCK_POLL_S=0.05
repo=$(cd "$(dirname "$0")/.." && pwd)
finish="$repo/skills/close-session/scripts/finish.sh" commit_sh="$repo/skills/close-session/scripts/commit.sh"
t=$(mktemp -d); t=$(cd "$t" && pwd -P)
trap 'rm -rf "$t"' EXIT
export HOME=$t/home GIT_CONFIG_GLOBAL=$t/gitconfig
mkdir -p "$HOME"
git config --global user.email test@example.com
git config --global user.name Test
git config --global init.defaultBranch main
fail=0
check() { [ "$1" = "$2" ] || { echo "FAIL $3: got '$1', want '$2'"; fail=1; }; }
has() { case $1 in *"$2"*) ;; *) echo "FAIL $3: '$2' not in: $1"; fail=1 ;; esac; }
commit() { printf '%s\n' "$3" >"$1/$2"; git -C "$1" add "$2"; git -C "$1" commit -qm "$3"; }
origin_sha() { git -C "$r/origin.git" rev-parse main; }
fixture() { # <name>: sets r, with origin, main, a second clone and a worktree wt on feat with one commit
  r=$t/$1; mkdir "$r"
  git init -q --bare "$r/origin.git"; git init -q "$r/main"
  git -C "$r/main" remote add origin "$r/origin.git"
  printf '.env\n__pycache__\nlink\n' >"$r/main/.gitignore"; git -C "$r/main" add .gitignore
  commit "$r/main" f.txt base; git -C "$r/main" push -qu origin main
  git clone -q "$r/origin.git" "$r/other"
  git -C "$r/main" worktree add -qb feat "$r/wt"; commit "$r/wt" g.txt feat
}
run() { rc=0; out=$("$finish" "$@" 2>"$r/err") || rc=$?; }
gone() { [ ! -e "$r/wt" ] && ! git -C "$r/main" show-ref -q refs/heads/feat && echo yes || echo no; }

# 1. Busy main (unrelated work): everything is integrated, updated, deployed-waiting and removed.
fixture busy; printf 'wip\n' >"$r/main/wip.txt"; printf 'edit\n' >>"$r/main/f.txt"
c=$r/wt/.complexipy_cache; mkdir -p "$r/wt/__pycache__" "$c/v" "$r/wt/scratch/deep"; printf '*\n' >"$c/.gitignore"; printf 'k\n' >"$c/v/x"
printf 'scratch\n' >>"$(git -C "$r/wt" rev-parse --path-format=absolute --git-path info/exclude)"
printf 'k\n' | tee "$r/wt/.env" >"$r/main/.env"; ln -s "$r" "$r/wt/link"
sha=$(git -C "$r/wt" rev-parse HEAD)
run --gate 'test -f g.txt' --deploy 'touch deployed' "$r/wt"
check "$rc" 1 "busy: exit"; check "$(origin_sha)" "$sha" "busy: pushed"
has "$out" "synced: $r/main" "busy: main updated"; has "$out" "deploy waiting" "busy: deploy waits"
check "$(gone)" yes "busy: worktree and branch removed"
check "$(cat "$r/main/wip.txt"):$(tail -1 "$r/main/f.txt")" "wip:edit" "busy: others' work intact"
check "$(ls "$(git -C "$r/main" rev-parse --git-common-dir 2>/dev/null | sed "s#^.git#$r/main/.git#")" | grep -c close-session.lock)" 0 "busy: lock released"

# 2. Clean main: deploy runs once, from main, exit 0. A second run on the same main has nothing to do.
fixture clean
run --gate true --deploy 'pwd >>"$HOME/deploys"' "$r/wt"
check "$rc:$(cat "$HOME/deploys")" "0:$r/main" "clean: deployed from main"
run --deploy 'pwd >>"$HOME/deploys"' "$r/main"; check "$rc:$(wc -l <"$HOME/deploys" | tr -d ' ')" 0:1 "clean: a rerun does not deploy again"
run --deploy 'echo x >>"$HOME/bad"; false' "$r/main"; run --deploy 'echo x >>"$HOME/bad"; false' "$r/main"
check "$rc:$(wc -l <"$HOME/bad" | tr -d ' ')" 1:1 "clean: a failed deploy is not repeated"
run "$r/main"; check "$rc" 0 "clean: rerun"; has "$out" "nothing new" "clean: rerun pushes nothing"

# 3. main lags (overlapping work in progress): still pushed, and the branch goes although main lacks it.
fixture lag; commit "$r/wt" f.txt mine; printf 'theirs\n' >"$r/main/f.txt"
run --gate true "$r/wt"
check "$rc" 1 "lag: exit"; has "$out" "untouched: $r/main (fast-forward refused" "lag: main left alone"
check "$(gone):$(cat "$r/main/f.txt")" yes:theirs "lag: cleaned, work kept"

# 4. origin moves while the gate runs: merged, tested again and pushed.
fixture race
run --gate 'test -e ../moved || { touch ../moved; echo o >../other/o.txt; git -C ../other add o.txt; git -C ../other commit -qm o; git -C ../other push -q origin main; }' "$r/wt"
check "$rc:$(gone)" 0:yes "race: done"; check "$(git -C "$r/origin.git" show main:o.txt)" o "race: their commit kept"

# 5. The pre-push hook is the gate: runs once per push; a refusal is not mistaken for a race.
fixture hook; hook=$r/main/.git/hooks/pre-push
printf '#!/bin/sh\necho run >>"%s/hooks"\nexit 1\n' "$r" >"$hook"; chmod +x "$hook"; before=$(origin_sha)
run "$r/wt"
check "$rc:$(wc -l <"$r/hooks" | tr -d ' '):$(origin_sha)" "4:1:$before" "hook: refused once"
marker=$(git -C "$r/wt" rev-parse --path-format=absolute --git-dir)/close-session-parked
check "$([ -s "$marker" ] && echo yes)" yes "hook: reason recorded"
printf '#!/bin/sh\necho run >>"%s/hooks"\n' "$r" >"$hook"
run "$r/wt"; check "$rc:$(wc -l <"$r/hooks" | tr -d ' '):$(gone)" 0:2:yes "hook: passes"

# 6. Work that exists only in the worktree keeps it: an own .env, an uncommitted file.
fixture precious; printf 'secret\n' >"$r/wt/.env"
run --gate true "$r/wt"; check "$rc:$(cat "$r/wt/.env")" 1:secret "precious: kept"; has "$out" "ignored files only it has: .env" "precious: says why"
rm "$r/wt/.env"; printf 'x\n' >"$r/wt/new.txt"
run --gate true "$r/wt"; check "$rc:$(cat "$r/wt/new.txt")" 2:x "uncommitted: refused"
rm "$r/wt/new.txt"; run --gate true "$r/wt"; check "$rc:$(gone)" 0:yes "precious: rerun finishes"

# A commit made after the push (here by the deploy command) is not in origin: worktree and branch stay.
fixture after; run --gate true --deploy "git -C '$r/wt' commit -q --allow-empty -m late" "$r/wt"
check "$rc:$(gone)" 1:no "late commit: kept"; has "$out" "new commits after the push" "late commit: says why"

# A failed gate after merging origin: the rerun with the same reviewed SHA goes on; a real change on top does not.
fixture rerun; commit "$r/other" o.txt o; git -C "$r/other" push -q origin main; sha=$(git -C "$r/wt" rev-parse HEAD)
run --sha "$sha" --gate false "$r/wt"; check "$rc" 4 "rerun: gate fails"
commit "$r/wt" new.txt new; run --sha "$sha" --gate true "$r/wt"; check "$rc" 2 "rerun: unreviewed commit refused"
git -C "$r/wt" reset -q --hard HEAD^; run --sha "$sha" --gate true "$r/wt"; check "$rc:$(gone)" 0:yes "rerun: finishes"

# Work in main, a gate failure and a rerun: main itself never gets a merge of ours, nor publishes a commit that lands
# there meanwhile.
fixture mainrerun; commit "$r/main" mine.txt mine; commit "$r/other" o.txt o; git -C "$r/other" push -q origin main
run --gate false "$r/main"; check "$rc:$(git -C "$r/main" log -1 --format=%s)" 4:mine "main rerun: main untouched"
run --gate "echo t >'$r/main/t.txt'; git -C '$r/main' add t.txt; git -C '$r/main' commit -qm theirs" "$r/main"
check "$(git -C "$r/origin.git" ls-tree --name-only main | tr '\n' ' ')" ".gitignore f.txt mine.txt o.txt " "main rerun: their new commit stays out"

# Two sessions closing the same repo at once: both end integrated.
fixture both; git -C "$r/main" worktree add -qb feat2 "$r/wt2"; commit "$r/wt2" h.txt feat2
"$finish" --gate 'sleep 0.3' "$r/wt2" >"$r/out2" 2>&1 & other=$!
run --gate 'sleep 0.3' "$r/wt"; wait "$other" || { echo "FAIL both: second session"; cat "$r/out2"; fail=1; }
check "$rc:$(gone):$(git -C "$r/origin.git" ls-tree --name-only main | tr '\n' ' ')" "0:yes:.gitignore f.txt g.txt h.txt " "both: integrated"

# 7. Conflict: nothing pushed, no merge left behind.
fixture conflict; commit "$r/wt" f.txt ours; commit "$r/other" f.txt theirs; git -C "$r/other" push -q origin main; before=$(origin_sha)
run --gate true "$r/wt"; check "$rc:$(origin_sha):$(git -C "$r/wt" status --porcelain)" "3:$before:" "conflict"
has "$(cat "$r/err")" "f.txt" "conflict: names the file"

# 8. Work committed in the main checkout, busy with someone else's edits and a later commit: only the reviewed SHA.
fixture direct; commit "$r/main" mine.txt mine; sha=$(git -C "$r/main" rev-parse HEAD)
commit "$r/main" later.txt later; printf 'broken\n' >"$r/main/f.txt"
commit "$r/other" o.txt o; git -C "$r/other" push -q origin main
run --sha "$sha" --gate 'test "$(cat f.txt)" = base && test ! -e later.txt' "$r/main"
check "$rc" 1 "direct: exit"; has "$out" "diverged from" "direct: says what is left"
check "$(git -C "$r/origin.git" merge-base --is-ancestor "$sha" main && echo in)" in "direct: pushed"
check "$(git -C "$r/origin.git" ls-tree --name-only main | grep -c later || true)" 0 "direct: later commit stays out"
check "$(cat "$r/main/f.txt"):$(git -C "$r/main" worktree list | wc -l | tr -d ' ')" broken:2 "direct: snapshot gone, work intact"

# 9. Feature branch checked out in the main checkout: back on main, branch gone.
fixture inmain; git -C "$r/main" switch -qc topic; commit "$r/main" t.txt topic
run --gate true "$r/main"
check "$rc:$(git -C "$r/main" branch --show-current):$(cat "$r/main/t.txt")" 0:main:topic "branch in main"
check "$(git -C "$r/main" branch --list topic)" "" "branch in main: removed"

# Both main and master in origin and no origin/HEAD: ask, never guess.
fixture names; git -C "$r/main" push -q origin main:master; git -C "$r/main" remote set-head origin -d 2>/dev/null || true
run --gate true "$r/wt"; check "$rc" 2 "two default names: refused"; run --gate true --default main "$r/wt"; check "$rc:$(gone)" 0:yes "two default names: --default"

# 10. Not authorized, and a lock held by a live session: nothing is pushed.
fixture auth; before=$(origin_sha); CLOSE_SESSION_REMOTE_AUTHORIZED=0 run --gate true "$r/wt"
check "$rc:$(origin_sha)" "5:$before" "not authorized"

# commit.sh: only the named files, with the scanned bytes; others' staged work stays staged.
fixture commit; cd "$r/main"
printf 'theirs\n' >theirs.txt; git add theirs.txt
printf 'mine\n' >'[id].txt'; mkdir d; printf 'z\n' >d/z.txt; git rm -q --cached f.txt; rm f.txt
"$commit_sh" "$r/main" 'feat: mine' '[id].txt' d f.txt >/dev/null
check "$(git show --name-status --format= HEAD | LC_ALL=C sort | tr '\t\n' '  ')" "A [id].txt A d/z.txt D f.txt " "commit: files"
check "$(git status --porcelain)" "A  theirs.txt" "commit: others' staged file"
key=ghp_$(printf '%s' R7tQ2mZx9 Lk4WvB8n Y3sHc6Pd J1fGa5Ue0 Tz); head=$(git rev-parse HEAD)
bin=$r/bin; mkdir "$bin"; for c in bash git awk grep mktemp cp mkdir rm sleep cat; do ln -s "$(command -v $c)" "$bin/$c"; done
for path in "$PATH" "$bin"; do # with gitleaks when installed, and with the fallback patterns
  printf '++ token %s\n' "$key" >leak.txt; rc=0
  err=$(PATH=$path "$commit_sh" "$r/main" 'feat: leak' leak.txt 2>&1) || rc=$?
  check "$rc:$(git rev-parse HEAD)" "3:$head" "commit: secret refused"
  has "$err" leak.txt "commit: names the file"
  case $err in *"$key"*) echo "FAIL commit: printed the secret"; fail=1 ;; esac
done
check "$(git status --porcelain)" "$(printf 'A  theirs.txt\n?? leak.txt')" "commit: index untouched after a refusal"

# From a subdirectory the scan sees the same file, and a commit that lands during the scan is not reverted.
mkdir -p d; printf 'token %s\n' "$key" >d/leak.txt; rc=0
"$commit_sh" "$r/main/d" 'feat: leak' leak.txt >/dev/null 2>&1 || rc=$?; check "$rc:$(git rev-parse HEAD)" "3:$head" "commit: secret in a subdirectory"
git worktree add -q --detach "$r/race"; cd "$r/race"; mkdir "$r/slow"; echo 1 >b.txt; git add b.txt; git commit -qm b
printf '#!/bin/sh\n[ -e "%s/once" ] || { : >"%s/once"; echo 2 >b.txt; GIT_INDEX_FILE="%s" git commit -qam theirs; }\n' "$r" "$r" "$(git rev-parse --git-path index)" >"$r/slow/gitleaks"
chmod +x "$r/slow/gitleaks"; echo m >m.txt; PATH=$r/slow:$PATH "$commit_sh" "$r/race" 'feat: m' m.txt >/dev/null
check "$(git log --format=%s -2 | tr '\n' ' '):$(git show HEAD:b.txt)" "feat: m theirs :2" "commit: race"

[ "$fail" = 0 ] && echo "close-session-finish: ok"
exit "$fail"
