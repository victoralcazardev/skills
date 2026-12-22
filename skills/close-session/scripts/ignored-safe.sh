#!/usr/bin/env bash
# Decide whether a worktree's ignored files may be lost with it. `git status --porcelain` hides ignored
# files and `git worktree remove` (without -f) deletes them, so only regenerable build and cache paths are
# safe, and so are symlinks, folders without files and files identical to the main checkout's copy (a .env copied into the worktree).
# Anything else (.env*, local.cfg, handwritten notes) keeps the worktree.
# Usage: ignored-safe.sh <worktree-path>
# Exit 0: no ignored path, or only regenerable ones. Exit 1: prints up to three paths that are not.
set -euo pipefail
[ $# -ge 1 ] || { echo "usage: ignored-safe.sh <worktree-path>" >&2; exit 2; }
[ -d "$1" ] || exit 0 # gone already: nothing left to protect
if ! ignored=$(git -C "$1" status --porcelain --ignored=matching 2>/dev/null); then
  echo "git status failed"
  exit 1
fi
main=$(git -C "$1" worktree list --porcelain | awk '/^worktree / && !seen {print substr($0,10); seen=1}')
unsafe=()
while IFS= read -r line; do
  case $line in '!! '*) ;; *) continue ;; esac
  path=${line#!! }
  path=${path%/} # an ignored directory carries a trailing slash
  # Any level: a cache with its own .gitignore is listed by what it holds (.complexipy_cache/v).
  case /$path/ in
    */.complexipy_cache/* | */.pytest_cache/* | */.ruff_cache/* | */.mypy_cache/* | */__pycache__/* | */.hypothesis/*) continue ;;
  esac
  name=${path##*/}
  case $name in
    node_modules | .venv | venv | __pycache__ | .pytest_cache | .ruff_cache | .mypy_cache | \
      dist | build | .next | target | .turbo | .cache | coverage | .coverage | .tox | .nox | .hypothesis | \
      .complexipy_cache | .atl | .eslintcache | .parcel-cache | .svelte-kit | .nuxt | .astro | .DS_Store) ;;
    *.pyc | *.tsbuildinfo | *.egg-info) ;;
    *)
      [ ! -L "$1/$path" ] || continue
      if [ -d "$1/$path" ] && [ -z "$(find "$1/$path" ! -type d -print -quit)" ]; then continue; fi # empty folders
      # Never against itself: in the main checkout every file is identical to its own copy.
      if [ "$main" != "$(cd "$1" && pwd -P)" ] && [ -f "$1/$path" ] && cmp -s "$1/$path" "$main/$path"; then continue; fi
      unsafe+=("$path") ;;
  esac
done <<<"$ignored"
[ ${#unsafe[@]} -gt 0 ] || exit 0
printf '%s\n' "${unsafe[*]:0:3}"
exit 1
