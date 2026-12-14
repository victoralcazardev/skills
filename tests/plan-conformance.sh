#!/usr/bin/env bash
# T16 conformance: write-plan and improve-plan must share one plan contract.
#   a) Both assets carry the same bounded card fields, execution semantics,
#      integration barrier, no-subagent fallback, and <220-char handoffs.
#   b) A deterministic simulator runs the template sample plan and an
#      improve-plan-format pass of the same plan in subagent-capable and
#      no-subagent host modes, asserting equivalent dependency satisfaction
#      and final state with zero subagents/network on no-subagent hosts.
#   c) Negative mutations of the protocol and card fields are rejected.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
template=$repo/skills/write-plan/assets/plan-template.md
output=$repo/skills/improve-plan/assets/output.md
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
fail=0

pass() { printf 'PASS %s\n' "$1"; }
fail_check() { printf 'FAIL %s\n' "$1"; fail=1; }

extract_protocol() { # <asset> <out>
  awk '
    /^## Execution Protocol[[:space:]]*$/ { on = 1; next }
    on && /^## / { exit }
    on && /^```/ { next }
    on { print }
  ' "$1" >"$2"
}

card_region() { # <template|improve> <asset> <out>
  if [ "$1" = template ]; then
    grep -i 'Bounded task cards' "$2" >"$3" || true
  else
    awk '
      /Format the plan with the bounded task-card contract:/ { on = 1 }
      on && /^## Changes[[:space:]]*$/ { exit }
      on { print }
    ' "$2" >"$3"
  fi
}

check_protocol_file() { # <protocol-file>; prints violations; returns 1 on any
  local file=$1 flat bad=0 i
  flat=$(tr '\n' ' ' <"$file")
  local -a descs patterns
  descs=(
    "host owns dispatch and timing"
    "serial ordering does not mandate inline execution"
    "disjoint [parallel] Allowed paths"
    "dependency ordering rule"
    "integration barrier before dependent waves"
    "integration barrier inspects diffs and reruns checks"
    "stop after 2 equivalent failures"
    "no-subagent hosts run [parallel] sequentially in topological order"
    "no-subagent fallback enables no subagents or network"
    "visible progress update hard gate"
  )
  patterns=(
    'host owns[^.]*dispatch and timing'
    'serial ordering does not mandate inline execution'
    '\[parallel\][^.]*disjoint[^.]*Allowed paths|disjoint[^.]*Allowed paths[^.]*\[parallel\]'
    'start a task only after every id in its .?dependencies.? is complete'
    'before starting any dependent wave[^.]*inspect[^.]*diff[^.]*rerun[^.]*check'
    'integration barrier'
    'stop after 2 equivalent failures'
    'no-subagent hosts?[^.]*\[parallel\][^.]*sequential[^.]*topological'
    'without enabling subagents or network'
    'mandatory visible progress update \(hard gate\)'
  )
  for i in "${!patterns[@]}"; do
    if ! printf '%s\n' "$flat" | grep -Eiq -- "${patterns[$i]}"; then
      printf 'missing: %s\n' "${descs[$i]}"
      bad=1
    fi
  done

  # Contradictions: no unconditional subagent mandate, no serial inline mandate.
  local -a forbid_descs forbid_patterns
  forbid_descs=(
    "unconditional subagent-per-task mandate"
    "serial inline-execution mandate"
  )
  forbid_patterns=(
    '(must|always|mandatory|required)[^.]*one subagent per task|(must|always|mandatory|required)[^.]*dispatch (a )?subagent per task|using one subagent per task'
    '\[serial\][^.]*(must|always|is|are) (run |executed )?inline'
  )
  for i in "${!forbid_patterns[@]}"; do
    if printf '%s\n' "$flat" | grep -Eiq -- "${forbid_patterns[$i]}"; then
      printf 'contradicts contract: %s\n' "${forbid_descs[$i]}"
      bad=1
    fi
  done
  return "$bad"
}

card_field_signature() { # <card-region-file>; prints canonical signature or partial
  local file=$1 flat sig=()
  flat=$(tr '\n' ' ' <"$file")
  if printf '%s\n' "$flat" | grep -Eiq 'one observable behavior' &&
    printf '%s\n' "$flat" | grep -Eiq '(^|[^[:alnum:]_])(ID|N\.)([^[:alnum:]_]|$)|numbered'; then
    sig+=("ID+one observable behavior")
  fi
  local f
  for f in "Allowed paths" "Dependencies" "Check" "Done when" "Stop rule"; do
    if printf '%s\n' "$flat" | grep -Fiq -- "$f"; then
      sig+=("$f")
    fi
  done
  local IFS='|'
  printf '%s\n' "${sig[*]}"
}

# Extract and compare protocol + bounded-card contract from both assets.
extract_protocol "$template" "$scratch/template.protocol"
extract_protocol "$output" "$scratch/improve.protocol"
card_region template "$template" "$scratch/template.cards"
card_region improve "$output" "$scratch/improve.cards"

for pair in "write-plan:$scratch/template.protocol:$scratch/template.cards" \
  "improve-plan:$scratch/improve.protocol:$scratch/improve.cards"; do
  name=${pair%%:*}
  rest=${pair#*:}
  proto=${rest%%:*}
  cards=${rest#*:}

  if [ -s "$proto" ]; then
    pass "$name: Execution Protocol extracted"
  else
    fail_check "$name: Execution Protocol missing"
  fi

  violations=$(check_protocol_file "$proto" || true)
  if [ -z "$violations" ]; then
    pass "$name: Execution Protocol satisfies shared execution semantics"
  else
    fail_check "$name: Execution Protocol semantics incomplete"
    printf '%s\n' "$violations" | sed 's/^/  /'
  fi

  sig=$(card_field_signature "$cards")
  expected='ID+one observable behavior|Allowed paths|Dependencies|Check|Done when|Stop rule'
  if [ "$sig" = "$expected" ]; then
    pass "$name: bounded card field set is the shared 6-field set"
  else
    fail_check "$name: bounded card field set differs (got '$sig')"
  fi
done

if [ "$(card_field_signature "$scratch/template.cards")" = "$(card_field_signature "$scratch/improve.cards")" ]; then
  pass "shared bounded card contract matches across both assets"
else
  fail_check "bounded card contracts differ across assets"
fi

# Handoff rules and prompt templates must match across both assets.
extract_handoffs() { # <asset> <out-prefix>
  awk -v prefix="$2" '
    /With `\/goal`/ { mode = "goal"; next }
    /Plain \/ without `\/goal`/ { mode = "plain"; next }
    mode != "" && /^```text/ { inblock = 1; next }
    inblock && /^```/ { inblock = 0; mode = ""; next }
    inblock { print > (prefix "-" mode ".txt") }
  ' "$1"
}

extract_handoffs "$template" "$scratch/template.handoff"
extract_handoffs "$output" "$scratch/improve.handoff"

for pair in "write-plan:$template:$scratch/template.handoff" "improve-plan:$output:$scratch/improve.handoff"; do
  name=${pair%%:*}
  rest=${pair#*:}
  asset=${rest%%:*}
  prefix=${rest#*:}
  flat=$(tr '\n' ' ' <"$asset")
  if printf '%s\n' "$flat" | grep -Eiq 'one single line and `<220. chars|single line and .*<220'; then
    pass "$name: handoff rule requires single line and <220 chars"
  else
    fail_check "$name: handoff rule missing single-line <220-char requirement"
  fi
  if printf '%s\n' "$flat" | grep -Fq '/goal' && printf '%s\n' "$flat" | grep -Fq 'Plain / without'; then
    pass "$name: both /goal and plain handoffs present"
  else
    fail_check "$name: missing /goal or plain handoff template"
  fi
  for mode in goal plain; do
    hf="$prefix-$mode.txt"
    if [ ! -s "$hf" ]; then
      fail_check "$name: extracted $mode handoff template"
      continue
    fi
    lines=$(wc -l <"$hf" | tr -d ' ')
    text=$(cat "$hf")
    if [ "$lines" -eq 1 ] && [ "${#text}" -lt 220 ]; then
      pass "$name: $mode handoff is one line <220 chars (${#text})"
    else
      fail_check "$name: $mode handoff invalid (lines=$lines chars=${#text})"
    fi
    if [ "$lines" -eq 1 ] && [ "${#text}" -le 135 ]; then
      pass "$name: $mode raw handoff <=135 chars margin (${#text})"
    else
      fail_check "$name: $mode raw handoff too long for path margin (chars=${#text}, max 135)"
    fi
    if printf '%s\n' "$text" | grep -Eiq 'AGENTS\.md|CLAUDE\.md|git status|disjoint|topological|integration barrier|without enabling subagents|network access|(^|[[:space:]])/(home|Users|var|tmp|etc)/'; then
      fail_check "$name: $mode handoff embeds Execution Protocol rules or absolute paths"
    else
      pass "$name: $mode handoff keeps protocol inside the plan"
    fi
    plan_path="docs/plans/skills-orchestration-and-multi-repo-handoff-hardening.md"
    substituted=${text//docs\/plans\/<slug>.md/$plan_path}
    substituted=${substituted//<lang>/Spanish}
    substituted75=${text//docs\/plans\/<slug>.md/docs\/plans\/skills-orchestration-and-multi-repo-handoff-hardening-longname.md}
    substituted75=${substituted75//<lang>/Spanish}
    if printf '%s' "$substituted" | grep -q '<slug>\|<lang>'; then
      fail_check "$name: $mode handoff has unsubstituted placeholder"
    elif [ "$(printf '%s' "$substituted" | wc -l | tr -d ' ')" -eq 0 ] &&
      [ "${#substituted}" -lt 220 ] && [ "$(printf '%s' "$substituted75" | wc -l | tr -d ' ')" -eq 0 ] &&
      [ "${#substituted75}" -lt 220 ]; then
      pass "$name: $mode handoff after substitution is single-line <220 chars (${#substituted}/${#substituted75})"
    else
      fail_check "$name: $mode handoff after substitution invalid (chars=${#substituted}/${#substituted75})"
    fi
  done
done

if cmp -s "$scratch/template.handoff-goal.txt" "$scratch/improve.handoff-goal.txt" &&
  cmp -s "$scratch/template.handoff-plain.txt" "$scratch/improve.handoff-plain.txt"; then
  pass "handoff prompt templates match across both assets"
else
  fail_check "handoff prompt templates differ across assets"
fi

# b) Deterministic execution simulator over the sample plan and its improved pass.
if python3 - "$template" "$output" "$scratch" <<'PY'
import copy
import re
import sys

template_path, output_path, scratch = sys.argv[1:4]
template_text = open(template_path, encoding="utf-8").read()
output_text = open(output_path, encoding="utf-8").read()
failures = []


def check(cond, msg):
    if cond:
        print(f"PASS {msg}")
    else:
        print(f"FAIL {msg}")
        failures.append(msg)


def section(text, heading):
    out, on = [], False
    for line in text.splitlines():
        if line.startswith("## "):
            if on:
                break
            if line[3:].strip() == heading:
                on = True
                continue
        if on:
            out.append(line)
    return "\n".join(out)


def extract_improve_protocol(text):
    lines = text.splitlines()
    marker = "## Embedded `## Execution Protocol` block"
    start = next(i for i, l in enumerate(lines) if l.startswith(marker))
    begin = next(i for i in range(start + 1, len(lines)) if lines[i].strip() == "## Execution Protocol")
    out = []
    for line in lines[begin:]:
        if line.strip() == "```":
            break
        out.append(line)
    return "\n".join(out)


WAVE_RE = re.compile(r"^###\s+Wave\s+(\d+)\s+`\[(parallel|serial)\]`(.*)$")
CARD_RE = re.compile(r"^- \[[ xX]\] \*\*(T\d+)(?:\.|[ \t]+[—–-])[ \t]*(.+?)\*\*(.*)$")
FIELD_RE = re.compile(r"^\s+-\s+([^:]+):\s*(.*)$")


def clean(value):
    return value.replace("`", "").replace("*", "").strip()


def parse_paths(raw):
    return [clean(p) for p in raw.split(",") if clean(p)]


def parse_deps(raw):
    value = clean(raw)
    if value.lower() == "none":
        return []
    return [x for x in re.split(r"[,\s]+", value) if x]


def parse_plan(text):
    waves, tasks = [], []
    wave = None
    task = None
    for line in text.splitlines():
        m = WAVE_RE.match(line)
        if m:
            wave = {"index": int(m.group(1)), "kind": m.group(2), "tasks": []}
            waves.append(wave)
            task = None
            continue
        m = CARD_RE.match(line)
        if m:
            task = {
                "id": m.group(1),
                "behavior": clean(m.group(2)),
                "fields": {},
                "wave": wave,
            }
            rest = m.group(3).strip()
            if rest.startswith("|"):
                for part in rest.lstrip("|").split("|"):
                    if ":" in part:
                        key, value = part.split(":", 1)
                        task["fields"][key.strip().lower()] = value.strip()
            tasks.append(task)
            if wave is not None:
                wave["tasks"].append(task)
            continue
        m = FIELD_RE.match(line)
        if m and task is not None:
            task["fields"][m.group(1).strip().lower()] = m.group(2).strip()
    return {"waves": waves, "tasks": tasks}


def validate_plan(plan, label):
    ids = [t["id"] for t in plan["tasks"]]
    check(len(ids) > 0, f"{label}: parsed task cards")
    check(len(ids) == len(set(ids)), f"{label}: unique task IDs")
    id_set = set(ids)
    required = ["allowed paths", "dependencies", "check", "done when", "stop rule"]
    fields_ok = True
    for task in plan["tasks"]:
        if not task["behavior"]:
            fields_ok = False
        for key in required:
            if not task["fields"].get(key, "").strip():
                fields_ok = False
        if task["wave"] is None:
            fields_ok = False
    check(fields_ok, f"{label}: every card has ID/behavior and all 5 named fields")
    known = True
    for task in plan["tasks"]:
        for dep in parse_deps(task["fields"].get("dependencies", "")):
            if dep not in id_set:
                known = False
    check(known, f"{label}: dependencies reference known task IDs")
    disjoint = True
    for wave in plan["waves"]:
        if wave["kind"] != "parallel":
            continue
        seen = {}
        for task in wave["tasks"]:
            for path in parse_paths(task["fields"]["allowed paths"]):
                if path in seen and seen[path] != task["id"]:
                    disjoint = False
                    print(f"  overlap: {task['id']} and {seen[path]} share {path}")
                seen[path] = task["id"]
    check(disjoint, f"{label}: parallel wave Allowed paths are disjoint")
    # Topological acyclicity.
    resolved, remaining = set(), len(plan["tasks"])
    while remaining:
        progress = False
        for task in plan["tasks"]:
            if task["id"] in resolved:
                continue
            deps = parse_deps(task["fields"]["dependencies"])
            if all(d in resolved for d in deps):
                resolved.add(task["id"])
                remaining -= 1
                progress = True
        if not progress:
            break
    check(remaining == 0, f"{label}: dependency graph is acyclic")


def render_improved(plan, protocol):
    lines = [
        "# Implementation Plan: Report CLI --json (improved)",
        "",
        protocol,
        "",
        "## Execution Waves",
        "",
    ]
    for wave in plan["waves"]:
        lines.append(f"### Wave {wave['index']} `[{wave['kind']}]` — same work units")
        for task in wave["tasks"]:
            f = task["fields"]
            fields = " | ".join([
                f"Allowed paths: `{clean(f['allowed paths'])}`",
                f"Dependencies: `{clean(f['dependencies'])}`",
                f"Check: {f['check']}",
                f"Done when: {f['done when']}",
                f"Stop rule: {f['stop rule']}",
            ])
            lines.append(f"- [ ] **{task['id']}. {task['behavior']}** | {fields}")
        lines.append("")
    return "\n".join(lines)


def simulate(plan, mode):
    tasks = {t["id"]: t for t in plan["tasks"]}
    done, done_set = [], set()
    events, start_times, barriers = [], {}, []
    spawned = 0
    network = 0
    check_results, dep_satisfied, outputs = {}, {}, {}
    tick = 0

    def deps_of(tid):
        return parse_deps(tasks[tid]["fields"]["dependencies"])

    def run_task(tid, wave_index):
        nonlocal spawned
        deps = deps_of(tid)
        if not all(d in done_set for d in deps):
            raise AssertionError(f"{tid} started before dependencies completed: {deps}")
        dep_satisfied[tid] = sorted(deps)
        if mode == "subagent":
            spawned += 1
        check_results[tid] = "pass"
        outputs[tid] = f"{tid}: {tasks[tid]['behavior']}: pass"
        done.append(tid)
        done_set.add(tid)

    for wave in plan["waves"]:
        wave_tasks = wave["tasks"]
        ids = [t["id"] for t in wave_tasks]
        if mode == "subagent":
            if wave["kind"] == "parallel":
                if not all(all(d in done_set for d in deps_of(tid)) for tid in ids):
                    raise AssertionError(f"parallel wave {wave['index']} has unmet dependencies")
                tick += 1
                events.append(("dispatch_batch", wave["index"], list(ids)))
                for tid in ids:
                    start_times[tid] = tick
                    run_task(tid, wave["index"])
            else:
                for tid in ids:
                    tick += 1
                    events.append(("dispatch_batch", wave["index"], [tid]))
                    start_times[tid] = tick
                    run_task(tid, wave["index"])
            tick += 1
            barrier = {
                "wave": wave["index"],
                "inspected": list(ids),
                "reran_checks": list(ids),
            }
            barriers.append(barrier)
            events.append(("barrier", wave["index"], list(ids)))
        else:
            remaining = list(ids)
            while remaining:
                picked = None
                for tid in remaining:
                    if all(d in done_set for d in deps_of(tid)):
                        picked = tid
                        break
                if picked is None:
                    raise AssertionError(f"no topological ready task in wave {wave['index']}")
                remaining.remove(picked)
                tick += 1
                start_times[picked] = tick
                events.append(("sequential_task", wave["index"], picked))
                run_task(picked, wave["index"])
            tick += 1
            barrier = {
                "wave": wave["index"],
                "inspected": list(ids),
                "reran_checks": list(ids),
            }
            barriers.append(barrier)
            events.append(("barrier", wave["index"], list(ids)))

    files = sorted({
        p for task in plan["tasks"]
        for p in parse_paths(task["fields"]["allowed paths"])
    })
    final_state = {
        "completed_sequence": list(done),
        "completed_tasks": sorted(done),
        "dependency_satisfaction": dep_satisfied,
        "check_results": check_results,
        "barriers_after_waves": [b["wave"] for b in barriers],
        "barrier_inspected": {b["wave"]: sorted(b["inspected"]) for b in barriers},
        "files": files,
        "outputs": outputs,
    }
    return {
        "mode": mode,
        "spawned": spawned,
        "network": network,
        "events": events,
        "start_times": start_times,
        "barriers": barriers,
        "final_state": final_state,
    }


sample_text = section(template_text, "Sample Plan")
sample_plan = parse_plan(sample_text)
validate_plan(sample_plan, "template sample plan")
check(len(sample_plan["tasks"]) == 3, "template sample plan has 3 tasks (T1, T2, T3)")

improved_text = render_improved(sample_plan, extract_improve_protocol(output_text))
improved_path = f"{scratch}/improved-sample-plan.md"
with open(improved_path, "w", encoding="utf-8") as fh:
    fh.write(improved_text + "\n")
improved_plan = parse_plan(improved_text)
validate_plan(improved_plan, "improved sample plan")
check(
    [t["id"] for t in improved_plan["tasks"]] == [t["id"] for t in sample_plan["tasks"]],
    "improved pass preserves the same task IDs",
)

plans = {"template": sample_plan, "improved": improved_plan}
results = {}
for pname, plan in plans.items():
    for mode in ("subagent", "no-subagent"):
        res = simulate(plan, mode)
        results[(pname, mode)] = res

# Subagent-capable host behavior.
sub = results[("template", "subagent")]
wave1_dispatch = [e for e in sub["events"] if e[0] == "dispatch_batch" and e[1] == 1]
check(
    len(wave1_dispatch) == 1 and wave1_dispatch[0][2] == ["T1", "T2"],
    "subagent mode: Wave 1 dispatches T1 and T2 together in one batch",
)
check(
    sub["start_times"]["T1"] == sub["start_times"]["T2"] and
    sub["start_times"]["T2"] < sub["start_times"]["T3"],
    "subagent mode: T1/T2 start concurrently and T3 starts after them",
)
w1_paths = parse_paths(sample_plan["tasks"][0]["fields"]["allowed paths"])
w2_paths = parse_paths(sample_plan["tasks"][1]["fields"]["allowed paths"])
check(
    set(w1_paths).isdisjoint(w2_paths),
    "subagent mode: concurrent T1/T2 Allowed paths are disjoint",
)
barrier_w1 = next(i for i, e in enumerate(sub["events"]) if e[0] == "barrier" and e[1] == 1)
t3_dispatch = next(
    i for i, e in enumerate(sub["events"])
    if e[0] == "dispatch_batch" and e[2] == ["T3"]
)
check(
    barrier_w1 < t3_dispatch,
    "subagent mode: integration barrier runs before Wave 2 starts T3",
)
check(
    sub["barriers"][0]["inspected"] == ["T1", "T2"] and
    sub["barriers"][0]["reran_checks"] == ["T1", "T2"],
    "subagent mode: barrier inspects diffs and reruns checks for T1/T2",
)

# No-subagent host behavior (e.g. omp / pi-local).
nsub = results[("template", "no-subagent")]
check(nsub["spawned"] == 0, "no-subagent mode: 0 subagents spawned")
check(nsub["network"] == 0, "no-subagent mode: 0 network calls")
check(
    nsub["final_state"]["completed_sequence"] == ["T1", "T2", "T3"],
    "no-subagent mode: deterministic topological order T1 -> T2 -> T3",
)
check(
    nsub["start_times"]["T1"] < nsub["start_times"]["T2"] < nsub["start_times"]["T3"],
    "no-subagent mode: tasks execute sequentially, not concurrently",
)
check(
    not any(e[0] == "dispatch_batch" for e in nsub["events"]) and
    len([e for e in nsub["events"] if e[0] == "sequential_task"]) == 3,
    "no-subagent mode: no concurrent dispatch batches",
)
barrier_w1_nsub = next(
    i for i, e in enumerate(nsub["events"]) if e[0] == "barrier" and e[1] == 1
)
t3_event = next(
    i for i, e in enumerate(nsub["events"])
    if e[0] == "sequential_task" and e[2] == "T3"
)
check(
    barrier_w1_nsub < t3_event,
    "no-subagent mode: integration barrier runs before Wave 2 starts T3",
)
check(
    nsub["final_state"] == sub["final_state"],
    "no-subagent mode: exact same dependency satisfaction and final state as subagent mode",
)
check(
    sub["final_state"]["dependency_satisfaction"]["T3"] == ["T1", "T2"],
    "final state records T3 dependencies satisfied by T1 and T2",
)

# Improved pass on the same plan must simulate identically in both modes.
for mode in ("subagent", "no-subagent"):
    imp = results[("improved", mode)]
    base = results[("template", mode)]
    check(
        imp["final_state"] == base["final_state"],
        f"improved pass: identical final state in {mode} mode",
    )
    check(
        imp["spawned"] == base["spawned"] and imp["network"] == base["network"],
        f"improved pass: identical dispatch/network accounting in {mode} mode",
    )
    check(
        imp["start_times"] == base["start_times"],
        f"improved pass: identical execution timing in {mode} mode",
    )

if failures:
    sys.exit(1)
PY
then
  :
else
  fail=1
fi

# c) Negative mutations must be rejected by the same contract checks.
cp "$scratch/template.protocol" "$scratch/mutated.protocol"
printf '\n- **Worker dispatch:** Always dispatch one subagent per task; never run tasks sequentially.\n' >>"$scratch/mutated.protocol"
if check_protocol_file "$scratch/mutated.protocol" >"$scratch/mutated.protocol.out"; then
  fail_check "negative mutation: protocol mandating subagents was not rejected"
else
  pass "negative mutation: protocol mandating subagents is rejected"
fi

cp "$scratch/template.cards" "$scratch/mutated.cards"
sed -i 's/`Done when`/`Done`/g; s/Done when/Done/g' "$scratch/mutated.cards"
if [ "$(card_field_signature "$scratch/mutated.cards")" = "ID+one observable behavior|Allowed paths|Dependencies|Check|Done when|Stop rule" ]; then
  fail_check "negative mutation: dropped card field was not detected"
else
  pass "negative mutation: dropped card field is detected"
fi

cp "$scratch/improve.protocol" "$scratch/mutated-no-fallback.protocol"
sed -i 's/On a no-subagent host, run `\[parallel\]` waves sequentially in topological order without enabling subagents or network access\.//' "$scratch/mutated-no-fallback.protocol"
if check_protocol_file "$scratch/mutated-no-fallback.protocol" >"$scratch/mutated-no-fallback.out"; then
  fail_check "negative mutation: missing no-subagent fallback was not rejected"
else
  pass "negative mutation: missing no-subagent fallback is rejected"
fi

if [ "$fail" -eq 0 ]; then
  printf 'OK plan conformance: write-plan and improve-plan share one execution contract\n'
fi
exit "$fail"
