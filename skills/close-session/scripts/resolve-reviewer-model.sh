#!/usr/bin/env bash
# Resolve a Gentle Shell reviewer agent's live model and thinking/effort setting.
# Usage: resolve-reviewer-model.sh <agent-name>
# Prints "<model> (<thinking>)" or "<model>" on stdout; exits 1 if unresolved.
set -euo pipefail
[ $# -eq 1 ] && [ -n "$1" ] || { echo "usage: resolve-reviewer-model.sh <agent-name>" >&2; exit 2; }
agent=$1
prefix=${GENTLE_SHELL_PREFIX:-$HOME/.gentle-shell}

emit() {
  local m=$1 t=${2:-}
  [ -n "$m" ] && [ "$m" != "null" ] || return 1
  if [ -n "$t" ] && [ "$t" != "null" ]; then
    printf '%s (%s)\n' "$m" "$t"
  else
    printf '%s\n' "$m"
  fi
  exit 0
}

# 1. Active profile in config/gentle-ai/profiles.json
f="$prefix/config/gentle-ai/profiles.json"
if [ -f "$f" ]; then
  m=$(jq -r --arg a "$agent" '.profiles[(.active // "current")][$a].model // empty' "$f" 2>/dev/null || true)
  t=$(jq -r --arg a "$agent" '.profiles[(.active // "current")][$a].thinking // empty' "$f" 2>/dev/null || true)
  emit "$m" "$t" || true
fi

# 2. agent/subagents.json
f="$prefix/agent/subagents.json"
if [ -f "$f" ]; then
  m=$(jq -r --arg a "$agent" '.model_profiles[$a].model // empty' "$f" 2>/dev/null || true)
  t=$(jq -r --arg a "$agent" '.model_profiles[$a].effort // empty' "$f" 2>/dev/null || true)
  emit "$m" "$t" || true
fi

# 3. config/gentle-ai/models.json (agent map; agent/models.json is a provider catalog)
f="$prefix/config/gentle-ai/models.json"
if [ -f "$f" ]; then
  m=$(jq -r --arg a "$agent" '.[$a].model // empty' "$f" 2>/dev/null || true)
  t=$(jq -r --arg a "$agent" '.[$a].thinking // empty' "$f" 2>/dev/null || true)
  emit "$m" "$t" || true
fi

# 4. Fallback: live agent frontmatter
f="$prefix/agent/agents/$agent.md"
if [ -f "$f" ]; then
  fm=$(awk 'BEGIN{n=0} /^---$/{n++; next} n==1{print} n>=2{exit}' "$f")
  m=$(printf '%s\n' "$fm" | sed -n 's/^model:[[:space:]]*//p' | head -1 | tr -d "\"'\r")
  t=$(printf '%s\n' "$fm" | sed -n 's/^thinking:[[:space:]]*//p' | head -1 | tr -d "\"'\r")
  emit "$m" "$t" || true
fi

echo "resolve-reviewer-model: could not resolve model for '$agent' under $prefix" >&2
exit 1
