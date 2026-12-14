#!/usr/bin/env bash
# Offline checks for ask-juniors panel merging:
#   - SKILL.md forbids counting same-family agreement as independent proof, requires who/family
#     attribution when merging duplicates, and keeps a verified dissent visible
#   - ask-juniors.sh with fake same-family duplicate findings and a cross-family verified dissent
#     merges to 1 family (not independent proof) and preserves the repo-verified dissent
# shellcheck disable=SC2016  # check() evaluates single-quoted assertion expressions by design
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
skill=$repo/skills/ask-juniors/SKILL.md
jun=$repo/skills/ask-juniors/scripts/ask-juniors.sh
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
fail=0
check() { if eval "$2"; then :; else echo "FAIL $1"; fail=1; fi; }
trim() { local s=$1; s="${s#"${s%%[![:space:]]*}"}"; s="${s%"${s##*[![:space:]]}"}"; printf '%s' "$s"; }

# a) Contract checks on SKILL.md.
check "contract: same-family agreement is never independent proof" \
  'grep -qiE "same-family agreement[^.]*never independent proof" "$skill"'
check "contract: counts one provider/model family as 1 family" \
  'grep -qiE "provider/model family[^.]*(1 family|one family)" "$skill"'
check "contract: attributes who and provider/model family" \
  'grep -qiE "labelled by who[^.]*provider/model family" "$skill"'
check "contract: merge duplicates keeps who/family attribution" \
  'grep -qiE "merge duplicates[^.]*(who|family)" "$skill"'
check "contract: verifies each point against repo or plan even when juniors agree" \
  'grep -qiE "verify each point against the repo(sitory)? or (the )?plan" "$skill"'
check "contract: defines verified dissent from a single member" \
  'grep -qiE "verified dissent[^.]*(single|one) member[^.]*(repo-verified finding|counter-evidence)" "$skill"'
check "contract: keeps verified dissent visible" \
  'grep -qiE "verified dissent[^.]*visible" "$skill"'
check "contract: never drops verified dissent by majority vote or collapses it into duplicates" \
  'grep -qiE "never dropped by majority vote or collapsed into duplicates" "$skill"'
check "contract: Output Contract attributes who / family on Applied" \
  'grep -qE "^\*\*Applied:\*\*.*\(who / family\)" "$skill"'
check "contract: Output Contract attributes who / family on Proposed" \
  'grep -qE "^\*\*Proposed:\*\*.*\(who / family\)" "$skill"'
check "contract: Output Contract attributes who / family on Rejected" \
  'grep -qE "^\*\*Rejected:\*\*.*\(who / family\)" "$skill"'
check "contract: Output Contract has Verified dissent with who / family before Rejected" \
  'awk "/^\*\*Verified dissent:\*\*/{v=NR} /^\*\*Rejected:\*\*/{r=NR} END{exit !(v && r && v < r)}" "$skill" && grep -qE "^\*\*Verified dissent:\*\*.*\(who / family\)" "$skill"'

# b) Runnable scenario with fake backends through ask-juniors.sh.
if bwrap --ro-bind / / --tmpfs /tmp --dev /dev --proc /proc --unshare-pid --overlay-src /usr --tmp-overlay /usr true 2>/dev/null; then
  mkdir -p "$t/bin" "$t/home/.gentle-shell" "$t/empty-cfg"
  cat >"$t/bin/gentle-shell" <<'EOF'
#!/usr/bin/env bash
model=
while [ $# -gt 0 ]; do
  case $1 in
    --model) model=$2; shift ;;
  esac
  shift
done
case $model in
  familyA/model-1|familyA/model-2)
    printf 'app.sh:9 | 9 | syntax error near unexpected token | ! bash -n app.sh\n'
    ;;
  familyB/model-1)
    printf 'app.sh:1 | 9 | missing set -euo pipefail strict mode | ! grep -q "set -euo" app.sh\n'
    ;;
esac
EOF
  chmod +x "$t/bin/gentle-shell"
  printf 'familyA-1\tgs\tfamilyA/model-1\thigh\tMISSING PIECES\nfamilyA-2\tgs\tfamilyA/model-2\thigh\tEDGE CASES\nfamilyB-1\tgs\tfamilyB/model-1\thigh\tVERIFICATION\n' >"$t/pool.tsv"

  r=$t/repo
  git init -q "$r"
  printf '#!/usr/bin/env bash\necho ready\n' >"$r/app.sh"
  chmod +x "$r/app.sh"
  git -C "$r" add app.sh
  git -C "$r" -c user.email=t@example.com -c user.name=t commit -qm base
  printf 'GOAL: review app.sh for correctness gaps\n' >"$t/packet"
  rc=0
  PATH="$t/bin:$PATH" HOME="$t/home" SKILLS_CONFIG_DIR="$t/empty-cfg" CONSULT_TIMEOUT=10 \
    "$jun" --pool "$t/pool.tsv" "$t/packet" "$r" >"$t/out" 2>"$t/err" || rc=$?
  check "scenario: ask-juniors exits 0 (got $rc: $(tail -1 "$t/err"))" '[ $rc = 0 ]'
  check "scenario: raw panel output has all three members" \
    'grep -qx "=== familyA-1 (familyA/model-1) ===" "$t/out" && grep -qx "=== familyA-2 (familyA/model-2) ===" "$t/out" && grep -qx "=== familyB-1 (familyB/model-1) ===" "$t/out"'

  # Parse sections and apply the merge/attribution rules from SKILL.md.
  awk '
    /^=== / { name=$2; model=$3; gsub(/[()]/,"",model); family=model; sub(/\/.*/,"",family); next }
    / \| / { print name "\t" model "\t" family "\t" $0 }
  ' "$t/out" >"$t/findings.tsv"

  declare -A members=() fams=() checks=() locs=() whats=()
  keys=()
  while IFS=$'\t' read -r member model family line; do
    [ -n "$member" ] || continue
    IFS='|' read -r loc conf what check_cmd <<<"$line"
    loc=$(trim "$loc"); what=$(trim "$what"); check_cmd=$(trim "$check_cmd")
    key="$loc|$what"
    if [ -z "${members[$key]+x}" ]; then
      keys+=("$key")
      members[$key]=""
      fams[$key]=""
      checks[$key]="$check_cmd"
      locs[$key]="$loc"
      whats[$key]="$what"
    fi
    members[$key]="${members[$key]:+${members[$key]},}$member"
    case " ${fams[$key]} " in
      *" $family "*) ;;
      *) fams[$key]="${fams[$key]:+${fams[$key]} }$family" ;;
    esac
  done <"$t/findings.tsv"

  : >"$t/merged.txt"
  for key in "${keys[@]}"; do
    loc=${locs[$key]}
    what=${whats[$key]}
    fam_list=${fams[$key]}
    mem_list=${members[$key]}
    fam_count=$(wc -w <<<"$fam_list")
    file=${loc%%:*}
    rest=${loc#*:}
    lineno=${rest%%:*}
    line_ok=no
    if [ -f "$r/$file" ] && [[ $lineno =~ ^[0-9]+$ ]] && [ "$lineno" -ge 1 ] && [ "$lineno" -le "$(wc -l < "$r/$file")" ]; then
      line_ok=yes
    fi
    check_ok=no
    if (cd "$r" && eval "${checks[$key]}") >/dev/null 2>&1; then check_ok=yes; fi
    verified=no
    if [ "$line_ok" = yes ] && [ "$check_ok" = yes ]; then verified=yes; fi
    if [ "$fam_count" -le 1 ]; then
      proof="same-family agreement (${fam_count} family): NOT independent proof"
    else
      proof="${fam_count} families: cross-family"
    fi
    dissent=no
    if [ "$verified" = yes ]; then
      for other in "${keys[@]}"; do
        [ "$other" = "$key" ] && continue
        other_count=$(awk -F, '{print NF}' <<<"${members[$other]}")
        if [ "$other_count" -ge 2 ] && [ "${fams[$other]}" != "$fam_list" ]; then
          dissent=yes
        fi
      done
    fi
    if [ "$dissent" = yes ]; then
      printf 'verified-dissent: %s (%s) | %s | %s | verified against repo\n' "$mem_list" "$fam_list" "$loc" "$what" >>"$t/merged.txt"
    else
      printf 'duplicate: %s | members=%s | families=%s (%s) | %s | verification=%s\n' \
        "$loc" "$mem_list" "$fam_count" "$fam_list" "$proof" "$verified" >>"$t/merged.txt"
    fi
  done

  check "scenario: duplicate findings merge with who/family attribution" \
    'grep -qE "^duplicate: app\.sh:9 \| members=familyA-1,familyA-2 \| families=1 \(familyA\) \|" "$t/merged.txt"'
  check "scenario: same-family duplicate is labeled NOT independent proof" \
    'grep -qE "^duplicate: app\.sh:9 .*same-family agreement \(1 family\): NOT independent proof" "$t/merged.txt"'
  check "scenario: bogus duplicate fails repo verification despite agreement" \
    'grep -qE "^duplicate: app\.sh:9 .*verification=no" "$t/merged.txt"'
  check "scenario: single verified cross-family dissent is preserved" \
    'grep -qx "verified-dissent: familyB-1 (familyB) | app.sh:1 | missing set -euo pipefail strict mode | verified against repo" "$t/merged.txt"'
  check "scenario: dissent finding is verifiable against the temp repo" \
    '[ "$(wc -l < "$r/app.sh")" -ge 1 ] && [ "$(sed -n "1p" "$r/app.sh")" = "#!/usr/bin/env bash" ] && ! grep -q "set -euo" "$r/app.sh"'
  check "scenario: verified dissent is not collapsed into duplicates or Rejected" \
    '[ "$(grep -c "^verified-dissent:" "$t/merged.txt")" = 1 ] && ! grep "^duplicate:" "$t/merged.txt" | grep -q "familyB-1"'
else
  echo "skip ask-juniors dissent scenario (bwrap missing or unusable)"
fi

[ "$fail" = 0 ] && echo "PASS ask-juniors-dissent"
exit "$fail"
