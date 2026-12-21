#!/usr/bin/env bash
# Verify the worktree classes reported by skills/close-session/scripts/cleanup-worktree.sh and what --apply may remove:
#   sole-copy  branch with 0 commits over the default branch but uncommitted/untracked work: the only copy
#              of that work. Never removed; reported instead of plain dirty.
#   parked     close-session-parked marker in the worktree's git dir: reported with its reason and
#              never removed, not even when it is clean and integrated. A parked worktree that also holds
#              the only copy of its work reports both facts on one line, `sole-copy: <path> (branch: <b>)
#              parked: <reason>`: the reason must not hide the loss risk.
#   skipped    a worktree under <git-common-dir>/gentle-ai/ is gentle-ai's own (RDD review
#              candidate-views): neither listed nor removed.
# Unchanged guarantees: active (live process cwd), dirty, unmerged, ready-to-remove; --apply removes
# only ready-to-remove and never touches the main checkout. The script never passes -f or branch -D.
#
# Three behaviours the authority rules depend on are also pinned here:
#   ignored    `git status --porcelain` hides ignored files and `git worktree remove` deletes them, so a
#              worktree with a non-regenerable ignored file (local.cfg, notes, .env*) is `dirty: <path>
#              (branch: <b>) ignored: <first 3 paths>`, never ready-to-remove, and survives --apply; only
#              regenerable build/cache paths (node_modules, __pycache__, dist, target, ...) stay removable.
#   merges     a worktree whose only unique commit is a merge is unmerged: `git cherry` omits merges, so the
#              merge count has to decide on its own.
#   no default no origin/HEAD and the main checkout on another branch: the default branch cannot be resolved,
#              so the script refuses (exit non-zero, nothing classified or removed) instead of guessing;
#              --default <branch> opts in.
#
# Two documented rules are executed here, not just grepped: the self-removal recipe of
# references/git-safety.md section 7 (an unintegrated worktree survives it) and the stop rule in
# SKILL.md step 3 (every stop before step 5 records the parked marker).
#
# A throwaway repo with a bare origin and one worktree per class; the active one holds a sleeping process
# whose cwd is inside it, as another session would. Never touches the real home or a real repository.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
clean=$repo/skills/close-session/scripts/cleanup-worktree.sh
t=$(mktemp -d); t=$(cd "$t" && pwd -P)
sleep_pid=
trap 'kill "$sleep_pid" 2>/dev/null || true; rm -rf "$t"' EXIT
export HOME=$t/home GIT_CONFIG_GLOBAL=$t/gitconfig
mkdir -p "$HOME"
git config --global user.email t@example.com
git config --global user.name t
git config --global init.defaultBranch main

git init -q --bare "$t/origin.git"
git init -q -b main "$t/main"
git -C "$t/main" remote add origin "$t/origin.git"
printf 'local.cfg\nnode_modules/\n__pycache__/\ndist/\n.env\n*.pyc\n' >"$t/main/.gitignore"
printf 'base\n' >"$t/main/base.txt"
git -C "$t/main" add -A
git -C "$t/main" commit -qm base
git -C "$t/main" push -qu origin main
git -C "$t/main" fetch -q origin
base_sha=$(git -C "$t/main" rev-parse HEAD)
wt() { git -C "$t/main" worktree add -q "$@"; }

active=$t/wt-active dirty=$t/wt-dirty sole=$t/wt-sole parked=$t/wt-parked
parked_clean=$t/wt-parked-clean parked_sole=$t/wt-parked-sole unmerged=$t/wt-unmerged ready=$t/wt-ready
cv=$t/main/.git/gentle-ai/candidate-views/cv1

wt -b feat/active "$active"
# 1 commit over origin/main plus uncommitted work: dirty, not a sole copy.
wt -b feat/dirty "$dirty"
printf 'committed\n' >"$dirty/committed.txt"
git -C "$dirty" add -A
git -C "$dirty" commit -qm "dirty worktree commit"
printf 'edit\n' >>"$dirty/base.txt"
# 0 commits over origin/main, uncommitted and untracked work: the only copy.
wt -b feat/sole "$sole"
printf 'edit\n' >>"$sole/base.txt"
printf 'only copy\n' >"$sole/untracked.txt"
# Parked: the marker lives in the worktree's git dir, one line of date and reason.
wt -b feat/parked "$parked"
printf 'wip\n' >"$parked/wip.txt"
git -C "$parked" add -A
git -C "$parked" commit -qm "parked work"
printf '2026-12-02 gate failed: linter\n' >"$(git -C "$parked" rev-parse --path-format=absolute --git-dir)/close-session-parked"
# Parked but clean and integrated: the marker alone must keep it out of --apply.
wt -b feat/parked-clean "$parked_clean"
printf '2026-12-02 user: continue later\n' >"$(git -C "$parked_clean" rev-parse --path-format=absolute --git-dir)/close-session-parked"
# Parked AND a sole copy: 0 commits over origin/main, the only copy of the work, stopped on purpose. Both
# facts must survive: the class a consumer greps for and the recorded reason.
wt -b feat/parked-sole "$parked_sole"
printf 'only copy\n' >"$parked_sole/only.txt"
printf '2026-12-02 gate failed: parked sole probe\n' >"$(git -C "$parked_sole" rev-parse --path-format=absolute --git-dir)/close-session-parked"
# 1 commit over origin/main, clean: unmerged.
wt -b feat/unmerged "$unmerged"
printf 'u\n' >"$unmerged/wip.txt"
git -C "$unmerged" add -A
git -C "$unmerged" commit -qm "unmerged work"
# Clean, 0 commits over origin/main: ready-to-remove.
wt -b feat/ready "$ready"
# A candidate-views worktree under <git-common-dir>/gentle-ai/, as RDD review creates them.
mkdir -p "$t/main/.git/gentle-ai/candidate-views"
wt --detach "$cv"

( cd "$active" && exec sleep 300 ) &
sleep_pid=$!
for _ in $(seq 1 200); do [ "$(readlink -f "/proc/$sleep_pid/cwd" 2>/dev/null)" = "$active" ] && break; sleep 0.05; done
if [ "$(readlink -f "/proc/$sleep_pid/cwd" 2>/dev/null)" != "$active" ]; then
  echo "FAIL setup: the sleeping process is not inside $active"; exit 1
fi

fail=0
run() { set +e; out=$("$clean" "$t/main" "$@" 2>&1); rc=$?; set -e; }
# shellcheck disable=SC2001  # multiline prefixing is clearer with sed
check() { "$@" || { echo "FAIL: $*"; [ -z "${out-}" ] || sed 's/^/  out: /' <<<"$out"; fail=1; }; }
exact() { # exact <name> <want lines>
  local name=$1 want=$2
  if [ "$(sort <<<"$out")" != "$(sort <<<"$want")" ]; then
    echo "FAIL $name: lines differ (want <, got >)"
    diff <(sort <<<"$want") <(sort <<<"$out") | sed 's/^/  /' || true
    fail=1
  fi
}

want="active: $active (branch: feat/active)
dirty: $dirty (branch: feat/dirty)
sole-copy: $sole (branch: feat/sole)
sole-copy: $parked_sole (branch: feat/parked-sole) parked: 2026-12-02 gate failed: parked sole probe
parked: $parked (2026-12-02 gate failed: linter)
parked: $parked_clean (2026-12-02 user: continue later)
unmerged: $unmerged (1 commits on feat/unmerged not in origin/main)"
want_ready="$want
ready-to-remove: $ready (branch: feat/ready)"
want_removed="$want
removed: $ready (branch: feat/ready)"

# 1. Read-only: every class in its own line, the candidate-views worktree absent.
run
check [ "$rc" = 0 ]
exact "classes" "$want_ready"
if grep -qF "$cv" <<<"$out"; then echo "FAIL classes: listed the gentle-ai candidate-views worktree"; fail=1; fi

# 2. --apply removes only ready-to-remove: every other worktree, the sole copies and the parked ones
#    included, is still reported by its own class and still on disk, with its branch.
sole_before=$(sha256sum "$parked_sole/only.txt")
run --apply
check [ "$rc" = 0 ]
exact "--apply" "$want_removed"
check grep -qF "sole-copy: $parked_sole " <<<"$out" # the class+path a consumer greps for
check grep -qF 'gate failed: parked sole probe' <<<"$out" # and the recorded reason
check [ ! -d "$ready" ]
check [ -d "$active" ]
check [ -d "$dirty" ]
check [ -d "$sole" ]
check [ -d "$parked" ]
check [ -d "$parked_clean" ]
check [ -d "$parked_sole" ]
check [ -d "$unmerged" ]
check [ -d "$cv" ]
check [ "$sole_before" = "$(sha256sum "$parked_sole/only.txt" 2>/dev/null)" ]
for br in feat/active feat/dirty feat/sole feat/parked feat/parked-clean feat/parked-sole feat/unmerged; do
  check test -n "$(git -C "$t/main" rev-parse --verify -q "refs/heads/$br")"
done
# The main checkout is never touched.
check [ "$(git -C "$t/main" rev-parse HEAD)" = "$base_sha" ]
check [ -z "$(git -C "$t/main" status --porcelain)" ]

# 3. A second read-only run: the removed worktree is gone, the others keep their class.
run
exact "after --apply" "$want"
check [ "$rc" = 0 ]

# 4. Never -f, never branch -D.
if grep -qE 'worktree remove +(-f|--force)' "$clean"; then echo "FAIL: the script can force-remove a worktree"; fail=1; fi
if grep -qE 'branch +-D' "$clean"; then echo "FAIL: the script can delete a branch with -D"; fail=1; fi

# 5. Self-removal recipe (references/git-safety.md section 7), executed as documented: only an
#    integrated, clean worktree is removed. `git worktree remove` does not check integration, so the recipe
#    carries that check itself and runs as one fail-fast script.
gs=$repo/skills/close-session/references/git-safety.md
recipe=$(awk '
  /^```bash$/ { on = 1; buf = ""; next }
  on && /^```$/ { on = 0; if (buf ~ /worktree remove <path>/ && buf !~ /--force/) { printf "%s", buf; exit }; next }
  on { buf = buf $0 "\n" }
' "$gs")
fill() { # fill <path> <branch>: the documented recipe with every placeholder filled
  local s=$recipe
  s=${s//<skill dir>/$repo/skills/close-session}
  s=${s//<main>/$t/main}; s=${s//<path>/$1}; s=${s//<branch>/$2}; s=${s//<default>/main}
  printf '%s' "$s"
}
[ -n "$recipe" ] || { echo "FAIL: no self-removal recipe in references/git-safety.md section 7"; fail=1; }
if [ -n "$recipe" ]; then
  # 5a. Clean, one commit `origin/main` does not have: not integrated, so nothing may be removed.
  wt -b feat/s1-unpushed "$t/wt-s1-unpushed" origin/main
  printf 'survives\n' >"$t/wt-s1-unpushed/keep.txt"
  git -C "$t/wt-s1-unpushed" add -A
  git -C "$t/wt-s1-unpushed" commit -qm "unpushed work"
  fill "$t/wt-s1-unpushed" feat/s1-unpushed >"$t/recipe-unpushed.sh"
  set +e; out=$(bash "$t/recipe-unpushed.sh" 2>&1); rc=$?; set -e
  check [ "$rc" != 0 ]
  check [ -d "$t/wt-s1-unpushed" ]
  check [ -f "$t/wt-s1-unpushed/keep.txt" ]
  check [ "$(cat "$t/wt-s1-unpushed/keep.txt" 2>/dev/null)" = survives ]
  check test -n "$(git -C "$t/main" rev-parse --verify -q refs/heads/feat/s1-unpushed)"
  # 5b. Clean and fully in origin/main: the recipe removes the worktree and then its branch.
  wt -b feat/s1-integrated "$t/wt-s1-integrated" origin/main
  fill "$t/wt-s1-integrated" feat/s1-integrated >"$t/recipe-integrated.sh"
  set +e; out=$(bash "$t/recipe-integrated.sh" 2>&1); rc=$?; set -e
  check [ "$rc" = 0 ]
  check [ ! -d "$t/wt-s1-integrated" ]
  check test -z "$(git -C "$t/main" rev-parse --verify -q refs/heads/feat/s1-integrated)"
fi

# 6. The stops in step 3 (failed gate, severe finding, missing review) never reach step 5, so step 3
#    itself must send the session to the parked marker.
step3=$(awk '/^3\. \*\*Verify and review/{ on = 1 } on && /^4\. \*\*Commit/{ exit } on' "$repo/skills/close-session/SKILL.md")
grep -qF 'close-session-parked' <<<"$step3" ||
  { echo "FAIL: SKILL.md step 3 does not record the parked marker before the report"; fail=1; }

# 7. A clean worktree whose only commit of its own is a merge: `git cherry` omits merges, so a bare cherry
#    count calls it integrated and removes it. The merge count decides on its own.
git -C "$t/main" commit -q --allow-empty -m "upstream moved"
git -C "$t/main" push -q origin main
git -C "$t/main" fetch -q origin
wt -b feat/merge-only "$t/wt-merge-only" "$base_sha"
git -C "$t/wt-merge-only" merge -q --no-ff -m "merge upstream" origin/main
check [ "$(git -C "$t/main" cherry origin/main feat/merge-only | grep -c '^+' || true)" = 0 ] # cherry alone sees nothing
run
check [ "$rc" = 0 ]
check grep -qF "unmerged: $t/wt-merge-only " <<<"$out"
run --apply
check [ "$rc" = 0 ]
check [ -d "$t/wt-merge-only" ]
check test -n "$(git -C "$t/main" rev-parse --verify -q refs/heads/feat/merge-only)"

# 8. Ignored files: porcelain hides them and `worktree remove` deletes them, so only a worktree whose
#    ignored paths are all regenerable may be removed.
wt_ignored=$t/wt-ignored wt_ignored_safe=$t/wt-ignored-safe
wt -b feat/ignored "$wt_ignored"
printf 'token=1\n' >"$wt_ignored/local.cfg"
mkdir -p "$wt_ignored/notes"
printf 'secret\n' >"$wt_ignored/notes/.env" # ignored inside an untracked directory: still a file at risk
wt -b feat/ignored-safe "$wt_ignored_safe"
mkdir -p "$wt_ignored_safe/node_modules/pkg" "$wt_ignored_safe/__pycache__" "$wt_ignored_safe/dist" "$wt_ignored_safe/pkg/node_modules"
printf 'x\n' >"$wt_ignored_safe/node_modules/pkg/index.js"
printf 'x\n' >"$wt_ignored_safe/__pycache__/m.pyc"
printf 'x\n' >"$wt_ignored_safe/dist/bundle.js"
printf 'x\n' >"$wt_ignored_safe/pkg/node_modules/dep.js" # a nested regenerable directory stays removable
run
check [ "$rc" = 0 ]
check grep -qF "dirty: $wt_ignored (branch: feat/ignored) ignored: local.cfg notes/.env" <<<"$out"
check grep -qF "ready-to-remove: $wt_ignored_safe " <<<"$out"
if grep -qF "ready-to-remove: $wt_ignored " <<<"$out"; then
  echo "FAIL ignored: a worktree with local.cfg is ready-to-remove"; fail=1
fi
# The self-removal recipe must refuse it too: its status check cannot see ignored files.
fill "$wt_ignored" feat/ignored >"$t/recipe-ignored.sh"
set +e; out=$(bash "$t/recipe-ignored.sh" 2>&1); rc=$?; set -e
check [ "$rc" != 0 ]
check [ -d "$wt_ignored" ]
check [ -f "$wt_ignored/local.cfg" ]
# Regenerable ignored paths do not block either path.
fill "$wt_ignored_safe" feat/ignored-safe >"$t/recipe-safe.sh"
set +e; out=$(bash "$t/recipe-safe.sh" 2>&1); rc=$?; set -e
check [ "$rc" = 0 ]
check [ ! -d "$wt_ignored_safe" ]
run --apply
check [ "$rc" = 0 ]
check [ -d "$wt_ignored" ]
check [ "$(cat "$wt_ignored/local.cfg" 2>/dev/null)" = "token=1" ]
check test -n "$(git -C "$t/main" rev-parse --verify -q refs/heads/feat/ignored)"

# 9. Unresolvable default branch: no origin/HEAD and the main checkout on another branch. Refuse instead of
#    guessing a base branch; --default <branch> opts in.
noref=$t/noref noref_wt=$t/noref-wt
git init -q -b main "$noref"
git -C "$noref" commit -q --allow-empty -m base
git -C "$noref" worktree add -q -b feat/other "$noref_wt"
git -C "$noref" checkout -q -b feature-work
set +e; out=$("$clean" "$noref" --apply 2>"$t/noref.err"); rc=$?; set -e
check [ "$rc" != 0 ]
check [ -z "$out" ]
check grep -qF 'pass --default' "$t/noref.err"
check [ -d "$noref_wt" ]
set +e; out=$("$clean" "$noref" --default main 2>&1); rc=$?; set -e
check [ "$rc" = 0 ]
check grep -qF "ready-to-remove: $noref_wt " <<<"$out"

# 10. A worktree listing whose lines arrive slowly must not abort the script: the first pipeline that
#     resolves the main worktree must read every line before closing the pipe, or the writer dies on
#     SIGPIPE and `set -o pipefail` turns that into exit 141 before anything is classified.
slowbin=$t/slowbin
mkdir -p "$slowbin"
real_git=$(command -v git)
cat >"$slowbin/git" <<EOF
#!/usr/bin/env bash
set -o pipefail
if [ "\${1-}" = "-C" ] && [ "\${3-}" = "worktree" ] && [ "\${4-}" = "list" ] && [ "\${5-}" = "--porcelain" ]; then
  "$real_git" "\$@" | while IFS= read -r line; do printf '%s\n' "\$line"; sleep 0.02; done
  exit \$?
fi
exec "$real_git" "\$@"
EOF
chmod +x "$slowbin/git"
set +e; out=$(PATH="$slowbin:$PATH" "$clean" "$t/main" 2>&1); rc=$?; set -e
check [ "$rc" = 0 ]
check grep -qF "dirty: $dirty (branch: feat/dirty)" <<<"$out"
check grep -qF "dirty: $wt_ignored (branch: feat/ignored) ignored: local.cfg notes/.env" <<<"$out"

# 11. A comparison that fails (git cherry or rev-list) never counts as integrated.
for broken in cherry rev-list; do
  cat >"$slowbin/git" <<EOF
#!/usr/bin/env bash
[ "\${3-}" != "$broken" ] || exit 128
exec "$real_git" "\$@"
EOF
  wt_cmp=$t/wt-cmp-$broken
  wt --detach "$wt_cmp"
  set +e; out=$(PATH="$slowbin:$PATH" "$clean" "$t/main" --apply 2>&1); set -e
  check [ -d "$wt_cmp" ]
  check grep -qF "unmerged: $wt_cmp (could not compare" <<<"$out"
done
# The commit recipe leaves another session's staged file out of the commit.
git init -q "$t/idx"; (
  cd "$t/idx"; git commit -q --allow-empty -m base
  echo theirs >theirs.txt; git add theirs.txt; echo mine >mine.txt; git add mine.txt
  eval "$(grep -F 'git commit -m "<type>' "$repo/skills/close-session/references/git-safety.md" | sed 's/<explicit paths>/mine.txt/')" >/dev/null
)
check [ "$(git -C "$t/idx" show --name-only --format= HEAD)" = mine.txt ]
check [ "$(git -C "$t/idx" diff --cached --name-only)" = theirs.txt ]

[ $fail -eq 0 ] && echo "OK cleanup-worktree: classes, ignores, merges, default resolution, recipe, slow listing"
exit $fail
