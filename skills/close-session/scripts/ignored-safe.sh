#!/usr/bin/env bash
# Decide whether a worktree's ignored files may be lost with it. `git status --porcelain` hides ignored
# files and `git worktree remove` (without -f) deletes them, so only regenerable build and cache paths are
# safe; anything else (.env*, local.cfg, handwritten notes) keeps the worktree.
# Usage: ignored-safe.sh <worktree-path>
# Exit 0: no ignored path, or only regenerable ones. Exit 1: prints up to three paths that are not.
set -euo pipefail
[ $# -ge 1 ] || { echo "usage: ignored-safe.sh <worktree-path>" >&2; exit 2; }
[ -d "$1" ] || exit 0 # gone already: nothing left to protect
if ! ignored=$(git -C "$1" status --porcelain --ignored=matching 2>/dev/null); then
  echo "git status failed"
  exit 1
fi
unsafe=()
while IFS= read -r line; do
  case $line in '!! '*) ;; *) continue ;; esac
  path=${line#!! }
  path=${path%/} # an ignored directory carries a trailing slash
  name=${path##*/}
  case $name in
    node_modules | .venv | venv | __pycache__ | .pytest_cache | .ruff_cache | .mypy_cache | \
      dist | build | .next | target | .turbo | .cache | coverage) ;;
    *.pyc) ;;
    *) unsafe+=("$path") ;;
  esac
done <<<"$ignored"
[ ${#unsafe[@]} -gt 0 ] || exit 0
printf '%s\n' "${unsafe[*]:0:3}"
exit 1
