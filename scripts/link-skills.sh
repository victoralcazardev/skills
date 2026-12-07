#!/usr/bin/env bash
# Local dev linker: symlink skills/* into agent skill directories.
# Usage: scripts/link-skills.sh [--dry-run] [--prune] [--target DIR]...
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
dry=0
prune=0
targets=()

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry=1 ;;
    --prune) prune=1 ;;
    --target)
      shift
      [ $# -gt 0 ] || { printf 'error: --target requires a directory\n' >&2; exit 2; }
      targets+=("$1")
      ;;
    -h|--help)
      printf 'Usage: %s [--dry-run] [--prune] [--target DIR]...\n' "$0"
      exit 0
      ;;
    *)
      printf 'error: unknown option: %s\n' "$1" >&2
      exit 2
      ;;
  esac
  shift
done

if [ "${#targets[@]}" -eq 0 ]; then
  targets+=("$HOME/.agents/skills")
  [ -d "$HOME/.claude" ] && targets+=("$HOME/.claude/skills")
  [ -d "$HOME/.gemini/config" ] && targets+=("$HOME/.gemini/config/skills")
fi

link_one() {
  local src=$1 dst=$2
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
    return 0
  fi
  if [ -e "$dst" ] && [ ! -L "$dst" ]; then
    printf 'SKIP non-symlink exists: %s\n' "$dst" >&2
    return 0
  fi
  if [ "$dry" -eq 1 ]; then
    printf 'dry-run: ln -sfn %s %s\n' "$src" "$dst"
  else
    ln -sfn "$src" "$dst"
    printf 'linked: %s -> %s\n' "$dst" "$src"
  fi
}

prune_dir() {
  local dir=$1 entry target
  [ -d "$dir" ] || return 0
  for entry in "$dir"/*; do
    [ -L "$entry" ] || continue
    target=$(readlink "$entry")
    case "$target" in
      "$repo"/skills/*)
        if [ ! -e "$entry" ]; then
          if [ "$dry" -eq 1 ]; then
            printf 'dry-run: rm %s (dangling -> %s)\n' "$entry" "$target"
          else
            rm -f "$entry"
            printf 'pruned: %s\n' "$entry"
          fi
        fi
        ;;
    esac
  done
}

for dir in "${targets[@]}"; do
  if [ "$dry" -eq 0 ]; then
    mkdir -p "$dir"
  fi
  for skill in "$repo"/skills/*/; do
    [ -f "$skill/SKILL.md" ] || continue
    name=$(basename "$skill")
    link_one "${skill%/}" "$dir/$name"
  done
  if [ "$prune" -eq 1 ]; then
    prune_dir "$dir"
  fi
done
