# Default layout and doc kinds

First fit wins: use the existing doc of that kind updated in place, then one line in the nearest area-level nested `AGENTS.md`, then these paths only when the repo has no existing home for the kind (such as `docs/DECISIONS.md`, `docs/runbooks/`, `README.md`, `AGENTS.md`, or an existing `odd/tasks/` ledger). Create each directory lazily, on its first doc.

| Kind | Holds | Default path | Optional specialist skill (built-in fallback) |
| --- | --- | --- | --- |
| Context | Business or domain context the user keeps repeating | `docs/context/<topic>.md` | this skill (optimize for scannability and clear headings) |
| Research | Investigated questions, sources, verified facts, open unknowns | `docs/research/<topic>.md` | `research` if installed; otherwise list verified facts, dated source URLs, and open unknowns |
| Decision | Hard to reverse, surprising, real trade-off | `docs/adr/NNNN-slug.md` (or `docs/DECISIONS.md`) | `domain-modeling` if installed; otherwise write Context, Decision, Alternatives, and Consequences |
| Runbook | How to operate, recover, or diagnose something | `docs/runbooks/<topic>.md` | this skill (lead with concrete commands and expected outputs) |
| SOP | A repeated procedure with steps | `docs/sops/<topic>.md` | this skill (or `skill-creator` if installed and it ran 2+ times with gates) |
| Gotcha | A trap tied to one area of the code | one line in that area's nested `AGENTS.md` | this skill |

A decision that fails the ADR gate goes into the doc it affects (context, runbook, `README.md`, or `docs/DECISIONS.md`), not into `docs/adr/`.

Optional integrations:
- If the repo uses `odd/tasks/`, update the relevant task ledger for feature-scoped notes; never create `odd/tasks/` in repos that do not already use it.
- If Engram (or another external memory tool) is available, save at most a brief personal or cross-repo pointer; never duplicate repo prose there; repo facts always live in the repo's docs.

Docs index: when this run creates `docs/`, also create `docs/README.md` with one line per doc.
