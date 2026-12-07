#!/usr/bin/env bash
# Validate every skill in skills/*/:
#   - Frontmatter: name == directory, description is one quoted line <= 250 chars
#   - Relative links in SKILL.md resolve on disk
#   - disable-model-invocation in SKILL.md stays synced with agents/openai.yaml policy.allow_implicit_invocation
#   - Zero private-leak patterns across repo content
# Usage: bash tests/check-skills.sh [repo]
set -euo pipefail

repo=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
fail=0
checked=0

extract_frontmatter() {
  awk '
    NR == 1 && /^---[[:space:]]*$/ { in_fm = 1; next }
    in_fm && /^---[[:space:]]*$/ { exit }
    in_fm { print }
  ' "$1"
}

for f in "$repo"/skills/*/SKILL.md; do
  [ -f "$f" ] || continue
  skill_dir=$(dirname "$f")
  dir=$(basename "$skill_dir")
  checked=$((checked + 1))

  fm=$(extract_frontmatter "$f")
  if [ -z "$fm" ]; then
    printf 'FAIL %s: missing YAML frontmatter\n' "$dir"
    fail=1
    continue
  fi

  name=$(printf '%s\n' "$fm" | sed -n 's/^name:[[:space:]]*//p' | head -1 | tr -d '\r')
  desc=$(printf '%s\n' "$fm" | sed -n 's/^description:[[:space:]]*//p' | head -1 | tr -d '\r')
  dmi=$(printf '%s\n' "$fm" | sed -n 's/^disable-model-invocation:[[:space:]]*//p' | head -1 | tr -d '\r')

  if [ "$name" != "$dir" ]; then
    printf "FAIL %s: frontmatter name '%s' differs from directory\n" "$dir" "$name"
    fail=1
  fi

  if [[ "$desc" == \"*\" ]]; then
    inner=${desc:1:${#desc}-2}
    if [ "${#inner}" -gt 250 ]; then
      printf 'FAIL %s: description length %d exceeds 250 chars\n' "$dir" "${#inner}"
      fail=1
    fi
  else
    printf 'FAIL %s: description must be one double-quoted line\n' "$dir"
    fail=1
  fi

  # Check relative links inside SKILL.md (references/, assets/, scripts/, or ../)
  while IFS= read -r raw_link; do
    [ -n "$raw_link" ] || continue
    rel=${raw_link%%#*}
    [ -n "$rel" ] || continue
    if [ ! -e "$skill_dir/$rel" ]; then
      printf "FAIL %s: broken relative link '%s'\n" "$dir" "$rel"
      fail=1
    fi
  done < <(grep -oE '\(((references|assets|scripts)/|\.\./)[^)[:space:]]+\)' "$f" | sed 's/^(\(.*\))$/\1/' | sort -u || true)

  # Check agents/openai.yaml presence and invocation policy sync
  openai_yaml="$skill_dir/agents/openai.yaml"
  if [ ! -f "$openai_yaml" ]; then
    printf 'FAIL %s: missing agents/openai.yaml\n' "$dir"
    fail=1
  else
    allow_imp=$(sed -n 's/^[[:space:]]*allow_implicit_invocation:[[:space:]]*//p' "$openai_yaml" | head -1 | tr -d '\r')
    if [ "$dmi" = "true" ]; then
      if [ "$allow_imp" != "false" ]; then
        printf "FAIL %s: disable-model-invocation is true, but agents/openai.yaml allow_implicit_invocation is '%s' (want false)\n" "$dir" "$allow_imp"
        fail=1
      fi
    else
      if [ "$allow_imp" != "true" ]; then
        printf "FAIL %s: disable-model-invocation is not true, but agents/openai.yaml allow_implicit_invocation is '%s' (want true)\n" "$dir" "$allow_imp"
        fail=1
      fi
    fi
  fi

  # Check executable bit on shell scripts under scripts/
  for shfile in "$skill_dir"/scripts/*.sh; do
    [ -f "$shfile" ] || continue
    if [ ! -x "$shfile" ]; then
      printf 'FAIL %s: script is not executable: %s\n' "$dir" "$(basename "$shfile")"
      fail=1
    fi
  done
done

if [ "$checked" -eq 0 ]; then
  printf 'FAIL: no skills found under %s/skills\n' "$repo"
  fail=1
fi

# Zero-private-leak scan across repository files (excluding .git and this validator itself)
leak_patterns=(
  "/home/""victor"
  "DECISIONS"" #"
  "command""code"
  "opencode""-go"
  "claude""-max"
  "codex""-astra"
  "agy""2"
)

regex=""
for pat in "${leak_patterns[@]}"; do
  if [ -z "$regex" ]; then
    regex="$pat"
  else
    regex="${regex}|${pat}"
  fi
done

while IFS= read -r -d '' file; do
  case "$file" in
    "$repo/.git/"*|"$repo/tests/check-skills.sh") continue ;;
  esac
  if grep -nE -- "$regex" "$file" >/dev/null 2>&1; then
    printf 'FAIL private-leak match in %s:\n' "${file#"$repo"/}"
    grep -nE -- "$regex" "$file" >&2 || true
    fail=1
  fi
done < <(find "$repo" -path "$repo/.git" -prune -o -type f -print0)

if [ "$fail" -eq 0 ]; then
  printf 'OK %d skills: valid frontmatter, links, openai.yaml sync, and zero private leaks\n' "$checked"
fi
exit "$fail"
