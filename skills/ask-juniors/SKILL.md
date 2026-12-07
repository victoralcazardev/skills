---
name: ask-juniors
description: "Trigger: /ask-juniors, ask the juniors, cheap outside check, at the end of a plan or a milestone. Several cheap models critique a plan or change in parallel, each on one operational angle; the parent merges and applies."
license: Apache-2.0
metadata:
  author: victor
  version: "1.0"
---

## Activation Contract

Run when the user invokes this skill, or on your own at a milestone: a plan is written and about to be implemented, or a milestone of a tracked feature is done and about to be committed. The juniors are several cheap, weaker models from other providers. Their value is breadth on operations (forgotten steps, edge cases, how to verify), not judgment on stakes: architecture and anything hard to reverse, even an operational step, belong to `ask-seniors`, which the user invokes. The juniors are critics, not an authority.

## Hard Rules

- At most one panel run per milestone, always through `scripts/ask-juniors.sh`. Members, models and focus live in `~/.config/skills/juniors-pool.tsv` (honoring `$SKILLS_CONFIG_DIR`, falling back to `references/pool.example.tsv`; `--pool <file>` overrides); adding or swapping a model is a one-line edit there.
- The packet holds no secrets, credentials, private hostnames, personal data or raw logs.
- A member that is unavailable, slow, malformed or useless is reported as skipped and never retried; the others still count. A member whose pool model is a list (`a,b`) moves to the next model when one fails.
- A junior never decides scope: a suggestion that adds features, options or work the user did not ask for is rejected.

## Decision Gates

**Consult gate.** Run the panel only when the plan or change has several steps or touches several places, so a forgotten piece is plausible. Skip one-line fixes, pure documentation and work already reviewed at this milestone: log `Juniors skipped: <reason>`.

**Accept gate.** Accept a point only when you can verify it against the repository or the plan: a missing caller, test, doc or step that really is missing; an edge case the code really does not handle; a check that really proves the outcome. Weaker models invent problems: verify each point before acting, and discard what you cannot confirm. Agreement between juniors is a reason to check, not proof.

## Execution Steps

1. **Own list first.** Write your own one-line verdict and the gaps you already see, before reading any answer.
2. **Packet.** Fill `references/packet.md` into a temp file (`mktemp`), at most ~3000 tokens: `GOAL`, `ACCEPTANCE_CRITERIA`, `CHANGE`, `FILES`, `KNOWN_GAPS` (your own list, so they do not repeat it). Point them at the code; they read it themselves.
3. **Ask.** Run `<skill dir>/scripts/ask-juniors.sh <packet> [repo]` from the repository (up to 10 minutes; members run in parallel). Each member gets the packet, `references/prompt.md` and its own checklist from the active pool, blind to the others, and reads the repo read-only inside a bwrap jail that hides the rest of `$HOME`.
4. **Merge.** Collect every finding line (`location | confidence | what | check`), labelled by who raised it; drop lines without a location; merge duplicates. Open the cited line of each finding at confidence 7 or more and apply the accept gate; check a 5-6 only when it is cheap. `NONE` is a real answer.
5. **Apply.** Fix accepted in-scope points inline now and run their checks; a point that needs a product or design decision goes to the user; a strategic doubt or a hard-to-reverse step is a candidate for `ask-seniors`, named to the user, never run on your own. Exit 1 from the script means no member answered: report it, it is not a clean review.
6. **Report.** Keep only the merged findings, never the packet or the raw answers.

## Output Contract

```markdown
**My list (before reading):** <one line>
**Juniors:** <member: answered | skipped: reason>, one line
**Applied:** <point (who): what changed>
**Rejected:** <point (who): why>
**For the user:** <decisions or strategic doubts, or "none">
**Tokens:** <usage lines from stderr; `gs` members report no token usage>
```

## References

- [pool example](references/pool.example.tsv): default panel members, fallback lists and checklists (override via `~/.config/skills/juniors-pool.tsv`).
- [packet](references/packet.md): packet schema (~3000 token cap).
- [prompt](references/prompt.md): blind junior reviewer instructions.
- [setup](references/setup.md): pool lookup, backend logins, jail, repo mode and timeout setup.
