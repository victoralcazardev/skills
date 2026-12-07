#!/usr/bin/env bash
# Offline test gate: runs every tests/*.sh sequentially and fail-fast under one shared scratch dir.
set -euo pipefail

while IFS= read -r var; do
  [ -n "$var" ] && unset "$var"
done < <(git rev-parse --local-env-vars 2>/dev/null || true)

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

scratch=${TMPDIR:-/tmp}
root=$(mktemp -d "$scratch/skills-tests.XXXXXX")
trap 'rm -rf "$root"' EXIT
export TMPDIR="$root"

ok=0
for script in "$here"/*.sh; do
  [ -f "$script" ] || continue
  name=$(basename "$script")
  [ "$name" = run-all.sh ] && continue
  if bash "$script"; then
    printf '%s: ok\n' "$name"
    ok=$((ok + 1))
  else
    rc=$?
    printf '%s: FAIL (exit %s)\n' "$name" "$rc"
    printf 'gate: %s ok, 1 failed (stopped at %s)\n' "$ok" "$name" >&2
    exit 1
  fi
done
printf 'gate: %s ok, 0 failed\n' "$ok"
