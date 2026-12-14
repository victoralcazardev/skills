#!/usr/bin/env bash
# Offline checks for skills/checkpoint/SKILL.md (T28):
#   a) Step 1 quota decision contract against fake quota-check.sh hooks:
#      sufficient, boundary low, context-full/compaction warning, unmeasured/error,
#      missing/non-executable/non-zero hook, malformed/partial JSON, non-numeric/out-of-range values
#   b) Freshness is observable-only using documented fields (no invented hook fields)
#   c) T07 permission tiers are preserved even without document-knowledge
#   d) T22 emits one compact <220-char resume pointer and keeps note safety/stop rules
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
skill=$repo/skills/checkpoint/SKILL.md
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
fail=0
pass() { printf 'PASS %s\n' "$1"; }
fail_check() { printf 'FAIL %s\n' "$1"; fail=1; }
check() { if eval "$2"; then pass "$1"; else fail_check "$1"; fi; }

flat=$(tr '\n' ' ' <"$skill")
skill_matches() { printf '%s' "$flat" | grep -qiE -- "$1"; }

# --- Step 1 snippet and evaluator implementing the documented quota contract ------------------

step1=$(awk '
  /^## Step 1: Measure/ { in_step = 1 }
  in_step && /^```bash[[:space:]]*$/ { in_code = 1; next }
  in_step && in_code && /^```[[:space:]]*$/ { exit }
  in_step && in_code { print }
' "$skill")
check "Step 1 has executable bash snippet calling quota-check.sh" \
  '[ -n "$step1" ] && printf "%s" "$step1" | grep -q "quota-check.sh"'

cat >"$t/evaluate.py" <<'PY'
#!/usr/bin/env python3
import json
import sys

exit_code = int(sys.argv[1])
warning = sys.argv[2] == "1"
raw = sys.stdin.read()


def no_headroom():
    print("no_headroom")
    sys.exit(0)


if exit_code != 0:
    no_headroom()
if raw.strip() == "unmeasured":
    no_headroom()
try:
    data = json.loads(raw)
except Exception:
    no_headroom()
if not isinstance(data, dict) or "error" in data:
    no_headroom()
status = str(data.get("status", "")).lower()
if status in ("unmeasured", "cached", "stale"):
    no_headroom()
for key in ("five_hour", "seven_day"):
    obj = data.get(key)
    if not isinstance(obj, dict) or "resets_at" not in obj:
        no_headroom()
    util = obj.get("utilization")
    if isinstance(util, bool) or not isinstance(util, (int, float)):
        no_headroom()
    if not (0 <= util <= 100):
        no_headroom()
if warning:
    no_headroom()
if data["five_hour"]["utilization"] >= 90 or data["seven_day"]["utilization"] >= 95:
    no_headroom()
print("headroom")
PY

json_hook() {
  cat <<EOF
#!/usr/bin/env bash
printf '%s\n' '$1'
EOF
}

run_case() { # <name> <hook-body|__missing__|__nonexec__> <expect> [warning]
  local name=$1 body=$2 expect=$3 warning=${4:-0}
  local dir="$t/cases/$name" raw rc got
  mkdir -p "$dir"
  case $body in
    __missing__) ;;
    __nonexec__)
      json_hook '{"five_hour":{"utilization":42,"resets_at":"2026-01-01T00:00:00Z"},"seven_day":{"utilization":55,"resets_at":"2026-01-07T00:00:00Z"}}' >"$dir/quota-check.sh"
      chmod 0644 "$dir/quota-check.sh"
      ;;
    *)
      printf '%s\n' "$body" >"$dir/quota-check.sh"
      chmod +x "$dir/quota-check.sh"
      ;;
  esac
  set +e
  raw=$(SKILLS_CONFIG_DIR="$dir" bash -c "$step1" 2>/dev/null)
  rc=$?
  set -e
  got=$(printf '%s' "$raw" | python3 "$t/evaluate.py" "$rc" "$warning")
  if [ "$got" = "$expect" ]; then
    pass "quota $name -> $got"
  else
    fail_check "quota $name: got '$got', want '$expect' (hook exit $rc, output: $raw)"
  fi
}

valid() { # <5h util> <7d util>
  json_hook "{\"five_hour\":{\"utilization\":$1,\"resets_at\":\"2026-01-01T00:00:00Z\"},\"seven_day\":{\"utilization\":$2,\"resets_at\":\"2026-01-07T00:00:00Z\"}}"
}

# Sufficient headroom.
run_case sufficient "$(valid 42 55)" headroom

# Boundary / low utilization values (five_hour >= 90 or seven_day >= 95 is no headroom).
run_case five_hour_boundary_90 "$(valid 90 50)" no_headroom
run_case seven_day_boundary_95 "$(valid 50 95)" no_headroom
run_case five_hour_94 "$(valid 94 60)" no_headroom
run_case seven_day_98 "$(valid 30 98)" no_headroom

# Context-full or compaction warning turns low quota into no headroom.
run_case context_warning_low_quota "$(valid 42 55)" no_headroom 1

# Unknown / error readings stay conservative.
run_case unmeasured_status "$(json_hook '{"status":"unmeasured"}')" no_headroom
run_case error_unavailable "$(json_hook '{"error":"unavailable"}')" no_headroom

# Missing, non-executable and failing hooks stay conservative.
run_case missing_hook __missing__ no_headroom
run_case nonexec_hook __nonexec__ no_headroom
run_case nonzero_hook "$(valid 10 20; printf 'exit 1\n')" no_headroom

# Malformed / partial JSON, non-numeric or out-of-range utilization.
run_case malformed_json "$(json_hook '{broken')" no_headroom
run_case empty_object "$(json_hook '{}')" no_headroom
run_case missing_seven_day "$(json_hook '{"five_hour":{"utilization":10,"resets_at":"2026-01-01T00:00:00Z"}}')" no_headroom
run_case missing_resets_at "$(json_hook '{"five_hour":{"utilization":10},"seven_day":{"utilization":20,"resets_at":"2026-01-07T00:00:00Z"}}')" no_headroom
run_case non_numeric "$(json_hook '{"five_hour":{"utilization":"high","resets_at":"2026-01-01T00:00:00Z"},"seven_day":{"utilization":20,"resets_at":"2026-01-07T00:00:00Z"}}')" no_headroom
run_case negative_util "$(json_hook '{"five_hour":{"utilization":-1,"resets_at":"2026-01-01T00:00:00Z"},"seven_day":{"utilization":20,"resets_at":"2026-01-07T00:00:00Z"}}')" no_headroom
run_case over_range_util "$(json_hook '{"five_hour":{"utilization":105,"resets_at":"2026-01-01T00:00:00Z"},"seven_day":{"utilization":20,"resets_at":"2026-01-07T00:00:00Z"}}')" no_headroom

# Freshness is observable-only: documented fields alone suffice; explicit cached/stale error is no headroom.
run_case documented_fields_only "$(valid 42 55)" headroom
run_case cached_error "$(json_hook '{"error":"cached"}')" no_headroom
run_case stale_error "$(json_hook '{"error":"stale"}')" no_headroom
run_case cached_status "$(json_hook '{"status":"cached"}')" no_headroom

check "SKILL.md documents quota hook fields five_hour/seven_day/utilization/resets_at" \
  'skill_matches "five_hour.*seven_day.*utilization.*resets_at"'
check "SKILL.md documents error/unmeasured and cached readings" \
  'skill_matches "error.*unmeasured.*cached" || skill_matches "unmeasured.*cached"'
check "SKILL.md states freshness is checked only when observable" \
  'skill_matches "freshness is checked only when observable"'
check "SKILL.md does not invent extra hook fields" \
  '! skill_matches "cached_at|fetched_at|timestamp|last_updated|updated_at|age_seconds|stale_after|fresh_at|\bttl\b|expires_at"'

# --- T07 permission tiers preserved -----------------------------------------------------------

check "T07 keeps document-knowledge permission tiers even when absent" \
  'skill_matches "permission tiers even when that skill is absent"'
check "T07 Direct tier: existing non-root doc or nested AGENTS.md line, verified facts only" \
  'skill_matches "\*\*Direct\*\*.*existing non-root repo doc.*nested area .AGENTS\.md.*verified non-derivable facts"'
check "T07 Confirm tier: new doc, structural change, deletion, root pointer, skill proposal, explicit auth" \
  'skill_matches "\*\*Confirm\*\*.*new doc.*structural change.*deletion.*root .AGENTS\.md. / .CLAUDE\.md. pointer.*skill proposal.*explicit authorization"'
check "T07 Propose-only tier: read-only session, write nothing" \
  'skill_matches "\*\*Propose only\*\*.*read-only session.*write nothing"'
check "T07 Confirm/Propose-only items stay in To document: until authorized" \
  'skill_matches "Confirm or Propose only stay in .To document:. until authorized"'
check "T07 Step 2 keeps Confirm or Propose-only items in To document:" \
  'skill_matches "keeps Confirm or Propose-only items here until authorized"'

# --- T22 compact resume pointer and note rules ------------------------------------------------

resume_line=$(awk '
  /^## Resume prompt/ { in_sec = 1 }
  in_sec && /^```text[[:space:]]*$/ { in_code = 1; next }
  in_sec && in_code && /^```[[:space:]]*$/ { exit }
  in_sec && in_code { print }
' "$skill")
check "T22 resume template is a non-empty single line" \
  '[ -n "$resume_line" ] && [ "$(printf "%s" "$resume_line" | wc -l)" -eq 0 ]'
check "T22 resume template has note-path, branch and lang placeholders" \
  'printf "%s" "$resume_line" | grep -q "<note-path>" && printf "%s" "$resume_line" | grep -q "<branch>" && printf "%s" "$resume_line" | grep -q "<lang>"'
check "T22 resume template has no absolute paths or Read AGENTS.md boilerplate" \
  '! printf "%s" "$resume_line" | grep -qE "(/home/|/Users/|Read AGENTS\.md)"'

note_path="docs/plans/checkpoint-feature-long-branch-name-v2.md"
branch="feature/checkpoint-long-branch-name"
plain=${resume_line//<note-path>/$note_path}
plain=${plain//<branch>/$branch}
plain=${plain//<lang>/English}
goal="/goal $plain"
check "T22 plain resume pointer stays under 220 chars after long substitution (${#plain})" \
  '[ "${#plain}" -lt 220 ]'
check "T22 /goal resume pointer stays under 220 chars after long substitution (${#goal})" \
  '[ "${#goal}" -lt 220 ]'
check "T22 prefix /goal only when autonomous continuation requested; omit for supervised" \
  'skill_matches "Prefix .?/goal .? only when autonomous continuation was requested.*omit it for supervised sessions"'
check "T22 Step 2 note requires Safety & stop rules" \
  'skill_matches "Safety & stop rules:.*do not push, publish, or deploy without explicit authorization.*stop after 2 equivalent failures"'

if [ "$fail" -eq 0 ]; then
  printf 'OK checkpoint: quota contract, observable freshness, T07 permission tiers, T22 compact resume pointer\n'
fi
exit "$fail"
