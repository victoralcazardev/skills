#!/usr/bin/env bash
# T25 contract checks for seniors-council strategic synthesis mode:
#   a) SKILL.md preserves core council invariants and adds a Strategic synthesis
#      mode that triggers on strategic requests only and requires all 9 elements
#   b) short non-strategic review outputs stay compact and are not forced into
#      the 9-section synthesis; strategic outputs require all 9 sections while
#      preserving blind review, evidence, two-round maximum, and family weighting
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
skill="$repo/skills/seniors-council/SKILL.md"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
fail=0

pass() { printf 'PASS %s\n' "$1"; }
fail_check() { printf 'FAIL %s\n' "$1"; fail=1; }

flat_of() { tr '\n' ' ' <"$1"; }

require() { # <desc> <ERE> <flat text>
  local desc=$1 pattern=$2 text=$3
  if printf '%s\n' "$text" | grep -Eiq -- "$pattern"; then
    pass "$desc"
  else
    fail_check "$desc"
  fi
}

forbid() { # <desc> <ERE> <flat text>
  local desc=$1 pattern=$2 text=$3
  if printf '%s\n' "$text" | grep -Eiq -- "$pattern"; then
    fail_check "$desc"
  else
    pass "$desc"
  fi
}

section() { # <file> <heading>
  awk -v h="$2" '
    index($0, "## " h) == 1 { on = 1; next }
    on && /^## / { exit }
    on { print }
  ' "$1"
}

# a) SKILL.md contract: core invariants are preserved.
if [ ! -f "$skill" ]; then
  fail_check "missing skills/seniors-council/SKILL.md"
  exit 1
fi

flat=$(flat_of "$skill")
require "skill: preserves blind Round 1 review" \
  'Round 1[^.]*blind|blind[^.]*Round 1' "$flat"
require "skill: preserves evidence-only objections" \
  'objection[^.]*verifiable evidence' "$flat"
require "skill: preserves two-round maximum" \
  'at most two (model )?rounds' "$flat"
require "skill: preserves never a third round" \
  'never a third round' "$flat"
require "skill: preserves mandatory confinement" \
  'confinement is mandatory' "$flat"
require "skill: preserves provider-family weighting" \
  'family weighting' "$flat"
require "skill: preserves provider-family definition" \
  'same provider count as[^.]*1 provider family' "$flat"

# a) SKILL.md contract: Strategic synthesis mode, strategic-only trigger, 9 elements.
strat=$(section "$skill" "Strategic Synthesis Mode" || true)
if [ -z "${strat//[[:space:]]/}" ]; then
  fail_check "skill: Strategic Synthesis Mode section present"
  strat=""
else
  pass "skill: Strategic Synthesis Mode section present"
fi
strat_flat=$(printf '%s' "$strat" | tr '\n' ' ')
require "skill: strategic synthesis triggers on strategic requests only" \
  'strategic requests only' "$strat_flat"
require "skill: short or focused requests keep concise standard report" \
  'short or focused[^.]*(concise|compact|standard)[^.]*report|(concise|compact|standard)[^.]*report[^.]*short or focused' "$strat_flat"
require "skill: strategic synthesis keeps core rules" \
  'blind[^.]*evidence[^.]*two-round[^.]*family weighting|family weighting[^.]*blind' "$strat_flat"

for element in \
  'Diagnosis' \
  'Main problem' \
  'Top bottlenecks and levers' \
  'Assumptions' \
  'Alternatives' \
  'Disagreements' \
  'Recommendation' \
  'Roadmap' \
  'First experiment'; do
  require "skill: requires strategic element '$element'" \
    "\*\*$(printf '%s' "$element" | sed 's/[][\.^$*+?(){}|]/\\&/g'):\*\*" "$strat_flat"
done

# b) Example report validator. Prints defect tokens, exit 0 only when valid.
validate_report() { # <short|strategic> <file>
  python3 - "$1" "$2" <<'PY'
import re
import sys

tier, path = sys.argv[1], sys.argv[2]
text = open(path, encoding="utf-8").read()
lines = text.splitlines()
defects = []

def add(code):
    if code not in defects:
        defects.append(code)

# Standard compact report markers.
for marker in ["**My verdict (before reading):**", "**Round 1", "**Phase 1.5 evidence fetched:**",
               "**Objections:**", "**Round 2", "**Accepted:**", "**Rejected:**", "**For you:**"]:
    if marker not in text:
        add("missing_standard_marker")

# Core council invariants visible in the report.
if not re.search(r"Round 1[^\n]*blind", text, re.I):
    add("missing_blind_round1")
if not re.search(r"Phase 1\.5 evidence fetched:\*\*\s*\S+", text):
    add("missing_evidence_fetch")
if not re.search(r"[\w./-]+:\d+|path:line", text):
    add("missing_path_line_evidence")
if not re.search(r"Round 2", text):
    add("missing_round2")
if re.search(r"Round 3\b", text):
    add("exceeds_two_round_max")
if not re.search(r"\bfamily\b", text, re.I):
    add("missing_family_weighting")
if not re.search(r"^\*\*Objections:\*\*", text, re.M):
    add("missing_objections")

elements = [
    "Diagnosis",
    "Main problem",
    "Top bottlenecks and levers",
    "Assumptions",
    "Alternatives",
    "Disagreements",
    "Recommendation",
    "Roadmap",
    "First experiment",
]

start = None
for i, line in enumerate(lines):
    if re.match(r"^\*\*Strategic synthesis:\*\*\s*$", line):
        start = i
        break

block = "\n".join(lines[start:]) if start is not None else ""
positions = []
if start is not None:
    for el in elements:
        pat = re.compile(r"^\s*(?:\d+\.\s*)?\*\*" + re.escape(el) + r":\*\*", re.M)
        m = pat.search(block)
        if not m:
            add("missing_element:" + el)
        else:
            positions.append((el, m.start()))

if start is not None and len(positions) == len(elements):
    ordered = all(positions[i][1] < positions[i + 1][1] for i in range(len(positions) - 1))
    if not ordered:
        add("strategic_elements_out_of_order")

if tier == "short":
    if start is not None:
        add("unexpected_strategic_synthesis")
    for el in elements:
        if re.search(r"^\s*(?:\d+\.\s*)?\*\*" + re.escape(el) + r":\*\*", text, re.M):
            add("unexpected_strategic_element")
elif tier == "strategic":
    if start is None:
        add("missing_strategic_synthesis")
else:
    add("unknown_tier")

for code in defects:
    print(code)
sys.exit(0 if not defects else 1)
PY
}

# b) Short non-strategic review example: compact standard output only.
cat >"$scratch/short.md" <<'EOF'
**My verdict (before reading):** Ship the cache flag behind an environment gate.
**Round 1 (blind review):** alice (openai): APPROVE with one change; bob (anthropic): ONE_CHANGE on TTL.
**Phase 1.5 evidence fetched:** src/cache.ts:42 shows TTL defaults to 60s.
**Objections:** O1 to bob: src/cache.ts:57 bypasses the TTL on refresh; verifiable evidence attached.
**Round 2 (two-round maximum reached):** O1: CONCEDE - bob accepted the refresh path evidence; VERDICT: APPROVE.
**Accepted:** gate the cache flag (bob / anthropic family): verified path; alice and bob are different families.
**Rejected:** none.
**For you:** none.
**Tokens:** alice 1200; bob 900.
EOF

if out=$(validate_report short "$scratch/short.md"); then
  if [ -z "$out" ]; then
    pass "short example: compact standard review output accepted without strategic sections"
  else
    fail_check "short example: unexpected defects: $out"
  fi
else
  fail_check "short example: rejected compact standard output: $(printf '%s' "$out" | tr '\n' ' ')"
fi

# Short output bloated with strategic synthesis is rejected.
cp "$scratch/short.md" "$scratch/short-bloated.md"
cat >>"$scratch/short-bloated.md" <<'EOF'
**Strategic synthesis:**
1. **Diagnosis:** unnecessary for a short review.
EOF
if out=$(validate_report short "$scratch/short-bloated.md" || true); then
  if printf '%s\n' "$out" | grep -qx "unexpected_strategic_synthesis"; then
    pass "short example: strategic synthesis rejected on short review"
  else
    fail_check "short example: bloated output did not report unexpected_strategic_synthesis"
  fi
else
  fail_check "short example: validator errored"
fi

# b) Strategic request example: all 9 elements with core invariants preserved.
cat >"$scratch/strategic.md" <<'EOF'
**My verdict (before reading):** Consolidate on one queue before scaling workers.
**Round 1 (blind review):** alice (openai): ONE_CHANGE; bob (anthropic): FATAL on queue ordering.
**Phase 1.5 evidence fetched:** src/queue.ts:18 (path:line) shows per-worker ordering; docs/limits.md:4 shows 12k msg/s.
**Objections:** O1 to bob: src/queue.ts:31 proves ordering is keyed per partition; verifiable evidence attached.
**Round 2 (two-round maximum reached):** O1: HOLD - bob cites a concrete failure mode still disputed; escalated to For you.
**Accepted:** partition-key ordering (bob / anthropic family): verified at src/queue.ts:31.
**Rejected:** replace the queue (alice / openai family): conflicts with measured throughput.
**For you:** ordering failure mode under rebalance is disputed; both positions listed.
**Tokens:** alice 2400; bob 2100.

**Strategic synthesis:**
1. **Diagnosis:** Throughput stalls under rebalance because ordering is split across workers.
2. **Main problem:** The consolidation decision rests on unknown rebalance failure behavior.
3. **Top bottlenecks and levers:** Partition ownership handoff and queue depth are the main bottlenecks; keying by partition is the biggest lever.
4. **Assumptions:** Assume 12k msg/s sustained load and one queue technology for the next quarter.
5. **Alternatives:** Keep per-worker queues, adopt a partitioned single queue, or defer with a staged canary.
6. **Disagreements:** Bob's concrete rebalance failure mode versus the verified per-partition ordering evidence.
7. **Recommendation:** Adopt the partitioned single queue behind a canary, and settle the disputed hold with the user first.
8. **Roadmap:** Prototype partition ordering, run a rebalance drill, then canary 10% of traffic.
9. **First experiment:** Measure ordering violations during a forced rebalance in a staging cluster.
EOF

if out=$(validate_report strategic "$scratch/strategic.md"); then
  if [ -z "$out" ]; then
    pass "strategic example: all 9 synthesis sections accepted with invariants preserved"
  else
    fail_check "strategic example: unexpected defects: $out"
  fi
else
  fail_check "strategic example: rejected valid strategic output: $(printf '%s' "$out" | tr '\n' ' ')"
fi

# Reject strategic outputs missing any one of the 9 sections.
for element in \
  'Diagnosis' \
  'Main problem' \
  'Top bottlenecks and levers' \
  'Assumptions' \
  'Alternatives' \
  'Disagreements' \
  'Recommendation' \
  'Roadmap' \
  'First experiment'; do
  att="$scratch/strategic-missing.md"
  ELEMENT="$element" python3 - "$scratch/strategic.md" "$att" <<'PY'
import os
import re
import sys

src, dst = sys.argv[1], sys.argv[2]
element = os.environ["ELEMENT"]
lines = open(src, encoding="utf-8").read().splitlines(keepends=True)
pat = re.compile(r"^\s*(?:\d+\.\s*)?\*\*" + re.escape(element) + r":\*\*")
kept = [line for line in lines if not pat.match(line)]
open(dst, "w", encoding="utf-8").writelines(kept)
PY
  if out=$(validate_report strategic "$att" || true); then
    if printf '%s\n' "$out" | grep -qx "missing_element:$element"; then
      pass "strategic example: missing '$element' rejected"
    else
      fail_check "strategic example: missing '$element' not reported (got: $(printf '%s' "$out" | tr '\n' ' '))"
    fi
  else
    fail_check "strategic example: validator errored for missing '$element'"
  fi
done

# Strategic output that breaks a preserved invariant is rejected.
sed 's/Round 2 (two-round maximum reached):/Round 2:/; s/^\*\*Tokens:/**Round 3:** extra round.\n**Tokens:/' \
  "$scratch/strategic.md" >"$scratch/strategic-three-rounds.md"
if out=$(validate_report strategic "$scratch/strategic-three-rounds.md" || true); then
  if printf '%s\n' "$out" | grep -qx "exceeds_two_round_max"; then
    pass "strategic example: third round rejected"
  else
    fail_check "strategic example: third round not rejected"
  fi
else
  fail_check "strategic example: validator errored on third-round case"
fi

if [ "$fail" -eq 0 ]; then
  printf 'OK seniors-council strategic synthesis contract and short/strategic examples\n'
fi
exit "$fail"
