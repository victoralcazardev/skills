# Junior packet

At most ~3000 tokens. The juniors read the repository themselves (read-only), so point them at the code instead
of describing it, and tell them what you already know so they do not repeat it.

```text
GOAL: <what the work is for, one line>
ACCEPTANCE_CRITERIA: <how we know it works, one per line>
CHANGE: <the plan steps; or the base ref, the changed files and the diff when it is under ~300 lines>
FILES: <paths to read first; they cannot run git, so list every changed file>
KNOWN_GAPS: <what you already know is missing, skipped or out of scope>
```

Never include: secrets, credentials, private hostnames, personal data, raw logs, your own verdict.

## Example

```text
GOAL: the export command writes CSV with a header row.
ACCEPTANCE_CRITERIA: tests/export.sh passes; an empty table exports only the header; existing JSON export is unchanged.
CHANGE: src/export.py gains a csv writer behind --format csv; docs/cli.md documents the flag.
FILES: src/export.py, src/cli.py, tests/export.sh, docs/cli.md
KNOWN_GAPS: no streaming for very large tables yet.
```
