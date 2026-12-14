#!/usr/bin/env bash
# T13 contract checks for improve-plan bounded task cards, shared-write and
# unresolved-decision flagging, pruning, and host-owned wave scheduling.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
skill_md="$repo/skills/improve-plan/SKILL.md"
output_md="$repo/skills/improve-plan/assets/output.md"
checklist_md="$repo/skills/improve-plan/references/checklist.md"
fail=0

pass() { printf 'PASS %s\n' "$1"; }
fail_check() { printf 'FAIL %s\n' "$1"; fail=1; }

require_file() {
  if [ -f "$1" ]; then
    pass "exists $2"
  else
    fail_check "missing $2"
  fi
}

require() {
  local desc=$1 pattern=$2 file=$3
  if tr '\n' ' ' <"$file" | grep -Eqi -- "$pattern"; then
    pass "$desc"
  else
    fail_check "$desc"
  fi
}

require_file "$skill_md" "skills/improve-plan/SKILL.md"
require_file "$output_md" "skills/improve-plan/assets/output.md"
require_file "$checklist_md" "skills/improve-plan/references/checklist.md"

if [ "$fail" -ne 0 ]; then
  exit 1
fi

# a) All three documents enforce bounded task cards with the shared contract fields.
for pair in "SKILL:$skill_md" "output:$output_md" "checklist:$checklist_md"; do
  name=${pair%%:*}
  file=${pair#*:}

  require "$name: bounded card field Allowed paths" 'Allowed paths' "$file"
  require "$name: bounded card field Dependencies" 'Dependencies' "$file"
  require "$name: bounded card field Check" 'Check' "$file"
  require "$name: bounded card field Done when" 'Done when' "$file"
  require "$name: bounded card field Stop rule" 'Stop rule' "$file"

  require "$name: split oversized or ambiguous tasks" \
    'split[^.]*(oversized|ambiguous)' "$file"
  require "$name: one observable behavior per task" \
    'one observable behavior' "$file"

  require "$name: flag shared writes / overlapping paths" \
    '(shared writ|overlapping (path|write|file))' "$file"
  require "$name: move overlapping tasks to serial wave" \
    '\[serial\]' "$file"

  require "$name: flag unresolved decisions explicitly" \
    'unresolved decision' "$file"
  require "$name: keep blocked tasks unready without guessing" \
    '(blocked|unready|do not guess|no guessing)' "$file"

  require "$name: prune unnecessary or speculative or duplicate work" \
    'prun' "$file"
  require "$name: report pruned work as Pruned" \
    'Pruned' "$file"
done

# Shared execution semantics live in assets/output.md.
require "output: host owns dispatch and timing" \
  'host owns dispatch and timing' "$output_md"
require "output: serial ordering does not mandate inline execution" \
  'serial ordering does not mandate inline execution' "$output_md"
require "output: no-subagent hosts run parallel waves sequentially" \
  'no-subagent hosts?,?[^.]*run[^.]*\[parallel\][^.]*sequentially[^.]*topological order' "$output_md"
require "output: no-subagent hosts enable no subagents or network" \
  'without enabling subagents or network' "$output_md"

# b) Deterministic conformance validator over a flawed plan and a repaired plan.
validate_plan() {
  python3 - "$1" <<'PY'
import re
import sys

path = sys.argv[1]
lines = open(path, encoding="utf-8").read().splitlines()

defect = set()
tasks = []
declared_decisions = set()
current_wave = None
current = None
in_pruned = False
wave_index = 0

CARD_RE = re.compile(r"^- \[[ x]\] \*\*(\d+)\.\s+(.+?)\*\*\s*(?:\|(.*))?$")
WAVE_RE = re.compile(r"^###\s+Wave\s+\d+\s+`\[(parallel|serial)\]`")
FIELD_RE = re.compile(r"^\s*-\s*([A-Za-z ]+):\s*(.*)$")

for line in lines:
    m = WAVE_RE.match(line)
    if m:
        wave_index += 1
        current_wave = {"kind": m.group(1), "index": wave_index, "tasks": []}
        current = None
        in_pruned = False
        continue
    if re.match(r"^##\s+Pruned\b", line):
        in_pruned = True
        current = None
        continue
    if re.match(r"^##\s+", line):
        in_pruned = False
        current = None
        continue
    if in_pruned:
        continue
    m = re.match(r"^-\s*Unresolved decision (D\d+):", line)
    if m:
        declared_decisions.add(m.group(1))
        current = None
        continue
    m = CARD_RE.match(line)
    if m:
        fields = {}
        rest = m.group(3) or ""
        for part in rest.split("|"):
            if ":" in part:
                key, value = part.split(":", 1)
                fields[key.strip().lower()] = value.strip()
        current = {
            "id": m.group(1),
            "title": m.group(2).strip(),
            "fields": fields,
            "extras": {},
            "wave": current_wave,
        }
        tasks.append(current)
        if current_wave is not None:
            current_wave["tasks"].append(current)
        continue
    m = FIELD_RE.match(line)
    if m and current is not None and line.startswith((" ", "\t")):
        current["extras"][m.group(1).strip().lower()] = m.group(2).strip()

if not tasks:
    defect.add("no_task_cards")

required = ["allowed paths", "dependencies", "check", "done when", "stop rule"]
for task in tasks:
    fields = task["fields"]
    for key in required:
        if not fields.get(key, "").strip():
            defect.add("missing_required_field")
    if re.search(r"\band\b", task["title"], re.I):
        defect.add("oversized_or_ambiguous")
    if len(task["title"]) > 100:
        defect.add("oversized_or_ambiguous")

    blocked_by = task["extras"].get("blocked by", "")
    decision_refs = re.findall(r"D\d+", blocked_by)
    if blocked_by and (not decision_refs or any(d not in declared_decisions for d in decision_refs)):
        defect.add("unresolved_decision")
    body = " ".join([task["title"]] + list(fields.values()))
    if re.search(r"unresolved decision|\btbd\b|open decision|decide between", body, re.I):
        if not (decision_refs and all(d in declared_decisions for d in decision_refs)):
            defect.add("unresolved_decision")

    if re.search(r"\b(speculative|future-proof|nice-to-have|if time permits|maybe later)\b", body, re.I):
        defect.add("unnecessary_work")

waves = {}
for task in tasks:
    if task["wave"] is not None:
        waves.setdefault(task["wave"]["index"], task["wave"])
for wave in waves.values():
    if wave["kind"] != "parallel":
        continue
    seen = {}
    for task in wave["tasks"]:
        raw = task["fields"].get("allowed paths", "")
        paths = re.findall(r"`([^`]+)`", raw)
        if not paths:
            paths = [p.strip() for p in re.split(r"[,\s]+", raw) if p.strip()]
        for p in paths:
            if p in seen and seen[p] != task["id"]:
                defect.add("shared_write_in_parallel")
            seen[p] = task["id"]

for d in sorted(defect):
    print(d)
sys.exit(0 if not defect else 1)
PY
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/flawed-plan.md" <<'EOF'
# Flawed plan

### Wave 1 `[parallel]` — storage
- [ ] **1. Add storage layer and rewrite CLI** | Allowed paths: `src/storage.js`, `src/cli.js` | Dependencies: none
- [ ] **2. Add cache reader** | Allowed paths: `src/cache.js` | Dependencies: none | Check: `npm test` | Done when: cache reads hit | Stop rule: stop after 2 failures
- [ ] **3. Add cache writer** | Allowed paths: `src/cache.js` | Dependencies: none | Check: `npm test` | Done when: cache writes persist | Stop rule: stop after 2 failures
- [ ] **4. Add speculative future-proof plugin loader** | Allowed paths: `src/plugins.js` | Dependencies: none | Check: `npm test` | Done when: loader loads plugins | Stop rule: stop after 2 failures
- [ ] **5. Migrate storage format after unresolved decision** | Allowed paths: `src/format.js` | Dependencies: none | Check: `npm test` | Done when: format works | Stop rule: stop after 2 failures
EOF

cat >"$tmp/repaired-plan.md" <<'EOF'
# Repaired plan

## Unresolved decisions
- Unresolved decision D1: Choose JSON or YAML storage format — blocks task 5; keep task 5 unready until answered.

### Wave 1 `[parallel]` — storage foundation
- [ ] **1. Create JSON storage module** | Allowed paths: `src/storage.js` | Dependencies: none | Check: `node --test tests/storage.test.js` | Done when: JSON round-trip test passes | Stop rule: stop after 2 failures
- [ ] **2. Add cache reader** | Allowed paths: `src/cache.js` | Dependencies: none | Check: `node --test tests/cache.test.js` | Done when: cache reader test passes | Stop rule: stop after 2 failures

### Wave 2 `[serial]` — integration
- [ ] **3. Add cache writer** | Allowed paths: `src/cache.js` | Dependencies: 1, 2 | Check: `node --test tests/cache.test.js` | Done when: cache writer test passes | Stop rule: stop after 2 failures
- [ ] **4. Wire CLI to storage module** | Allowed paths: `src/cli.js` | Dependencies: 1 | Check: `node --test tests/cli.test.js` | Done when: CLI storage test passes | Stop rule: stop after 2 failures
- [ ] **5. Migrate storage format** | Allowed paths: `src/format.js` | Dependencies: 1 | Check: `node --test tests/format.test.js` | Done when: format migration test passes once D1 is settled | Stop rule: stop after 2 failures
  - Blocked by: D1

## Pruned
- Task 4: speculative future-proof plugin loader — no current behavior depends on it.
EOF

flawed_out=$(validate_plan "$tmp/flawed-plan.md" || true)
for expected in oversized_or_ambiguous missing_required_field shared_write_in_parallel unresolved_decision unnecessary_work; do
  if printf '%s\n' "$flawed_out" | grep -qx "$expected"; then
    pass "validator detects flawed plan defect: $expected"
  else
    fail_check "validator missed flawed plan defect: $expected"
  fi
done

if repaired_out=$(validate_plan "$tmp/repaired-plan.md"); then
  if [ -z "$repaired_out" ]; then
    pass "validator accepts repaired bounded-card plan"
  else
    fail_check "validator reported defects on repaired plan: $repaired_out"
  fi
else
  fail_check "validator rejected repaired plan: $repaired_out"
fi

if [ "$fail" -eq 0 ]; then
  printf 'OK improve-plan contract: bounded cards, shared writes, unresolved decisions, pruning, validator\n'
fi
exit "$fail"
