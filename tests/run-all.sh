#!/usr/bin/env bash
# Offline test gate: runs every tests/*.sh, TEST_JOBS at a time (default 4), under one scratch dir.
set -euo pipefail

while IFS= read -r var; do
  [ -n "$var" ] && unset "$var"
done < <(git rev-parse --local-env-vars 2>/dev/null || true)

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

scratch=${TMPDIR:-/tmp}
root=$(mktemp -d "$scratch/skills-tests.XXXXXX")
trap 'rm -rf "$root"' EXIT
export TMPDIR="$root"

# Each suite gets its own TMPDIR and log, printed whole when it ends; a failure does not stop the others.
run_one() {
  name=$(basename "$1")
  mkdir "$TMPDIR/$name.d"
  rc=0; TMPDIR="$TMPDIR/$name.d" bash "$1" >"$TMPDIR/$name.log" 2>&1 || rc=$?
  if [ "$rc" = 0 ]; then echo "$name: ok"; else echo "$name: FAIL (exit $rc)"; fi | cat "$TMPDIR/$name.log" -
  return "$rc"
}
export -f run_one
jobs=${TEST_JOBS:-4}
status=0
find "$here" -maxdepth 1 -name '*.sh' ! -name run-all.sh -print0 | sort -z |
  xargs -0 -n 1 -P "$jobs" bash -c 'run_one "$1" || exit 1' _ | tee "$root/all.log" || status=1
printf 'gate: %s ok, %s failed\n' "$(grep -cE '^[^ ]+\.sh: ok$' "$root/all.log")" "$(grep -cE '^[^ ]+\.sh: FAIL \(exit' "$root/all.log")"
exit "$status"
