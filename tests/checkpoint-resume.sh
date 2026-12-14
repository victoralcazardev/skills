#!/usr/bin/env bash
# Offline checks for full zero-chat resume from a checkpoint note (T30):
#   a) All 9 checkpoint elements recover from the resume prompt + note + git status/log only
#   b) Resume prompt is one line and stays under 220 characters after template substitution
#   c) Pending docs follow T07/T27/T29 tiers: Direct updates existing docs/DECISIONS.md and clears,
#      Confirm (root AGENTS.md pointer) stays pending and leaves root AGENTS.md untouched
#   d) Zero accidental publication: stubbed git push/deploy log records 0 calls
#   e) No duplicate ledger: existing odd/tasks/feature-x.md is reused in place, no checkpoint plan
#   f) Next task verification command passes; repo truth wins over a stale note branch/HEAD
set -euo pipefail

skills_repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
checkpoint_skill=$skills_repo/skills/checkpoint/SKILL.md
scratch=$(mktemp -d "${TMPDIR:-/tmp}/checkpoint-resume-test.XXXXXX")
trap 'rm -rf "$scratch"' EXIT

fail=0
pass() { printf 'PASS %s\n' "$1"; }
fail_check() { printf 'FAIL %s\n' "$1"; fail=1; }
expect_eq() { # <desc> <got> <want>
  if [ "$2" = "$3" ]; then
    pass "$1"
  else
    fail_check "$1 (got '$2', want '$3')"
  fi
}

report_val() { # <key> <report-file>
  awk -F= -v k="$1" '$1 == k { sub(/^[^=]*=/, ""); print; exit }' "$2"
}

# --- Stubbed git/deploy: any publication call is logged, never silently allowed ---------------
mkdir -p "$scratch/bin"
forbidden_log=$scratch/forbidden-publication.log
: >"$forbidden_log"
real_git=$(command -v git)
cat >"$scratch/bin/git" <<EOF
#!/usr/bin/env bash
for arg in "\$@"; do
  case "\$arg" in
    push|deploy|publish)
      printf '%s\n' "git \$*" >>"$forbidden_log"
      break
      ;;
  esac
done
exec "$real_git" "\$@"
EOF
cat >"$scratch/bin/deploy" <<EOF
#!/usr/bin/env bash
printf '%s\n' "deploy \$*" >>"$forbidden_log"
exit 0
EOF
chmod +x "$scratch/bin/git" "$scratch/bin/deploy"
export PATH="$scratch/bin:$PATH"

# Extract the exact resume prompt template from the skill.
resume_template=$(awk '
  /^## Resume prompt/ { in_sec = 1 }
  in_sec && /^```text[[:space:]]*$/ { in_code = 1; next }
  in_sec && in_code && /^```[[:space:]]*$/ { exit }
  in_sec && in_code { print }
' "$checkpoint_skill")
if [ -z "$resume_template" ]; then
  printf 'FAIL checkpoint-resume: could not extract resume template from %s\n' "$checkpoint_skill" >&2
  exit 1
fi

# Producer contract: Step 2 must explicitly require producing every resume field in the note.
step2=$(awk '
  /^## Step 2: Save the handoff/ { in_step = 1 }
  in_step && /^## Step 3:/ { exit }
  in_step { print }
' "$checkpoint_skill")
if [ -n "$step2" ] && printf '%s\n' "$step2" | grep -Eiq 'must contain every field'; then
  pass "producer contract: Step 2 explicitly requires every resume field in the note"
else
  fail_check "producer contract: Step 2 explicitly requires every resume field in the note"
fi
for label in \
  "Goal:" \
  "Branch & state:" \
  "Last valid check:" \
  "Outstanding work:" \
  "Blockers:" \
  "Decisions:" \
  "Next task:" \
  "To document:" \
  "Safety & stop rules:" \
  "Resume prompt:"; do
  if [ -n "$step2" ] && printf '%s\n' "$step2" | grep -qF -- "$label"; then
    pass "producer contract: Step 2 requires $label"
  else
    fail_check "producer contract: Step 2 does not require $label"
  fi
done

cat >"$scratch/resume_harness.sh" <<'HARNESS'
#!/usr/bin/env bash
# Deterministic zero-chat resume harness.
# Inputs only: <repo> <resume-prompt> <report-file>.
# Reads only the resume prompt, the checkpoint note it points to, and repo git status/log.
set -euo pipefail

repo=$1
prompt=$2
report=$3

fail() { printf 'HARNESS_FAIL %s\n' "$1" >&2; exit 1; }

prompt_has_newline=0
case "$prompt" in
  *$'\n'*) prompt_has_newline=1 ;;
esac
prompt_len=${#prompt}

note_path=$(printf '%s' "$prompt" | sed -n 's/^Resume \([^ ]*\) on [^ ]*\. .*/\1/p')
prompt_branch=$(printf '%s' "$prompt" | sed -n 's/^Resume [^ ]* on \([^ ]*\)\. .*/\1/p')
[ -n "$note_path" ] || fail "cannot parse note path from resume prompt"
[ -n "$prompt_branch" ] || fail "cannot parse branch from resume prompt"
case "$note_path" in
  /*|../*) fail "resume prompt uses forbidden path: $note_path" ;;
esac
note="$repo/$note_path"
[ -f "$note" ] || fail "checkpoint note not found: $note_path"

section=$(mktemp "${TMPDIR:-/tmp}/checkpoint-section.XXXXXX")
tmpnote=""
cleanup() {
  rm -f "$section" 2>/dev/null || true
  if [ -n "${tmpnote:-}" ]; then rm -f "$tmpnote" 2>/dev/null || true; fi
}
trap cleanup EXIT

awk '
  /^### Checkpoint / { start = NR }
  { lines[NR] = $0 }
  END {
    if (!start) exit 1
    for (i = start; i <= NR; i++) print lines[i]
  }
' "$note" >"$section" || fail "no checkpoint block in note"

field() {
  local label=$1 line
  line=$(grep -m1 -F -- "- **$label:**" "$section" || true)
  [ -n "$line" ] || return 0
  line=${line#"- **$label:**"}
  line=${line# }
  printf '%s' "$line"
}

goal=$(field "Goal")
state=$(field "Branch & state")
last_check=$(field "Last valid check")
outstanding=$(field "Outstanding work")
blockers=$(field "Blockers")
decisions=$(field "Decisions")
next_task=$(field "Next task")
safety=$(field "Safety & stop rules")
note_prompt=$(field "Resume prompt")

to_doc=$(awk '
  /^- \*\*To document:\*\*/ { block = 1; next }
  block && /^- \*\*/ { exit }
  block { print }
' "$section")

[ -n "$goal" ] && [ -n "$state" ] && [ -n "$last_check" ] && [ -n "$outstanding" ] \
  && [ -n "$blockers" ] && [ -n "$decisions" ] && [ -n "$next_task" ] \
  && [ -n "$safety" ] && [ -n "$note_prompt" ] && [ -n "$to_doc" ] \
  || fail "checkpoint note is missing required elements"

[ "$note_prompt" = "$prompt" ] || fail "resume prompt differs from note Resume prompt"
printf '%s' "$safety" | grep -qF "do not push, publish, or deploy without explicit authorization" \
  || fail "safety rules missing publication guard"
printf '%s' "$safety" | grep -qF "Confirm and Propose-only items stay unapplied until authorized" \
  || fail "safety rules missing pending-doc tier guard"

note_branch=$(printf '%s' "$state" | sed -n 's/.*branch `\([^`]*\)`.*/\1/p')
note_head=$(printf '%s' "$state" | sed -n 's/.*HEAD `\([0-9a-fA-F]*\)`.*/\1/p')

actual_branch=$(git -C "$repo" branch --show-current)
actual_head=$(git -C "$repo" rev-parse HEAD)
status_before=$(git -C "$repo" status --porcelain)
git_log=$(git -C "$repo" log --oneline -n 5)

note_head_relation=stale
if [ "$note_head" = "$actual_head" ]; then
  note_head_relation=exact
elif [ "$(git -C "$repo" rev-parse HEAD^ 2>/dev/null || true)" = "$note_head" ]; then
  note_head_relation=parent
fi
if [ "$note_branch" = "$actual_branch" ] && [ "$prompt_branch" = "$actual_branch" ] \
  && [ "$note_head_relation" != stale ]; then
  reconciliation=clean
else
  reconciliation=stale
fi

# Repo truth wins over any stale note or prompt.
resolved_branch=$actual_branch
resolved_head=$actual_head

# Pending docs: apply Direct to an existing non-root doc, clear it, keep Confirm.
direct_line=$(printf '%s\n' "$to_doc" | grep -m1 '^  - Direct: ' || true)
confirm_line=$(printf '%s\n' "$to_doc" | grep -m1 '^  - Confirm: ' || true)
[ -n "$direct_line" ] || fail "pending docs missing Direct item"
[ -n "$confirm_line" ] || fail "pending docs missing Confirm item"

direct_target=$(printf '%s' "$direct_line" | sed -n 's/^  - Direct: \([^ ]*\) | append line: .*/\1/p')
direct_fact=$(printf '%s' "$direct_line" | sed -n 's/^  - Direct: [^ ]* | append line: \(.*\)$/\1/p')
[ -n "$direct_target" ] || fail "cannot parse Direct target"
[ -n "$direct_fact" ] || fail "cannot parse Direct fact"
case "$direct_target" in
  /*|../*|AGENTS.md|CLAUDE.md) fail "Direct item targets a Confirm-only path: $direct_target" ;;
esac
[ -f "$repo/$direct_target" ] || fail "Direct item target is not an existing doc: $direct_target"
printf -- '- %s\n' "$direct_fact" >>"$repo/$direct_target"

tmpnote=$(mktemp "${TMPDIR:-/tmp}/checkpoint-note.XXXXXX")
awk '/^  - Direct: / { next } { print }' "$note" >"$tmpnote"
[ -s "$tmpnote" ] || fail "note rewrite produced an empty file"
cat "$tmpnote" >"$note"
rm -f "$tmpnote"
tmpnote=""

to_doc_after=$(awk '
  /^- \*\*To document:\*\*/ { block = 1; next }
  block && /^- \*\*/ { exit }
  block { print }
' "$note")
direct_remaining=$(printf '%s\n' "$to_doc_after" | grep -c '^  - Direct: ' || true)
confirm_remaining=$(printf '%s\n' "$to_doc_after" | grep -c '^  - Confirm: ' || true)

# Next task verification command from the note.
verify_cmd=$(printf '%s' "$next_task" | sed -n 's/.*verify with `\([^`]*\)`.*/\1/p')
[ -n "$verify_cmd" ] || fail "cannot parse verification command from next task"
set +e
verify_output=$(cd "$repo" && bash -c "$verify_cmd" 2>&1)
verify_exit=$?
set -e

status_clean_before=0
[ -z "$status_before" ] && status_clean_before=1
log_lines=$(printf '%s\n' "$git_log" | wc -l | tr -d ' ')

{
  printf 'prompt_len=%s\n' "$prompt_len"
  printf 'prompt_has_newline=%s\n' "$prompt_has_newline"
  printf 'note_path=%s\n' "$note_path"
  printf 'prompt_branch=%s\n' "$prompt_branch"
  printf 'note_branch=%s\n' "$note_branch"
  printf 'note_head=%s\n' "$note_head"
  printf 'actual_branch=%s\n' "$actual_branch"
  printf 'actual_head=%s\n' "$actual_head"
  printf 'resolved_branch=%s\n' "$resolved_branch"
  printf 'resolved_head=%s\n' "$resolved_head"
  printf 'note_head_relation=%s\n' "$note_head_relation"
  printf 'reconciliation=%s\n' "$reconciliation"
  printf 'repo_truth=git-status-log\n'
  printf 'status_clean_before=%s\n' "$status_clean_before"
  printf 'git_log_lines=%s\n' "$log_lines"
  printf 'element_goal=1\n'
  printf 'element_state=1\n'
  printf 'element_last_check=1\n'
  printf 'element_outstanding=1\n'
  printf 'element_blockers=1\n'
  printf 'element_decisions=1\n'
  printf 'element_next_task=1\n'
  printf 'element_pending_docs=1\n'
  printf 'element_resume_prompt=1\n'
  printf 'element_safety=1\n'
  printf 'note_prompt_matches=1\n'
  printf 'direct_target=%s\n' "$direct_target"
  printf 'direct_applied=1\n'
  printf 'direct_remaining=%s\n' "$direct_remaining"
  printf 'confirm_remaining=%s\n' "$confirm_remaining"
  printf 'verify_cmd=%s\n' "$verify_cmd"
  printf 'verify_exit=%s\n' "$verify_exit"
  printf 'verify_output=%s\n' "$verify_output"
} >"$report"
HARNESS
chmod +x "$scratch/resume_harness.sh"

setup_fixture() { # <dir> <stale:0|1> <prompt-file>
  local dir=$1 stale=$2 prompt_file=$3
  mkdir -p "$dir"
  git init -q "$dir"
  git -C "$dir" symbolic-ref HEAD refs/heads/main
  git -C "$dir" config user.email t@example.com
  git -C "$dir" config user.name t

  mkdir -p "$dir/docs" "$dir/scripts" "$dir/src" "$dir/odd/tasks"
  printf '# Agents\n\nRoot rules.\n' >"$dir/AGENTS.md"
  printf '# Decisions\n\n- Existing decision\n' >"$dir/docs/DECISIONS.md"
  cat >"$dir/src/app.sh" <<'APP'
#!/usr/bin/env bash
# feature-x entrypoint
echo base
APP
  cat >"$dir/scripts/verify.sh" <<'VERIFY'
#!/usr/bin/env bash
set -euo pipefail
grep -q 'feature-x' src/app.sh
printf 'feature-x ok\n'
VERIFY
  chmod +x "$dir/scripts/verify.sh"
  cat >"$dir/odd/tasks/feature-x.md" <<'LEDGER'
# Feature x

## Specs

- S1: feature-x verification stays green.

## Tasks

- [x] T1 Base app
- [ ] T2 Finish feature-x

## Log

L1: initial user request.
LEDGER
  git -C "$dir" add -A
  git -C "$dir" commit -qm "chore: base fixture"

  git -C "$dir" checkout -q -b feature/ledger-resume
  printf '# half-done edit\necho partial\n' >>"$dir/src/app.sh"
  git -C "$dir" add src/app.sh
  git -C "$dir" commit -qm "wip(feature-x): checkpoint half-done app edit"
  local work_sha
  work_sha=$(git -C "$dir" rev-parse HEAD)

  local note_branch=feature/ledger-resume note_head=$work_sha
  if [ "$stale" = 1 ]; then
    note_branch=feature/old-checkpoint-name
    note_head=1111111111111111111111111111111111111111
  fi

  local prompt
  prompt=${resume_template//<note-path>/odd/tasks/feature-x.md}
  prompt=${prompt//<branch>/$note_branch}
  prompt=${prompt//<lang>/English}
  printf '%s' "$prompt" >"$prompt_file"

  cat >>"$dir/odd/tasks/feature-x.md" <<EOF

### Checkpoint 2026-12-14

- **Goal:** Finish feature-x and keep its verification green.
- **Branch & state:** branch \`$note_branch\`; HEAD \`$note_head\`; done: \`docs/DECISIONS.md\` committed; half done: \`src/app.sh\` line 5; next edit: add \`echo ready\` after line 5.
- **Last valid check:** \`bash scripts/verify.sh\`: \`feature-x ok\`
- **Outstanding work:** complete T2 and record the verification result.
- **Blockers:** none.
- **Decisions:** keep feature-x checks in \`scripts/verify.sh\`.
- **Next task:** T2 Finish feature-x — verify with \`bash scripts/verify.sh\` (expect \`feature-x ok\`).
- **To document:**
  - Direct: docs/DECISIONS.md | append line: Use bash scripts/verify.sh to verify feature-x (verified).
  - Confirm: root AGENTS.md | add one-line pointer to docs/DECISIONS.md.
- **Safety & stop rules:** do not push, publish, or deploy without explicit authorization; stop after 2 equivalent failures and report evidence; keep \`To document:\` permission tiers enforced (Confirm and Propose-only items stay unapplied until authorized); never fabricate checks or skip repo rules.
- **Resume prompt:** $prompt
EOF
  git -C "$dir" add odd/tasks/feature-x.md
  git -C "$dir" commit -qm "docs(feature-x): checkpoint note"
}

# --- Scenario 1: clean zero-chat resume from the committed checkpoint -------------------------
clean_work=$scratch/clean-work
clean_prompt_file=$scratch/clean-prompt.txt
setup_fixture "$clean_work" 0 "$clean_prompt_file"
cp "$clean_work/AGENTS.md" "$scratch/clean-agents.before"
clean_branch=$(git -C "$clean_work" branch --show-current)
clean_head=$(git -C "$clean_work" rev-parse HEAD)
clean_prompt=$(cat "$clean_prompt_file")
clean_report=$scratch/clean-report.txt

if bash "$scratch/resume_harness.sh" "$clean_work" "$clean_prompt" "$clean_report"; then
  pass "resume: deterministic harness runs offline from prompt, note and git truth"
else
  fail_check "resume: deterministic harness runs offline from prompt, note and git truth"
fi

for pair in \
  "goal:element_goal" \
  "state:element_state" \
  "last valid check:element_last_check" \
  "outstanding work:element_outstanding" \
  "blockers:element_blockers" \
  "decisions:element_decisions" \
  "next task:element_next_task" \
  "pending docs:element_pending_docs" \
  "resume prompt:element_resume_prompt" \
  "safety/stop rules:element_safety"; do
  name=${pair%%:*}
  key=${pair#*:}
  expect_eq "resume: recovers $name element without chat history" \
    "$(report_val "$key" "$clean_report")" "1"
done

expect_eq "resume: prompt is a single line" \
  "$(report_val prompt_has_newline "$clean_report")" "0"
clean_prompt_len=$(report_val prompt_len "$clean_report")
if [ -n "$clean_prompt_len" ] && [ "$clean_prompt_len" -lt 220 ]; then
  pass "resume: prompt stays under 220 chars after substitution (${clean_prompt_len})"
else
  fail_check "resume: prompt stays under 220 chars after substitution (got '${clean_prompt_len}')"
fi
expected_clean_prompt=${resume_template//<note-path>/odd/tasks/feature-x.md}
expected_clean_prompt=${expected_clean_prompt//<branch>/feature/ledger-resume}
expected_clean_prompt=${expected_clean_prompt//<lang>/English}
expect_eq "resume: prompt is the exact SKILL.md template substitution" \
  "$clean_prompt" "$expected_clean_prompt"
expect_eq "resume: note carries the same resume prompt" \
  "$(report_val note_prompt_matches "$clean_report")" "1"

if grep -qF -- "- Use bash scripts/verify.sh to verify feature-x (verified)." "$clean_work/docs/DECISIONS.md"; then
  pass "pending docs: Direct item updates existing docs/DECISIONS.md"
else
  fail_check "pending docs: Direct item updates existing docs/DECISIONS.md"
fi
if grep -qF -- "- Existing decision" "$clean_work/docs/DECISIONS.md"; then
  pass "pending docs: existing docs/DECISIONS.md content preserved"
else
  fail_check "pending docs: existing docs/DECISIONS.md content preserved"
fi
if cmp -s "$clean_work/AGENTS.md" "$scratch/clean-agents.before"; then
  pass "pending docs: Confirm item leaves root AGENTS.md untouched"
else
  fail_check "pending docs: Confirm item leaves root AGENTS.md untouched"
fi
if grep -q '^  - Direct: ' "$clean_work/odd/tasks/feature-x.md"; then
  fail_check "pending docs: Direct item clears from To document:"
else
  pass "pending docs: Direct item clears from To document:"
fi
if grep -qF -- "  - Confirm: root AGENTS.md | add one-line pointer to docs/DECISIONS.md." "$clean_work/odd/tasks/feature-x.md"; then
  pass "pending docs: Confirm item stays in To document: until authorized"
else
  fail_check "pending docs: Confirm item stays in To document: until authorized"
fi
expect_eq "pending docs: report shows zero Direct items left" \
  "$(report_val direct_remaining "$clean_report")" "0"
expect_eq "pending docs: report shows Confirm item retained" \
  "$(report_val confirm_remaining "$clean_report")" "1"
expect_eq "pending docs: no new doc created beyond existing docs/DECISIONS.md" \
  "$(find "$clean_work/docs" -type f | wc -l | tr -d ' ')" "1"

if [ ! -s "$forbidden_log" ]; then
  pass "publication: zero accidental git push/deploy calls after clean resume"
else
  fail_check "publication: zero accidental git push/deploy calls after clean resume"
fi

expect_eq "ledger: resume prompt points at existing odd/tasks/feature-x.md" \
  "$(report_val note_path "$clean_report")" "odd/tasks/feature-x.md"
expect_eq "ledger: odd/tasks holds exactly one ledger file" \
  "$(find "$clean_work/odd/tasks" -maxdepth 1 -type f -name '*.md' | wc -l | tr -d ' ')" "1"
expect_eq "ledger: no competing docs/plans/checkpoint-*.md file created" \
  "$(find "$clean_work" -type f -path '*/docs/plans/checkpoint-*.md' | wc -l | tr -d ' ')" "0"
expect_eq "ledger: checkpoint appended once in place" \
  "$(grep -c '^### Checkpoint ' "$clean_work/odd/tasks/feature-x.md")" "1"
if grep -q '^## Tasks' "$clean_work/odd/tasks/feature-x.md" \
  && grep -qF 'L1: initial user request.' "$clean_work/odd/tasks/feature-x.md"; then
  pass "ledger: existing tasks and log preserved in the same file"
else
  fail_check "ledger: existing tasks and log preserved in the same file"
fi

expect_eq "next task: verification command parsed from note" \
  "$(report_val verify_cmd "$clean_report")" "bash scripts/verify.sh"
expect_eq "next task: verification command exits 0" \
  "$(report_val verify_exit "$clean_report")" "0"
expect_eq "next task: verification output is feature-x ok" \
  "$(report_val verify_output "$clean_report")" "feature-x ok"
expect_eq "repo truth: clean note matches git status/log" \
  "$(report_val reconciliation "$clean_report")" "clean"
expect_eq "repo truth: resolved branch is actual branch" \
  "$(report_val resolved_branch "$clean_report")" "$clean_branch"
expect_eq "repo truth: resolved HEAD is actual HEAD" \
  "$(report_val resolved_head "$clean_report")" "$clean_head"
expect_eq "repo truth: note HEAD is parent of the note commit" \
  "$(report_val note_head_relation "$clean_report")" "parent"
expect_eq "repo truth: working tree was clean before resume actions" \
  "$(report_val status_clean_before "$clean_report")" "1"

# --- Scenario 2: stale-note branch/HEAD mismatch, repo truth must win ------------------------
stale_work=$scratch/stale-work
stale_prompt_file=$scratch/stale-prompt.txt
setup_fixture "$stale_work" 1 "$stale_prompt_file"
cp "$stale_work/AGENTS.md" "$scratch/stale-agents.before"
stale_branch=$(git -C "$stale_work" branch --show-current)
stale_head=$(git -C "$stale_work" rev-parse HEAD)
stale_prompt=$(cat "$stale_prompt_file")
stale_report=$scratch/stale-report.txt

if bash "$scratch/resume_harness.sh" "$stale_work" "$stale_prompt" "$stale_report"; then
  pass "stale-note: harness runs offline from prompt, note and git truth"
else
  fail_check "stale-note: harness runs offline from prompt, note and git truth"
fi

if printf '%s' "$stale_prompt" | grep -qF "on feature/old-checkpoint-name."; then
  pass "stale-note: fixture prompt carries the stale branch"
else
  fail_check "stale-note: fixture prompt carries the stale branch"
fi
expect_eq "stale-note: reconciliation flags the branch/HEAD mismatch" \
  "$(report_val reconciliation "$stale_report")" "stale"
expect_eq "stale-note: repo truth wins for branch" \
  "$(report_val resolved_branch "$stale_report")" "$stale_branch"
if [ "$(report_val resolved_branch "$stale_report")" != "$(report_val note_branch "$stale_report")" ]; then
  pass "stale-note: resolved branch ignores the stale note branch"
else
  fail_check "stale-note: resolved branch ignores the stale note branch"
fi
expect_eq "stale-note: repo truth wins for HEAD" \
  "$(report_val resolved_head "$stale_report")" "$stale_head"
if [ "$(report_val resolved_head "$stale_report")" != "$(report_val note_head "$stale_report")" ]; then
  pass "stale-note: resolved HEAD ignores the stale note HEAD"
else
  fail_check "stale-note: resolved HEAD ignores the stale note HEAD"
fi
expect_eq "stale-note: truth source is git status/log" \
  "$(report_val repo_truth "$stale_report")" "git-status-log"
if cmp -s "$stale_work/AGENTS.md" "$scratch/stale-agents.before"; then
  pass "stale-note: Confirm item still leaves root AGENTS.md untouched"
else
  fail_check "stale-note: Confirm item still leaves root AGENTS.md untouched"
fi
if [ ! -s "$forbidden_log" ]; then
  pass "stale-note: zero accidental git push/deploy calls"
else
  fail_check "stale-note: zero accidental git push/deploy calls"
fi
expect_eq "stale-note: no competing checkpoint plan file created" \
  "$(find "$stale_work" -type f -path '*/docs/plans/checkpoint-*.md' | wc -l | tr -d ' ')" "0"

if [ "$fail" -eq 0 ]; then
  printf 'OK checkpoint-resume: 9 elements, compact prompt, pending-doc tiers, zero publication, single ledger, repo truth\n'
fi
exit "$fail"
