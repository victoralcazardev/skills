# Default layout and doc kinds

Use these paths only when the repo has no existing home for the kind. Create each directory lazily, on its first doc.

| Kind | Holds | Default path | Owner skill |
| --- | --- | --- | --- |
| Context | Business or domain context the user keeps repeating | `docs/context/<topic>.md` | this skill |
| Research | Investigated questions, sources, verified facts, open unknowns | `docs/research/<topic>.md` | `research` when sources must be cited |
| Decision | Hard to reverse, surprising, real trade-off | `docs/adr/NNNN-slug.md` | `domain-modeling` |
| Runbook | How to operate, recover, or diagnose something | `docs/runbooks/<topic>.md` | this skill |
| SOP | A repeated procedure with steps | `docs/sops/<topic>.md` | this skill (or the `skill-creator` skill if available and it ran 2+ times with gates) |
| Gotcha | A trap tied to one area of the code | one line in that area's nested `AGENTS.md` | this skill |

A decision that fails the ADR gate goes into the doc it affects (context, runbook, or the repo's existing decision log), not into `docs/adr/`.

When this run creates `docs/`, also create `docs/README.md` with one line per doc.
