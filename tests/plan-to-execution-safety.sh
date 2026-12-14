#!/usr/bin/env bash
# T08 safety checks for plan-to-execution autonomous mode.
# Verifies planning vs authorized execution, explicit index permissions,
# commit permission verification, and local-only omp/pi-local boundaries.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
doc="$repo/skills/plan-to-execution/references/autonomous.md"
fail=0

pass() { printf 'PASS %s\n' "$1"; }
fail_check() { printf 'FAIL %s\n' "$1"; fail=1; }

if [ ! -f "$doc" ]; then
  printf 'FAIL missing %s\n' "$doc"
  exit 1
fi

flat=$(tr '\n' ' ' <"$doc")

require() {
  local desc=$1 pattern=$2 target=${3:-$flat}
  if printf '%s' "$target" | tr '\n' ' ' | grep -Eiq -- "$pattern"; then
    pass "$desc"
  else
    fail_check "$desc"
  fi
}

forbid() {
  local desc=$1 pattern=$2 target=${3:-$flat}
  if printf '%s' "$target" | tr '\n' ' ' | grep -Eiq -- "$pattern"; then
    fail_check "$desc"
  else
    pass "$desc"
  fi
}

section() {
  awk -v h="$1" '
    index($0, "## " h) == 1 { on = 1; next }
    on && /^## / { exit }
    on { print }
  ' "$doc"
}

# a) Planning is distinct from authorized local execution.
require "planning scope states zero source edits" \
  'planning[^.]*(zero|no) source edits'
require "planning scope states zero commits" \
  'planning[^.]*(zero|no) commits'
require "authorized local execution requires explicit authorization" \
  'authorized local execution[^.]*explicit[^.]*authoriz'
require "explicit authorization is recorded in the index" \
  'explicit[^.]*authoriz[^.]*recorded in the index'
require "pending is explicitly not consent" \
  'pending[^.]*(is not|never)[^.]*consent'

# b) Requesting autonomous mode does not authorize commits by itself.
forbid "no automatic commit authorization from requesting autonomous mode" \
  'requesting (this|autonomous) mode[^.]{0,60}authoriz[^.]{0,30}commit'
forbid "planning request is not converted into commit authorization" \
  'planning[^.]{0,40}request[^.]{0,40}authoriz[^.]{0,30}commit'

# c) Explicit permission fields in the index and verification before commit.
require "index defines source_edits pending|authorized field" \
  'source_edits:[[:space:]]*pending[[:space:]]*\|[[:space:]]*authorized'
require "index defines local_commits pending|authorized field" \
  'local_commits:[[:space:]]*pending[[:space:]]*\|[[:space:]]*authorized'
require "index defines push_or_publish forbidden field" \
  'push_or_publish:[[:space:]]*forbidden'

session=$(section "Session start")
if [ -n "$session" ]; then
  pass "session-start protocol section exists"
  require "session start verifies source_edits and local_commits from index" \
    'verify[^.]*source_edits[^.]*local_commits' "$session"
  require "session start refuses/skips on pending or missing permission" \
    '(pending|missing)[^.]*(never|refuse|stop|hand back|not granted|skip)' "$session"
else
  fail_check "session-start protocol section exists"
fi

loop=$(section "Execution loop")
if [ -n "$loop" ]; then
  pass "execution loop section exists"
  require "execution loop checks local_commits from the index before commit" \
    'local_commits' "$loop"
  require "execution loop skips commit when pending or missing" \
    '(pending|missing)' "$loop"
else
  fail_check "execution loop section exists"
fi

# d) omp and pi-local stay strictly local single-executor even with helper requests.
sub=$(section "Subagents")
if [ -n "$sub" ]; then
  pass "subagents helpers section exists"
  require "subagents section names omp" '(^|[^a-z])omp([^a-z]|$)' "$sub"
  require "subagents section names pi-local" 'pi-local' "$sub"
  require "subagents section references puede usar scouts" \
    'puede usar scouts' "$sub"
  require "subagents section references con ayuda" 'con ayuda' "$sub"
  require "subagents section forbids network/cloud/subagents in omp and pi-local" \
    '(never|must not|cannot|can not|not)[^.]*(network|cloud|subagent)' "$sub"
  require "subagents section requires strictly local single-executor" \
    '(strictly local|single-executor|single executor)' "$sub"
  require "subagents section logs the local-only constraint in RUN-LOG.md" \
    'RUN-LOG\.md' "$sub"
else
  fail_check "subagents helpers section exists"
fi

if [ "$fail" -eq 0 ]; then
  printf 'OK plan-to-execution safety checks\n'
fi
exit "$fail"
