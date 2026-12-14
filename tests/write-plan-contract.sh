#!/usr/bin/env bash
# T12 contract checks for write-plan bounded task cards and host-owned execution.
#   a) SKILL.md and assets/plan-template.md require all six bounded card fields
#   b) Execution Protocol states host-owned dispatch/timing, serial ordering does
#      not mandate inline execution, and no-subagent hosts run [parallel] waves
#      sequentially in topological order without enabling subagents or network
#   c) plan-template.md has a concrete sample plan with >=2 independent [parallel]
#      tasks and >=1 dependent [serial] task, a valid acyclic DAG, and disjoint
#      parallel allowed paths
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
skill=$repo/skills/write-plan/SKILL.md
template=$repo/skills/write-plan/assets/plan-template.md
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

# a) Both documents require all six bounded task-card fields.
for doc in "$skill" "$template"; do
  [ -f "$doc" ] || { fail_check "missing $(basename "$doc")"; continue; }
  label=$(basename "$doc")
  flat=$(flat_of "$doc")
  require "$label: requires task ID" '(^|[^[:alnum:]_])ID([^[:alnum:]_]|$)' "$flat"
  require "$label: requires one observable behavior" 'one observable behavior' "$flat"
  require "$label: requires Allowed paths field" 'Allowed paths' "$flat"
  require "$label: requires Dependencies field" 'Dependencies' "$flat"
  require "$label: requires Check field" '(^|[^[:alnum:]_])Check([^[:alnum:]_]|$)' "$flat"
  require "$label: requires Done when field" 'Done when' "$flat"
  require "$label: requires Stop rule field" 'Stop rule' "$flat"
done

# b) Execution Protocol carries host-owned execution semantics.
proto=$(section "$template" "Execution Protocol" | tr '\n' ' ')
if [ -z "${proto// /}" ]; then
  fail_check "template: Execution Protocol section present"
else
  pass "template: Execution Protocol section present"
fi
require "Execution Protocol: host owns dispatch and timing" \
  'host owns[^.]*dispatch and timing' "$proto"
require "Execution Protocol: serial ordering does not mandate inline execution" \
  'serial ordering does not mandate inline execution' "$proto"
require "Execution Protocol: no-subagent hosts run parallel waves sequentially" \
  'no-subagent hosts?[^.]*\[parallel\][^.]*sequential[^.]*topological' "$proto"
require "Execution Protocol: fallback avoids enabling subagents or network" \
  'without enabling subagents or network' "$proto"
forbid "Execution Protocol: no unconditional one-subagent-per-task mandate" \
  '(must|always|mandatory|required)[^.]*one subagent per task|using one subagent per task' "$proto"
forbid "Execution Protocol: no serial inline-execution mandate" \
  '\[serial\][^.]*(must|always|is|are) (run |executed )?inline' "$proto"

# c) Concrete sample plan exposes independent work and dependencies.
sample=$(section "$template" "Sample Plan")
if [ -z "${sample//[[:space:]]/}" ]; then
  fail_check "template: concrete sample plan present"
else
  pass "template: concrete sample plan present"
fi

cards=$scratch/cards.tsv
printf '%s\n' "$sample" | tr -d '*' | awk '
  BEGIN { OFS="\t"; id=""; kind=""; card_kind="" }
  function trim(s) {
    gsub(/^[ \t]+|[ \t]+$/, "", s)
    return s
  }
  function flush() {
    if (id != "") {
      paths = trim(paths)
      deps = trim(deps)
      print id, card_kind, paths, deps
    }
  }
  /^### Wave / {
    if ($0 ~ /\[parallel\]/) kind="parallel"
    else if ($0 ~ /\[serial\]/) kind="serial"
    else kind="unknown"
    next
  }
  /^[ \t]*- \[[ xX]\] T[0-9]+/ {
    flush()
    match($0, /T[0-9]+/)
    id=substr($0, RSTART, RLENGTH)
    card_kind=kind
    paths=""; deps=""
    next
  }
  id != "" && /^[ \t]*- Allowed paths:/ {
    sub(/^[ \t]*- Allowed paths:[ \t]*/, "")
    gsub(/`/, "")
    gsub(/,/, " ")
    paths=$0
    next
  }
  id != "" && /^[ \t]*- Dependencies:/ {
    sub(/^[ \t]*- Dependencies:[ \t]*/, "")
    gsub(/`/, "")
    gsub(/,/, " ")
    deps=$0
    next
  }
  END { flush() }
' >"$cards"

declare -A KIND PATHS DEPS
ids=()
while IFS=$'\t' read -r id kind paths deps; do
  [ -n "$id" ] || continue
  ids+=("$id")
  KIND[$id]=$kind
  PATHS[$id]=$paths
  DEPS[$id]=$deps
done <"$cards"

if [ "${#ids[@]}" -eq 0 ]; then
  fail_check "sample plan: parsed task cards" "$(cat "$cards")"
else
  pass "sample plan: parsed ${#ids[@]} task card(s)"
fi

fields_ok=1
for id in "${ids[@]}"; do
  case "${KIND[$id]:-}" in
    parallel|serial) ;;
    *) fields_ok=0; printf '  %s: missing or unknown [parallel]/[serial] wave\n' "$id" ;;
  esac
  [ -n "${PATHS[$id]:-}" ] || { fields_ok=0; printf '  %s: missing Allowed paths\n' "$id"; }
  [ -n "${DEPS[$id]:-}" ] || { fields_ok=0; printf '  %s: missing Dependencies\n' "$id"; }
done
if [ "$fields_ok" -eq 1 ] && [ "${#ids[@]}" -gt 0 ]; then
  pass "sample plan: every card has wave kind, Allowed paths, and Dependencies"
else
  fail_check "sample plan: every card has wave kind, Allowed paths, and Dependencies"
fi

indep=()
for id in "${ids[@]}"; do
  if [ "${KIND[$id]:-}" = parallel ] && [ "${DEPS[$id]:-}" = none ]; then
    indep+=("$id")
  fi
done
if [ "${#indep[@]}" -ge 2 ]; then
  pass "sample plan: >=2 independent [parallel] tasks (${indep[*]})"
else
  fail_check "sample plan: >=2 independent [parallel] tasks with Dependencies: none"
fi

dep_serial=0
for id in "${ids[@]}"; do
  [ "${KIND[$id]:-}" = serial ] || continue
  case "${DEPS[$id]:-}" in none|"") continue ;; esac
  refs=0
  for p in "${indep[@]}"; do
    case " ${DEPS[$id]} " in *" $p "*) refs=$((refs + 1)) ;; esac
  done
  [ "$refs" -ge 2 ] && dep_serial=1
done
if [ "$dep_serial" -eq 1 ]; then
  pass "sample plan: dependent [serial] task references independent parallel IDs"
else
  fail_check "sample plan: dependent [serial] task references independent parallel IDs"
fi

overlap=0
for ((i = 0; i < ${#ids[@]}; i++)); do
  a=${ids[$i]}
  [ "${KIND[$a]:-}" = parallel ] || continue
  for ((j = i + 1; j < ${#ids[@]}; j++)); do
    b=${ids[$j]}
    [ "${KIND[$b]:-}" = parallel ] || continue
    for pa in ${PATHS[$a]:-}; do
      for pb in ${PATHS[$b]:-}; do
        if [ "$pa" = "$pb" ]; then
          overlap=1
          printf '  parallel path overlap: %s and %s share %s\n' "$a" "$b" "$pa"
        fi
      done
    done
  done
done
if [ "$overlap" -eq 0 ] && [ "${#ids[@]}" -gt 0 ]; then
  pass "sample plan: parallel allowed paths are disjoint"
else
  fail_check "sample plan: parallel allowed paths are disjoint"
fi

dag_ok=1
for id in "${ids[@]}"; do
  deps=${DEPS[$id]:-none}
  [ "$deps" = none ] && continue
  for d in $deps; do
    if [ -z "${KIND[$d]:-}" ]; then
      dag_ok=0
      printf '  %s depends on unknown task %s\n' "$id" "$d"
    fi
  done
done

resolved=" "
remaining=${#ids[@]}
while [ "$remaining" -gt 0 ]; do
  progress=0
  for id in "${ids[@]}"; do
    case "$resolved" in *" $id "*) continue ;; esac
    deps=${DEPS[$id]:-none}
    ready=1
    if [ "$deps" != none ]; then
      for d in $deps; do
        case "$resolved" in *" $d "*) ;; *) ready=0 ;; esac
      done
    fi
    if [ "$ready" -eq 1 ]; then
      resolved="$resolved$id "
      remaining=$((remaining - 1))
      progress=1
    fi
  done
  if [ "$progress" -eq 0 ]; then
    dag_ok=0
    printf '  dependency cycle or unresolved task remains\n'
    break
  fi
done
if [ "$dag_ok" -eq 1 ] && [ "${#ids[@]}" -gt 0 ]; then
  pass "sample plan: dependency graph is acyclic with known IDs"
else
  fail_check "sample plan: dependency graph is acyclic with known IDs"
fi

if [ "$fail" -eq 0 ]; then
  printf 'OK write-plan bounded cards and host-owned execution contract\n'
fi
exit "$fail"
