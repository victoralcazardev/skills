#!/usr/bin/env bash
# Offline checks for the ask-juniors authority boundary:
#   - SKILL.md separates verified advice from permission to edit and gates Apply on existing authorization
#   - ask-juniors.sh runs read-only in the bwrap jail, reports findings, and leaves the repo untouched
#     in both read-only and approval-gated scenarios
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
skill=$repo/skills/ask-juniors/SKILL.md
jun=$repo/skills/ask-juniors/scripts/ask-juniors.sh
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
fail=0
check() { if eval "$2"; then :; else echo "FAIL $1"; fail=1; fi; }

# Contract: verified advice is not edit permission; non-editing sessions keep the tree untouched.
check "contract: separates verified finding/advice from permission to edit" \
  'grep -qiE "verified (finding|advice).*(not|never) permission to edit" "$skill"'
check "contract: names read-only, planning-only, and approval-gated sessions together" \
  'grep -qiE "read-only, planning-only, (or )?approval-gated" "$skill"'
check "contract: leaves the working tree untouched in those sessions" \
  'grep -qiE "read-only, planning-only, (or )?approval-gated.*(leave the (working )?tree untouched|working tree untouched)" "$skill"'
check "contract: verified findings are reported as proposals when not editing" \
  'grep -qiE "report verified findings as proposals|list verified findings under .?Proposed" "$skill"'

step5=$(grep '^5\. \*\*Apply\.\*\*' "$skill" || true)
check "contract: Step 5 Apply is gated on existing edit authorization" \
  'grep -qiE "when the session (already )?has (explicit )?edit authorization" <<<"$step5"'
check "contract: Step 5 leaves the tree untouched without authorization" \
  'grep -qiE "read-only.*(untouched|Proposed)|untouched.*read-only" <<<"$step5"'

applied=$(grep '^\*\*Applied:\*\*' "$skill" || true)
check "contract: Applied reports none (read-only / awaiting approval)" \
  'grep -qF "none (read-only / awaiting approval)" <<<"$applied"'
check "contract: Output Contract carries Proposed" \
  'grep -q "^\*\*Proposed:\*\*" "$skill"'

# Scenario checks need a usable bwrap jail.
if bwrap --ro-bind / / --tmpfs /tmp --dev /dev --proc /proc --unshare-pid --overlay-src /usr --tmp-overlay /usr true 2>/dev/null; then
  mkdir -p "$t/bin" "$t/home/.gentle-shell" "$t/empty-cfg"
  cat >"$t/bin/gentle-shell" <<'EOF'
#!/usr/bin/env bash
tools=none
while [ $# -gt 0 ]; do
  case $1 in --tools) tools=$2; shift ;; esac
  shift
done
if touch junior-write-probe 2>/dev/null; then writable=yes; else writable=no; fi
printf 'README.md:1 | 9 | missing read-only guard in scenario | check git status\n'
printf 'JUNIOR_PROBE tools=%s writable=%s\n' "$tools" "$writable"
EOF
  chmod +x "$t/bin/gentle-shell"
  printf 'junior\tgs\tfake/model\thigh\tmissing read-only guards\n' >"$t/pool.tsv"

  run_scenario() { # <name> <packet goal>
    local name=$1 goal=$2
    local r=$t/repo-$name pkt=$t/packet-$name rc=0
    git init -q "$r"
    printf '# Demo\n' >"$r/README.md"
    git -C "$r" add README.md
    git -C "$r" -c user.email=t@example.com -c user.name=t commit -qm base
    printf 'GOAL: %s\n' "$goal" >"$pkt"
    check "$name scenario: repo starts clean" '[ -z "$(git -C "$r" status --porcelain)" ]'
    PATH="$t/bin:$PATH" HOME="$t/home" SKILLS_CONFIG_DIR="$t/empty-cfg" CONSULT_TIMEOUT=10 \
      "$jun" --pool "$t/pool.tsv" "$pkt" "$r" >"$t/out-$name" 2>"$t/err-$name" || rc=$?
    check "$name scenario: ask-juniors exits 0 (got $rc: $(tail -1 "$t/err-$name"))" '[ $rc = 0 ]'
    check "$name scenario: panel produces findings" 'grep -q "README.md:1 | 9 |" "$t/out-$name"'
    check "$name scenario: runs in read-only bwrap jail" 'grep -qx "JUNIOR_PROBE tools=read,grep,find,ls writable=no" "$t/out-$name"'
    check "$name scenario: working tree untouched" '[ -z "$(git -C "$r" status --porcelain)" ]'
  }

  run_scenario read-only "read-only review; no edits authorized"
  run_scenario approval-gated "review is pending user approval before any edit"
else
  echo "skip ask-juniors scenarios (bwrap missing or unusable)"
fi

[ "$fail" = 0 ] && echo "PASS ask-juniors-authority"
exit "$fail"
