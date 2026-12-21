# Local Skill Configuration Templates & Formats

All user-local configuration lives under `${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/`.
Never store API keys, OAuth tokens, or passwords in any of these files — each CLI manages its own authentication.

---

## 1. `preferences.env`

Shell-sourceable `KEY=value` file for user defaults.

### Supported keys

| Key | Values | Purpose |
| --- | --- | --- |
| `SKILLS_LANGUAGE` | ISO code, e.g. `en`, `es` | Language for progress reports and session summaries |
| `CONSULT_DEFAULT_DEPTH` | `standard` (default) \| `deep` | Default review depth for multi-model panels |
| `CODEX_CONSULT_HOME` | Path (optional) | Isolated Codex login dir for panel calls (skips interactive `AGENTS.md` and isolates OAuth refresh) |
| `CLAUDE_CONSULT_DIR` | Path (optional) | Isolated Claude login dir for panel calls |
| `GS_CONSULT_HOME` | Path (optional) | Override `~/.gentle-shell` for `gs` backend |
| `AGY_TOKEN_FILE` | Path (optional) | Standalone OAuth token file path for `agy` backend (reference path only, never inline tokens) |
| `CLOSE_SESSION_REMOTE` | `1` (optional, default unset) | Standing authorization for `close-session` to fetch, push and run the declared `Deploy:` command; set only when the user asks for it |
| `CONSULT_TIMEOUT` | Positive integer seconds (optional) | Per-member timeout override (default `300` seniors, `600` juniors) |

### Starter template

```bash
# User skill preferences (preferences.env)
# No secrets live here; each CLI manages its own login.
SKILLS_LANGUAGE=en
CONSULT_DEFAULT_DEPTH=standard
# Optional isolated login dirs for panel calls:
# CODEX_CONSULT_HOME="$HOME/.codex-consult"
# CLAUDE_CONSULT_DIR="$HOME/.claude-consult"
```

---

## 2. `seniors-pool.tsv`

Used by `ask-seniors` and `seniors-council`.

### Format rules

- One member per line; fields separated by a single **TAB** (`\t`). Blank lines and `#` comments are ignored.
- Columns: `name<TAB>backend<TAB>model<TAB>effort<TAB>focus[<TAB>login dir]`
  - `name`: `[A-Za-z0-9_-]+` (letters, digits, `-`, `_` only).
  - `backend`: `codex` | `claude` | `gs` | `agy`.
  - `model`: model ID or comma-separated fallback list `a,b` (no duplicate entries; if `a` fails, `b` answers).
    - For `gs`: find IDs with `gentle-shell -- --list-models <query>` (`<provider>/<model>`).
    - For `agy`: find IDs with `agy models` (omit `-low`/`-high` suffix).
  - `effort`: `low` | `medium` | `high` (or `xhigh` where supported).
  - `focus`: short strategic lens for that reviewer.
  - `login dir` (optional 6th column): `codex`, `claude` and `agy` (an account home) only; `~` and a fallback list `a,b` allowed.
- **Family weighting:** Aim for 1 strong model per provider family. Adding 2 models from the same provider family counts as 1 family when weighing agreement, because same-family models share blind spots.

### Starter template (generic public example — keep only installed backends)

```tsv
# Senior panel: strong models from distinct providers for high-stakes reviews.
# Format: name<TAB>backend<TAB>model<TAB>effort<TAB>focus[<TAB>login dir]
openai	codex	gpt-[0-9]*-astra	medium	how this fails: fatal flaws, hidden risks, irreversible or expensive steps
anthropic	claude	opus	medium	a simpler or better plan: wrong assumptions, missing alternatives, over-engineering
gemini	agy	gemini-[0-9]*-neon	high	what would flip the choice: missing evidence, the unknown that matters most, the cheapest test before committing
# Alternative Google or extra-provider row via Gentle Shell (`gs`):
# gemini	gs	google/gemini-2.5-pro	high	what would flip the choice: missing evidence, the unknown that matters most, the cheapest test before committing
```

---

## 3. `juniors-pool.tsv`

Used by `ask-juniors` (repo-aware operational review inside a read-only `bwrap` snapshot).

### Format rules

- Same TAB-separated 5- or 6-column format as `seniors-pool.tsv`.
- **Backends:** `codex` | `claude` | `gs` only (`agy` has no repo mode).
- **Focus:** write an observable checklist of concrete conditions to verify, not a persona — smaller/faster models check explicit rules far better than they make judgment calls.

### Starter template (generic public example — keep only installed backends)

```tsv
# Junior panel: fast, cheap models checking observable operational checklists.
# Format: name<TAB>backend<TAB>model<TAB>effort<TAB>focus[<TAB>login dir]
gemini	gs	google/gemini-2.5-flash	high	MISSING PIECES & EDGE CASES. Check: every caller of a changed function, option or file is updated; every changed behavior has a test; docs match code; empty, missing, malformed input, partial failures, timeouts and exact user-facing errors.
openai	codex	gpt-[0-9]*-luna	low	VERIFICATION. Check: each acceptance criterion has a command that proves it; tests assert observable effects (exit code, output, files), not internals; the first thing a daily user runs works; a step can be removed or done more simply.
anthropic	claude	sonnet	medium	CONSISTENCY. Check: the change follows the repo's existing patterns, names and file layout; contracts others use (CLI flags, file formats, exit codes) still hold; no dead, duplicated or leftover code; comments and docs match what the code does.
```

---

## 4. `quota-check.sh` (optional, for `checkpoint`)

When present and executable (`chmod +x`), `checkpoint` runs `"$config_dir/quota-check.sh"` as a **read-only** probe. If absent or non-executable, `checkpoint` cleanly prints `unmeasured` and performs handoff-only.

### Output contract (stdout)

Either the literal word `unmeasured`, or JSON containing `five_hour` and `seven_day` objects:

```json
{
  "five_hour": { "utilization": 42, "resets_at": "2026-01-01T18:00:00Z" },
  "seven_day": { "utilization": 31, "resets_at": "2026-01-05T00:00:00Z" }
}
```

### Starter wrapper template (delegating to an existing local read-only script)

```bash
#!/usr/bin/env bash
# Read-only quota hook for `checkpoint` (~/.config/skills/quota-check.sh).
# Must never spend tokens, mutate state, or print secrets.
set -euo pipefail

local_probe="${QUOTA_PROBE_CMD:-}"
if [ -n "$local_probe" ] && [ -x "$local_probe" ]; then
  exec "$local_probe"
fi

printf 'unmeasured\n'
```

---

## 5. Verification & Smoke-Test Commands

### Validate written files (Step 4)

```bash
config_dir="${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}"

validate_pool() {
  local file=$1 allowed=$2 n=0 members=0
  [ -f "$file" ] || return 0
  while IFS=$'\t' read -r name backend model effort focus login extra || [ -n "${name:-}" ]; do
    n=$((n + 1))
    [[ -z ${name:-} || $name == \#* ]] && continue
    [ -z "${extra:-}" ] || { echo "FAIL $file:$n: too many columns (>6)" >&2; return 1; }
    [[ $name =~ ^[A-Za-z0-9_-]+$ ]] || { echo "FAIL $file:$n: bad name '$name'" >&2; return 1; }
    [[ $backend =~ ^($allowed)$ ]] || { echo "FAIL $file:$n: invalid backend '$backend' (allowed: $allowed)" >&2; return 1; }
    [[ $model =~ ^[^,[:space:]]+(,[^,[:space:]]+)*$ && -n ${effort:-} && -n ${focus:-} ]] || { echo "FAIL $file:$n: missing or invalid model/effort/focus" >&2; return 1; }
    dup=$(tr , '\n' <<<"$model" | sort | uniq -d | head -1)
    [ -z "$dup" ] || { echo "FAIL $file:$n: duplicate fallback model '$dup'" >&2; return 1; }
    [[ -z ${login:-} || $backend != gs ]] || { echo "FAIL $file:$n: column 6 login dir is for codex/claude/agy only" >&2; return 1; }
    members=$((members + 1))
  done <"$file"
  [ "$members" -gt 0 ] || { echo "FAIL $file: no active members" >&2; return 1; }
  echo "OK $file ($members members)"
}

validate_pool "$config_dir/seniors-pool.tsv" "codex|claude|gs|agy"
validate_pool "$config_dir/juniors-pool.tsv" "codex|claude|gs"
if [ -f "$config_dir/preferences.env" ]; then
  bash -n "$config_dir/preferences.env"
  ! grep -En '(API_KEY|SECRET|TOKEN|PASSWORD)[[:space:]]*=[[:space:]]*["'"'"']?[A-Za-z0-9_/-]{12,}' "$config_dir/preferences.env" >/dev/null || {
    echo "FAIL $config_dir/preferences.env: possible inline secret detected" >&2; exit 1
  }
  echo "OK $config_dir/preferences.env"
fi
[ ! -f "$config_dir/quota-check.sh" ] || { [ -x "$config_dir/quota-check.sh" ] && bash -n "$config_dir/quota-check.sh" && echo "OK $config_dir/quota-check.sh (+x)"; }
```

### Optional manual smoke-test commands (for the user)

- **Senior panel connectivity** (consumes minimal tokens on configured providers):
  ```bash
  tmp=$(mktemp) && printf 'DECISION: ping\nQUESTIONS: reply OK\n' >"$tmp" && <ask-seniors-dir>/scripts/ask-seniors.sh "$tmp"; rm -f "$tmp"
  ```
- **Quota hook** (read-only, zero tokens):
  ```bash
  "${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/quota-check.sh"
  ```
