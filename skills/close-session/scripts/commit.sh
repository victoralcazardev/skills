#!/usr/bin/env bash
# Commit exactly the named paths, after scanning those same bytes for secrets.
#   commit.sh <repo> '<message>' <path>...
# It works on a private copy of the index, so what another session staged is neither scanned nor committed, and
# an edit made after the scan cannot slip in. Paths are relative to <repo>; a deleted path is committed as a
# deletion. A finding names the files, never the match.
# Exit 0 committed. 1 git refused (or nothing changed). 2 usage or a merge in progress. 3 possible secret.
set -euo pipefail
[ $# -ge 3 ] || { echo "usage: commit.sh <repo> '<message>' <path>..." >&2; exit 2; }
repo=$1 msg=$2; shift 2
cd "$repo"
if git rev-parse -q --verify MERGE_HEAD >/dev/null; then
  echo "merge in progress: finish it with git commit --no-edit" >&2; exit 2
fi
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
index=$(git rev-parse --path-format=absolute --git-path index)
top=$(git rev-parse --show-toplevel)
mkdir "$tmp/scan"
head_now() { git rev-parse -q --verify HEAD || true; }
export GIT_INDEX_FILE=$tmp/index
for try in 1 2 3; do # another session can commit during the scan: this index would then revert it, so start over
  base=$(head_now)
  if [ -f "$index" ]; then cp "$index" "$tmp/index"; fi
  if [ -n "$base" ]; then git read-tree --reset "$base"; else git read-tree --empty; fi
  git --literal-pathspecs add -A -- "$@" || exit 1
  hits=""
  while IFS= read -r -d '' f; do # paths from the top, whatever directory <repo> is
    # Added lines only: removing a secret must not block the commit that removes it.
    git -C "$top" --literal-pathspecs diff --cached -U0 --no-color --no-ext-diff --no-textconv --text -- "$f" |
      awk '/^@@/ {on=1} on && sub(/^\+/, "")' >"$tmp/scan/added.txt"
    if command -v gitleaks >/dev/null 2>&1; then
      gitleaks detect --no-git --no-banner --redact -l error -s "$tmp/scan" >/dev/null 2>&1 || hits="$hits $f"
    elif grep -qaE 'sk-[A-Za-z0-9_-]{20,}|ghp_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{20,}|xox[abpr]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----' "$tmp/scan/added.txt"; then
      hits="$hits $f"
    fi
  done < <(git diff --cached -z --name-only --no-renames --no-relative)
  [ -z "$hits" ] || { echo "possible secret, nothing committed:$hits" >&2; exit 3; }
  [ "$(head_now)" != "$base" ] || break
  [ "$try" -lt 3 ] || { echo "other sessions keep committing here; try again" >&2; exit 1; }
done
git commit -q -m "$msg" || exit 1
[ "$(git rev-parse -q --verify HEAD^ || true)" = "$base" ] ||
  echo "WARNING: another commit landed at the same moment; check that git show HEAD does not revert it" >&2
unset GIT_INDEX_FILE
# The real index must catch up on these paths, or the next plain commit would revert them; other staged files stay.
for try in 1 2 3 4 5 6; do
  if git --literal-pathspecs reset -q -- "$@"; then break; fi
  [ "$try" -lt 6 ] || echo "WARNING: index busy; run now: git -C $repo reset -q -- $*" >&2
  sleep 0.5
done
git log -1 --format='committed: %h %s'
