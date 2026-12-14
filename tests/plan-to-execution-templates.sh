#!/usr/bin/env bash
# T20 checks for plan-to-execution template and autonomous-mode alignment.
# Verifies both documents cover the 8 unified task-card fields, require reusing
# an existing index/ledger without competing ledgers, and keep autonomous status
# columns aligned with the single authoritative ledger.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmpl="$repo/skills/plan-to-execution/assets/templates.md"
auto="$repo/skills/plan-to-execution/references/autonomous.md"
fail=0

pass() { printf 'PASS %s\n' "$1"; }
fail_check() { printf 'FAIL %s\n' "$1"; fail=1; }

for f in "$tmpl" "$auto"; do
  [ -f "$f" ] || { printf 'FAIL missing %s\n' "$f"; exit 1; }
done

require() {
  local desc=$1 pattern=$2 target=$3
  if printf '%s' "$target" | tr '\n' ' ' | grep -Eiq -- "$pattern"; then
    pass "$desc"
  else
    fail_check "$desc"
  fi
}

forbid() {
  local desc=$1 pattern=$2 target=$3
  if printf '%s' "$target" | tr '\n' ' ' | grep -Eiq -- "$pattern"; then
    fail_check "$desc"
  else
    pass "$desc"
  fi
}

tmpl_flat=$(tr '\n' ' ' <"$tmpl")
auto_flat=$(tr '\n' ' ' <"$auto")

fields=("Goal" "Reads" "Allowed writes" "Invariants" "Exact check" "Expected result" "Stop" "Log")
for field in "${fields[@]}"; do
  pat="(^|[^a-z])${field}([^a-z]|$)"
  require "templates.md covers field: $field" "$pat" "$tmpl_flat"
  require "autonomous.md covers field: $field" "$pat" "$auto_flat"
done

# Reuse an existing index/ledger; never create a competing ledger or duplicate status table.
for pair in "templates.md:$tmpl_flat" "autonomous.md:$auto_flat"; do
  name=${pair%%:*}
  flat=${pair#*:}
  require "$name requires reusing an existing index or ledger" \
    'reuse[^.]{0,80}existing[^.]{0,60}(index|ledger)' "$flat"
  require "$name forbids a competing ledger or duplicate status table" \
    '(never|do not|no)[^.]{0,80}(competing|second|duplicate)[^.]{0,50}(ledger|status table|index)' "$flat"
done

# autonomous.md references the unified card fields from templates.md.
require "autonomous.md references templates.md unified fields" \
  'templates\.md[^.]{0,120}(unified|unit card|Goal)' "$auto_flat"
forbid "autonomous.md drops the diverging extra-fields card schema" \
  'plus three fields' "$auto_flat"

# Autonomous status table uses the single authoritative ledger columns.
ledger_cols='ID[^|]{0,20}\|[^|]{0,30}State[^|]{0,20}\|[^|]{0,30}Prerequisites[^|]{0,20}\|[^|]{0,40}Checks/review evidence[^|]{0,20}\|[^|]{0,30}Implementation commit[^|]{0,20}\|[^|]{0,40}Blocker or next action'
require "templates.md ledger defines authoritative columns" "$ledger_cols" "$tmpl_flat"
require "autonomous.md status table matches authoritative ledger columns" "$ledger_cols" "$auto_flat"
forbid "autonomous.md drops the diverging status table schema" \
  'columns:[[:space:]]*id,[[:space:]]*phase,[[:space:]]*task,[[:space:]]*status,[[:space:]]*commit,[[:space:]]*notes' "$auto_flat"

if [ "$fail" -eq 0 ]; then
  printf 'OK plan-to-execution template checks\n'
fi
exit "$fail"
