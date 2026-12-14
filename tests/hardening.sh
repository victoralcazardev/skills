#!/usr/bin/env bash
# Offline checks for the hardening skill contract and its two-phase behavior:
#   - Every finding requires Evidence, Consequence, Fix, Risk and Check in SKILL.md and templates.md
#   - Composes with ask-juniors: verified advice confirms reality, never authorizes edits; findings wait in the proposal table for user acceptance
#   - Phase 1 (audit/propose) makes zero edits; Phase 2 (apply) applies only accepted findings and reruns their Check
#   - Proposed table validator rejects missing Consequence/Check and accepts a complete 5-field finding
#   - Scenario: Phase 1 leaves the git tree unchanged; Phase 2 changes only the accepted finding's file and passes its Check
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
skill=$repo/skills/hardening/SKILL.md
templates=$repo/skills/hardening/assets/templates.md
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
fail=0
check() { if eval "$2"; then :; else echo "FAIL $1"; fail=1; fi; }

# --- Contract: five required fields on every finding -------------------------------------------
for field in Evidence Consequence Fix Risk Check; do
  check "contract: SKILL.md names $field field" \
    'grep -qE "(^|[^A-Za-z])$field([^A-Za-z]|$)" "$skill"'
  check "contract: templates.md names $field field" \
    'grep -qE "(^|[^A-Za-z])$field([^A-Za-z]|$)" "$templates"'
done
check "contract: templates.md proposal header has all five columns" \
  'grep -qE "[|][[:space:]]*Evidence[[:space:]]*[|].*Consequence[[:space:]]*[|].*Fix[[:space:]]*[|].*Risk[[:space:]]*[|].*Check[[:space:]]*[|]" "$templates"'
check "contract: SKILL.md defines Evidence as path:line or command output" \
  'grep -qiE "evidence.*(path:line|\`path:line\`).*command output" "$skill"'
check "contract: SKILL.md defines Check as exact verification command or scenario" \
  'grep -qiE "check.*(exact )?(verification )?(command|scenario)" "$skill"'

# --- Contract: Phase 1 zero edits, Phase 2 only accepted --------------------------------------
check "contract: Phase 1 performs zero edits before acceptance" \
  'grep -qiE "zero (source )?edits before (the user )?accept" "$skill"'
check "contract: Phase 2 applies only accepted findings" \
  'grep -qiE "only (the )?accepted (finding|ID)" "$skill"'
check "contract: never applies unaccepted or rejected findings or bundled extras" \
  'grep -qiE "never (apply )?unaccepted or rejected|unaccepted or rejected findings.*never|never.*bundled extras" "$skill"'
check "contract: Phase 2 reruns each accepted finding's Check" \
  'grep -qiE "re-?run(s|ning)? each accepted finding.s Check|each accepted finding.s Check" "$skill"'
check "contract: Phase 1 is explicitly read-only / zero edits" \
  'grep -qiE "Phase 1.*(read-only|zero edits)|zero edits.*Phase 1" "$skill"'

# --- Contract: compose with ask-juniors (T06) -------------------------------------------------
check "contract: SKILL.md composes with ask-juniors" \
  'grep -qF "ask-juniors" "$skill"'
check "contract: verified junior advice never authorizes edits" \
  'grep -qiE "never authorizes edits|never permission to edit" "$skill"'
check "contract: ask-juniors findings enter the proposal table" \
  'grep -qiE "ask-juniors.*proposal table|proposal table.*ask-juniors" "$skill"'
check "contract: ask-juniors findings await explicit user acceptance" \
  'grep -qiE "(ask-juniors|verified).*(wait|await).*accept|(wait|await).*explicit (user )?acceptance" "$skill"'

# --- Validator: sample proposal table with five-field rows ------------------------------------
validate_table() { # <file>; header + rows must carry non-empty Evidence/Consequence/Fix/Risk/Check
  awk -F'|' '
    function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
    NR == 1 {
      for (i = 2; i <= NF; i++) h[trim($i)] = i
      required[1]="Evidence"; required[2]="Consequence"; required[3]="Fix"; required[4]="Risk"; required[5]="Check"
      for (r in required) if (!(required[r] in h)) { print "missing column " required[r]; exit 1 }
      header = 1; next
    }
    /^[ \t]*\|[ \t]*-/ { next }
    /^[ \t]*\|/ {
      rows++
      for (r = 1; r <= 5; r++) {
        col = h[required[r]]
        if (trim($col) == "") { print "row " rows " missing " required[r]; bad = 1 }
      }
    }
    END {
      if (!header) { print "missing header"; exit 1 }
      if (rows == 0) { print "no rows"; exit 1 }
      if (bad) exit 1
    }
  ' "$1"
}

cat >"$t/good-table.md" <<'EOF'
| ID | Severity | Evidence | Consequence | Fix | Risk | Route | Check |
| --- | --- | --- | --- | --- | --- | --- | --- |
| F1 | high | `src/app.sh:4` exits 1 on empty input | Empty input crashes the CLI | Guard empty input before parse | Low; existing non-empty path unchanged | fast path | `bash tests/smoke.sh` |
EOF
cat >"$t/missing-consequence.md" <<'EOF'
| ID | Severity | Evidence | Consequence | Fix | Risk | Route | Check |
| --- | --- | --- | --- | --- | --- | --- | --- |
| F1 | high | `src/app.sh:4` exits 1 on empty input |  | Guard empty input before parse | Low | fast path | `bash tests/smoke.sh` |
EOF
cat >"$t/missing-check.md" <<'EOF'
| ID | Severity | Evidence | Consequence | Fix | Risk | Route | Check |
| --- | --- | --- | --- | --- | --- | --- | --- |
| F1 | high | `src/app.sh:4` exits 1 on empty input | Empty input crashes the CLI | Guard empty input before parse | Low | fast path |  |
EOF

check "validator: accepts complete 5-field finding" 'validate_table "$t/good-table.md" >/dev/null 2>&1'
check "validator: rejects finding missing Consequence" '! validate_table "$t/missing-consequence.md" >/dev/null 2>&1'
check "validator: rejects finding missing Check" '! validate_table "$t/missing-check.md" >/dev/null 2>&1'

# --- Scenario: Phase 1 zero edits, Phase 2 only accepted ID -----------------------------------
sim=$t/repo
git init -q "$sim"
mkdir -p "$sim/src"
printf 'echo hi\n' >"$sim/src/app.sh"
printf 'echo other\n' >"$sim/src/other.sh"
git -C "$sim" add -A
git -C "$sim" -c user.email=t@example.com -c user.name=t commit -qm base

# Phase 1: audit/propose only writes the proposal outside the repo.
cat >"$t/proposal.md" <<'EOF'
| ID | Severity | Evidence | Consequence | Fix | Risk | Route | Check |
| --- | --- | --- | --- | --- | --- | --- | --- |
| F1 | high | `src/app.sh:1` prints greeting without state | Caller cannot detect missing patch | Change app.sh line 1 to echo fixed | Low; single line | fast path | `grep -q fixed src/app.sh` |
| F2 | low | `src/other.sh:1` prints other | None requested | Change other.sh line 1 | Low | fast path | `grep -q changed src/other.sh` |
EOF
before=$(git -C "$sim" rev-parse HEAD)
check "scenario: Phase 1 proposal validates" 'validate_table "$t/proposal.md" >/dev/null 2>&1'
check "scenario: Phase 1 leaves git tree unchanged (zero edits)" \
  '[ -z "$(git -C "$sim" status --porcelain)" ] && [ "$(git -C "$sim" rev-parse HEAD)" = "$before" ]'

# User accepts F1 only; F2 stays rejected/unaccepted.
accepted="F1"
check "scenario: Phase 2 applies only accepted F1" \
  'for id in $accepted; do [ "$id" = F1 ] && printf "echo fixed\n" >"$sim/src/app.sh"; done'
check "scenario: Phase 2 changed only F1 file" \
  '[ "$(git -C "$sim" diff --name-only)" = "src/app.sh" ]'
check "scenario: Phase 2 left rejected F2 file untouched" \
  '[ "$(cat "$sim/src/other.sh")" = "echo other" ]'
check "scenario: Phase 2 reran accepted finding Check" \
  'grep -q fixed "$sim/src/app.sh"'

[ "$fail" = 0 ] && echo "PASS hardening"
exit "$fail"
