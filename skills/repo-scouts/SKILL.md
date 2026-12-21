---
name: repo-scouts
description: "Trigger: explore the repo, map the codebase, trace callers, lanza scouts en el repo, entiende cómo funciona, /repo-scouts. Cheap read-only scouts map code in parallel and return path:line facts to keep the orchestrator's context clean."
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "2.0"
---

## Activation Contract

Fire when the user asks to explore or map a codebase area, or when a task (`write-plan`, `hardening`, `plan-to-execution`, `diagnosing-bugs`) needs to understand an unfamiliar subsystem, trace an end-to-end flow, or inspect more than ~5 files without bloating the orchestrator's context window.

Use something else when:
- You already know the 1–3 files to read or one grep answers the question: read them directly instead of paying subagent startup latency.
- You need external docs, versions, or web facts: `internet-scouts`.
- You want an architectural deepening audit: use an architecture-review skill (if available) instead.

## Hard Rules

- **Read-only, cheapest model:** launch scouts on the cheapest read-only explore agent the harness provides ([harness](references/harness.md)).
- **Disjoint boundaries:** give every scout a non-overlapping folder, layer, or question using [scout-brief](assets/scout-brief.md); never send two scouts to read the same area.
- **Facts with `path:line`, never raw dumps:** scouts return compact verified findings (`path:line`, symbols, contracts, callers, tests, unknowns) — never whole files and never code proposals.
- **Verify before acting:** cheap models can misparaphrase subtle conditions; open the exact `path:line` cited by a scout before editing code or making a critical decision.
- **No delegation available:** follow the inline fallback in [harness](references/harness.md) — batch targeted read-only searches/reads directly in the parent and keep notes compact.

## Decision Gates

| Scope | Action |
| --- | --- |
| 1–3 known files or a single grep | Read directly; skip scouts |
| One unfamiliar subsystem or flow | 1–2 scouts (e.g., core logic + callers/tests) |
| Cross-cutting feature, multi-layer trace, or large repo area | 2–4 scouts in parallel in one assistant turn, disjoint boundaries |
| One narrow follow-up (check a cited line, trace one more caller) | Do it, no question |
| Over 5 scouts, or a second full round on the same area | Ask the user first |

## Execution Steps

1. **Frame.** Name the decision or task and up to 4 concrete questions about the repo (entry points, data flow, callers, contracts, tests, config).
2. **Partition.** Split the questions into non-overlapping scout boundaries (by directory, layer, or concern).
3. **Brief and launch.** Fill [scout-brief](assets/scout-brief.md) for each scout and launch them together in one turn.
4. **Synthesize & spot-check.** Merge findings into one compact map; spot-check the exact `path:line` of any critical contract or condition before planning or editing.
5. **Continue.** Report the concise map (if the user asked directly) or feed it straight into the active task (`write-plan`, `hardening`, etc.).

## Output Contract

When reporting directly to the user (in the user's language):

```markdown
**Map / Flow:** <2–5 line summary of how the area works>
**Key locations:**
- `<path:line>` — <role, contract, or caller>
**Tests & commands:** <test files and command, or "none found">
**Gotchas / Unknowns:** <edge cases, hidden coupling, or unchecked areas>
```

## References

- [harness](references/harness.md): cheapest read-only repo scout per harness.
- [scout-brief](assets/scout-brief.md): required brief and compact output format for every scout.
