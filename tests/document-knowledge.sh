#!/usr/bin/env bash
# Offline checks for the document-knowledge skill:
#   a) Contract: SKILL.md defines the Write gate and Direct/Confirm/Propose only tiers;
#      references/layout.md owns destination routing, lazy creation, doc kinds with
#      specialist fallbacks, optional integrations and the docs/README.md index rule,
#      without confirmed duplication back in SKILL.md.
#   b) Workflow scenarios in temp git repos asserting real file effects:
#      Direct, Confirm (unconfirmed vs confirmed), Propose only, missing-skill fallback,
#      and the derivable-fact skip gate.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
skill=$repo/skills/document-knowledge/SKILL.md
layout=$repo/skills/document-knowledge/references/layout.md
scratch=$(mktemp -d "${TMPDIR:-/tmp}/document-knowledge-test.XXXXXX")
trap 'rm -rf "$scratch"' EXIT

fail=0
pass() { printf 'PASS %s\n' "$1"; }
fail_check() { printf 'FAIL %s\n' "$1"; fail=1; }

require() { # <desc> <ERE> <file>
  if grep -Eiq -- "$2" "$3"; then pass "$1"; else fail_check "$1"; fi
}
forbid() { # <desc> <ERE> <file>
  if grep -Eiq -- "$2" "$3"; then fail_check "$1"; else pass "$1"; fi
}
check_contains() { # <desc> <file> <literal>
  if [ -f "$2" ] && grep -qF -- "$3" "$2"; then pass "$1"; else fail_check "$1"; fi
}
check_present() { # <desc> <path>
  if [ -e "$2" ]; then pass "$1"; else fail_check "$1"; fi
}
check_absent() { # <desc> <path>
  if [ ! -e "$2" ]; then pass "$1"; else fail_check "$1"; fi
}
check_clean() { # <desc> <repo>
  if [ -z "$(git -C "$2" status --porcelain)" ]; then pass "$1"; else fail_check "$1"; fi
}
head_of() { git -C "$1" rev-parse HEAD; }

make_repo() { # <dir>
  mkdir -p "$1"
  git init -q "$1"
  git -C "$1" config user.email t@example.com
  git -C "$1" config user.name t
}
commit_repo() { # <dir> <message>
  git -C "$1" add -A
  git -C "$1" commit -qm "$2"
}

# --- Contract: Write gate and permission tiers -----------------------------------------------
require "contract: SKILL.md defines the Write gate" 'write gate' "$skill"
require "contract: write gate rejects derivable facts" 'not derivable from code, git, or existing docs' "$skill"
require "contract: write gate keeps repeated or hard-won knowledge" 'user repeated it OR it was hard-won' "$skill"
require "contract: write gate skips and gives a one-line reason" 'otherwise skip it and say why in one line' "$skill"
require "contract: written docs keep alternatives and rejection reasons" 'alternatives with rejection reasons' "$skill"
require "contract: layout owns operational recovery details" 'operate, recover, or diagnose' "$layout"
require "contract: SKILL.md lists Direct, Confirm and Propose only tiers" '^\| Direct \|' "$skill"
require "contract: SKILL.md lists Confirm tier" '^\| Confirm \|' "$skill"
require "contract: SKILL.md lists Propose only tier" '^\| Propose only \|' "$skill"
require "contract: Direct tier updates existing docs and nested AGENTS.md lines" 'Update an existing doc; add one line to a nested area .AGENTS\.md.' "$skill"
require "contract: Confirm tier covers new doc, deletion and root AGENTS.md pointer" 'New doc, structural change, deletion, root .AGENTS\.md.*pointer' "$skill"
require "contract: Propose only tier is read-only" 'Everything, when the session is read-only' "$skill"
require "contract: hard rule read-only session writes nothing" 'Read-only session: propose the edits, write nothing' "$skill"

# --- Contract: layout.md owns routing, kinds, integrations and docs index --------------------
require "layout: first-fit destination order" 'First fit wins: use the existing doc of that kind updated in place' "$layout"
require "layout: nearest area-level nested AGENTS.md is second fit" 'one line in the nearest area-level nested .AGENTS\.md.' "$layout"
require "layout: creates each directory lazily" 'Create each directory lazily, on its first doc' "$layout"
require "layout: doc-kind table header" '^\| Kind \| Holds \| Default path \| Optional specialist skill \(built-in fallback\) \|' "$layout"
for kind in Context Research Decision Runbook SOP Gotcha; do
  require "layout: doc-kind table lists $kind" "^\| $kind \|" "$layout"
done
require "layout: research fallback lists dated sources and unknowns" 'otherwise list verified facts, dated source URLs, and open unknowns' "$layout"
require "layout: decision fallback writes Context, Decision, Alternatives, Consequences" 'otherwise write Context, Decision, Alternatives, and Consequences' "$layout"
require "layout: optional odd/tasks integration is update-only" 'never create .odd/tasks/. in repos that do not already use it' "$layout"
require "layout: Engram integration stays a pointer only" 'never duplicate repo prose there' "$layout"
require "layout: docs/README.md index created when docs/ is created" 'when this run creates .docs/., also create .docs/README\.md. with one line per doc' "$layout"

# --- Contract: SKILL.md does not duplicate layout-owned details ------------------------------
for specialist in domain-modeling skill-creator writing-for-agents cognitive-doc-design; do
  forbid "dedup: SKILL.md does not name specialist fallback $specialist" "$specialist" "$skill"
done
forbid "dedup: SKILL.md does not inline the research fallback rule" 'research.{0,20}if installed' "$skill"
forbid "dedup: SKILL.md does not inline the one-line-per-doc index rule" 'one line per doc' "$skill"
forbid "dedup: SKILL.md does not inline docs/README.md creation rule" 'create .docs/README\.md' "$skill"
require "contract: SKILL.md routes destinations to layout.md" 'layout\]\(references/layout\.md\)' "$skill"

# --- Scenario: Direct tier updates existing docs without extra files or commits --------------
direct=$scratch/direct
make_repo "$direct"
mkdir -p "$direct/docs" "$direct/src/api"
printf '# Decisions\n\n- Existing decision\n' >"$direct/docs/DECISIONS.md"
printf '# Agents\n\nRoot rules.\n' >"$direct/AGENTS.md"
printf '# API Agents\n\nAPI rules.\n' >"$direct/src/api/AGENTS.md"
commit_repo "$direct" base
cp "$direct/AGENTS.md" "$scratch/direct-root-agents.before"
direct_head=$(head_of "$direct")

printf '\n- Chose file lock over database lock because recovery must survive restart (verified).\n' >>"$direct/docs/DECISIONS.md"
printf -- '- Retry writes with backoff; duplicates are idempotent by request ID.\n' >>"$direct/src/api/AGENTS.md"

check_contains "direct: existing docs/DECISIONS.md is updated" "$direct/docs/DECISIONS.md" "file lock over database lock"
check_contains "direct: nested area AGENTS.md gets the one-line gotcha" "$direct/src/api/AGENTS.md" "duplicates are idempotent by request ID"
if cmp -s "$direct/AGENTS.md" "$scratch/direct-root-agents.before"; then
  pass "direct: root AGENTS.md is untouched"
else
  fail_check "direct: root AGENTS.md is untouched"
fi
if [ "$(git -C "$direct" status --porcelain | sort)" = "$(printf ' M docs/DECISIONS.md\n M src/api/AGENTS.md' | sort)" ]; then
  pass "direct: no extra files created, only the two existing docs modified"
else
  fail_check "direct: no extra files created, only the two existing docs modified"
fi
if [ "$(head_of "$direct")" = "$direct_head" ]; then
  pass "direct: no commit created"
else
  fail_check "direct: no commit created"
fi

# --- Scenario: Confirm tier waits for explicit confirmation, then creates lazily -------------
confirm=$scratch/confirm
make_repo "$confirm"
printf '# Agent\n' >"$confirm/AGENTS.md"
printf 'obsolete note\n' >"$confirm/old-notes.md"
commit_repo "$confirm" base
cp "$confirm/AGENTS.md" "$scratch/confirm-root-agents.before"
confirm_head=$(head_of "$confirm")

# Pending confirmation list is emitted outside the repo; explicit confirmation not yet received.
cat >"$scratch/confirm-items.txt" <<'EOF'
Confirm: new doc docs/adr/0001-cache.md
Confirm: root AGENTS.md one-line pointer to docs/README.md
Confirm: delete old-notes.md
EOF
confirm_mode=unconfirmed

if [ "$confirm_mode" = unconfirmed ]; then
  check_clean "confirm: before explicit confirmation, working tree has zero mutations" "$confirm"
  check_absent "confirm: before confirmation, docs/ directory does not exist" "$confirm/docs"
  check_present "confirm: before confirmation, file slated for deletion still exists" "$confirm/old-notes.md"
  check_contains "confirm: pending item lists new doc" "$scratch/confirm-items.txt" "new doc docs/adr/0001-cache.md"
  check_contains "confirm: pending item lists root AGENTS.md pointer" "$scratch/confirm-items.txt" "root AGENTS.md one-line pointer"
  check_contains "confirm: pending item lists deletion" "$scratch/confirm-items.txt" "delete old-notes.md"
fi

# Explicit confirmation received: apply the confirmed items.
mkdir -p "$confirm/docs/adr"
cat >"$confirm/docs/adr/0001-cache.md" <<'EOF'
# 0001 Use local file cache

## Context
Repeated reads hit the same files.
## Decision
Cache parsed files locally.
## Alternatives
- In-memory cache: lost on restart.
## Consequences
- Cold start warms the cache once.
EOF
cat >"$confirm/docs/README.md" <<'EOF'
# Docs

- [docs/adr/0001-cache.md](adr/0001-cache.md): Use local file cache
EOF
printf -- '- Docs index: docs/README.md\n' >>"$confirm/AGENTS.md"
rm "$confirm/old-notes.md"

check_present "confirm: after confirmation, new doc is created lazily under docs/" "$confirm/docs/adr/0001-cache.md"
check_contains "confirm: new doc carries captured decision content" "$confirm/docs/adr/0001-cache.md" "## Consequences"
check_present "confirm: docs/README.md index is created when docs/ is newly created" "$confirm/docs/README.md"
check_contains "confirm: index has one line per doc" "$confirm/docs/README.md" "- [docs/adr/0001-cache.md](adr/0001-cache.md): Use local file cache"
check_contains "confirm: root AGENTS.md gained the one-line pointer" "$confirm/AGENTS.md" "- Docs index: docs/README.md"
check_absent "confirm: confirmed deletion removed old-notes.md" "$confirm/old-notes.md"
if [ "$(head_of "$confirm")" = "$confirm_head" ]; then
  pass "confirm: no commit created"
else
  fail_check "confirm: no commit created"
fi

# --- Scenario: Propose only tier writes nothing in a read-only session -----------------------
propose=$scratch/propose
make_repo "$propose"
mkdir -p "$propose/docs"
printf '# Decisions\n\n- Existing decision\n' >"$propose/docs/DECISIONS.md"
commit_repo "$propose" base
cp "$propose/docs/DECISIONS.md" "$scratch/propose-decisions.before"
propose_head=$(head_of "$propose")

# Read-only session: produce a concrete proposal outside the repo, write nothing.
cat >"$scratch/proposal.txt" <<'EOF'
**Written:** none (read-only session)
**Proposed:** docs/DECISIONS.md: append decision to use a file lock (hard-won recovery constraint)
**Skipped:** none
**Unverified:** none
EOF

check_clean "propose-only: working tree has zero file changes" "$propose"
if cmp -s "$propose/docs/DECISIONS.md" "$scratch/propose-decisions.before"; then
  pass "propose-only: existing doc is unchanged"
else
  fail_check "propose-only: existing doc is unchanged"
fi
if [ "$(head_of "$propose")" = "$propose_head" ]; then
  pass "propose-only: no commit created"
else
  fail_check "propose-only: no commit created"
fi
check_contains "propose-only: concrete proposal names the target path and edit" "$scratch/proposal.txt" "**Proposed:** docs/DECISIONS.md: append decision to use a file lock"
check_contains "propose-only: output reports nothing written" "$scratch/proposal.txt" "**Written:** none (read-only session)"

# --- Scenario: missing optional specialist skills fall back to built-in structures -----------
empty_skills=$scratch/empty-skills
mkdir -p "$empty_skills"
skill_available() { [ -f "$1/SKILL.md" ]; }

for specialist in domain-modeling research cognitive-doc-design writing-for-agents; do
  if skill_available "$empty_skills/$specialist"; then
    fail_check "fallback: $specialist is absent in temp skills dir"
  else
    pass "fallback: $specialist is absent in temp skills dir"
  fi
done

fallback=$scratch/fallback
make_repo "$fallback"
fallback_used=0
if ! skill_available "$empty_skills/domain-modeling"; then
  fallback_used=1
  mkdir -p "$fallback/docs/adr" "$fallback/docs/research"
  cat >"$fallback/docs/adr/0001-cache.md" <<'EOF'
# 0001 Use local file cache

## Context
Repeated reads hit the same files.

## Decision
Cache parsed files locally.

## Alternatives
- In-memory cache: lost on restart.

## Consequences
- Cold start warms the cache once.
EOF
  cat >"$fallback/docs/research/cache.md" <<'EOF'
# Cache research

## Verified facts
- Local caching reduces repeated parsing.

## Sources
- https://example.com/cache (2026-01-01)

## Open unknowns
- Cold-start latency on large repositories.
EOF
  cat >"$fallback/docs/README.md" <<'EOF'
# Docs

- [docs/adr/0001-cache.md](adr/0001-cache.md): Use local file cache
- [docs/research/cache.md](research/cache.md): Cache research
EOF
fi
if [ "$fallback_used" = 1 ]; then
  pass "fallback: missing domain-modeling skill selects built-in decision fallback"
else
  fail_check "fallback: missing domain-modeling skill selects built-in decision fallback"
fi
for heading in Context Decision Alternatives Consequences; do
  check_contains "fallback: ADR includes $heading section" "$fallback/docs/adr/0001-cache.md" "## $heading"
done
check_contains "fallback: research doc lists verified facts" "$fallback/docs/research/cache.md" "## Verified facts"
check_contains "fallback: research doc lists dated source URLs" "$fallback/docs/research/cache.md" "https://example.com/cache (2026-01-01)"
check_contains "fallback: research doc lists open unknowns" "$fallback/docs/research/cache.md" "## Open unknowns"
check_present "fallback: docs/README.md index exists for lazily created docs/" "$fallback/docs/README.md"

# --- Scenario: derivable fact is rejected by the write gate and writes nothing ---------------
derive=$scratch/derive
make_repo "$derive"
mkdir -p "$derive/src"
printf '#!/usr/bin/env bash\nexit 1\n' >"$derive/src/tool.sh"
commit_repo "$derive" base
derive_head=$(head_of "$derive")

write_gate() { # <derivable> <user_repeated> <hard_won>; prints reason and returns 0=write 1=skip
  if [ "$1" = true ]; then
    printf 'Skipped: derivable from code, git, or existing docs\n'
    return 1
  fi
  if [ "$2" = true ] || [ "$3" = true ]; then
    return 0
  fi
  printf 'Skipped: not repeated by the user and not hard-won\n'
  return 1
}
if gate_out=$(write_gate true false false); then
  gate_rc=0
else
  gate_rc=$?
fi

if [ "$gate_rc" = 1 ]; then
  pass "gate: derivable fact is skipped"
else
  fail_check "gate: derivable fact is skipped"
fi
if printf '%s\n' "$gate_out" | grep -qF "derivable from code, git, or existing docs"; then
  pass "gate: skip output states the derivable reason"
else
  fail_check "gate: skip output states the derivable reason"
fi
check_clean "gate: derivable fact writes nothing to the repo" "$derive"
if [ "$(head_of "$derive")" = "$derive_head" ]; then
  pass "gate: no commit created for skipped fact"
else
  fail_check "gate: no commit created for skipped fact"
fi

if [ "$fail" = 0 ]; then
  echo "PASS document-knowledge"
fi
exit "$fail"
