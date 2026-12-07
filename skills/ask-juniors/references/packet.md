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
GOAL: ask-juniors runs its members on Gentle Shell instead of omp.
ACCEPTANCE_CRITERIA: tests/consult.sh and tests/consult-edge.sh pass; a live run gets an answer from every member.
CHANGE: consult.sh backend omp -> gs (gentle-shell -- -p, everything optional off); pool.example.tsv uses gs.
FILES: skills/ask-seniors/scripts/consult.sh, skills/ask-juniors/references/pool.example.tsv, tests/consult.sh
KNOWN_GAPS: Gentle Shell reports no token usage in text mode.
```
