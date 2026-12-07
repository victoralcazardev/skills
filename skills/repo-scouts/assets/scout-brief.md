# Repo scout brief

Copy and fill every field before launching each scout:

```text
GOAL: <what the orchestrator is trying to understand or decide>
BOUNDARY: <exact directories, files, or layer you own>
OUT OF SCOPE: <areas owned by other scouts — do not explore>
QUESTIONS:
1. <specific question>
2. <specific question>

RULES:
- Read-only. Never edit files or run destructive commands.
- Return compact facts only: every claim must cite `path:line` (or symbol name + file).
- Do NOT paste whole files or propose code/refactors.
- List anything you could not verify under UNKNOWNS.

OUTPUT FORMAT (at most ~30 lines):
SUMMARY: <2-3 lines answering the questions>
FACTS:
- <path:line> — <symbol/contract/behavior>
CALLERS_AND_DEPS:
- <path:line> — <who calls what, shared config/state>
TESTS: <test paths and runner command, or "none found">
UNKNOWNS: <unanswered questions or unchecked paths, or "none">
```
