---
name: ask-juniors
description: "Trigger: /ask-juniors, ask the juniors, cheap outside check, at the end of a plan or milestone. Several cheap models critique a plan or diff in parallel inside a read-only jail; the parent verifies and edits only where authorized."
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "2.0"
---

## Activation Contract

Run when the user invokes this skill, or on your own at a milestone: a plan is written and about to be implemented, or a milestone of a tracked feature is done and about to be committed. The juniors are several cheap, faster models from other providers configured in `~/.config/skills/juniors-pool.tsv` (falling back to `references/pool.example.tsv`; run `/setup-skills` to customize your pool). Their value is breadth on operations (forgotten callers/steps, edge cases, verification gaps, consistency), not judgment on stakes: architecture and anything hard to reverse belong to `ask-seniors`, which the user invokes. The juniors are critics, not an authority.

## Hard Rules

- At most one panel run per milestone, always through `scripts/ask-juniors.sh`.
- Supports `--diff <base>` (automatically appends `git diff --stat <base>` and `git diff <base>` to the packet, capped cleanly), `--depth standard|deep`, and `--pool <file>`.
- Members, models, and checklists live in `${SKILLS_CONFIG_DIR:-~/.config/skills}/juniors-pool.tsv` (falling back to `references/pool.example.tsv` with a `/setup-skills` hint on stderr). Requires `ask-seniors` installed alongside `ask-juniors` (shared `consult.sh` runner).
- Confinement is mandatory: every member reads a read-only git snapshot inside a `bwrap` jail (`consult.sh` exits `2` if `bwrap` is absent — never unconfined).
- The packet holds no secrets, credentials, private hostnames, personal data, or raw logs.
- A member that is unavailable, slow, malformed, or useless is reported as skipped and never retried; the others still count. A member whose pool model is a fallback list (`a,b`) moves to the next model when one fails.
- A junior never decides scope: reject suggestions that add features, options, or work the user did not ask for.

## Decision Gates

**Consult gate.** Run the panel only when the plan or change has several steps or touches several places, so a forgotten piece is plausible. Skip one-line fixes, pure documentation, and work already reviewed at this milestone: log `Juniors skipped: <reason>`.

**Accept gate.** Accept a point only when you can verify it against the repository or the plan: a missing caller, test, doc, or step that really is missing; an edge case the code really does not handle; a check that really proves the outcome. Weaker models invent problems: verify each point against the repository or the plan even when several juniors agree, and discard what you cannot confirm. Agreement between juniors is a reason to check, not proof: duplicate findings from one provider/model family count as **1 family**, and same-family agreement is never independent proof.

**Verified dissent gate.** Keep any verified dissent visible: a single member raising a repo-verified finding or counter-evidence that the others missed or disagreed with is never dropped by majority vote or collapsed into duplicates. Preserve it under `Verified dissent` (who / family) with its repo proof, even when other juniors or a whole family disagreed; it still passes the accept gate.

**Authority gate.** A verified finding is advice that confirms a point is real against the repo or plan; it is never permission to edit. Edit only when the session or task already authorizes changes to those paths. In a read-only, planning-only, or approval-gated session, leave the working tree untouched and report verified findings as proposals under `Proposed` / `For the user`.

## Execution Steps

1. **Own list first.** Write your own one-line verdict and the gaps you already see, before reading any answer.
2. **Packet.** Fill `references/packet.md` into a temp file (`mktemp`), at most ~3000 tokens: `GOAL`, `ACCEPTANCE_CRITERIA`, `CHANGE`, `FILES`, `KNOWN_GAPS` (your own list, so they do not repeat it). Point them at the code; they read it themselves.
3. **Ask.** Run `<skill dir>/scripts/ask-juniors.sh [--diff <base>] [--depth standard|deep] <packet> [repo]` from the repository (up to 10 minutes; members run in parallel). Use `--diff <base>` (for example `--diff HEAD` or `--diff main`) when reviewing code changes so every member sees the exact diff alongside the read-only repo snapshot.
4. **Merge.** Collect every finding line (`location | confidence | what | check`), labelled by who and provider/model family; drop lines without a location; merge duplicates, keeping who/family attribution and counting same-family duplicates as 1 family. Open the cited line of each finding at confidence 7 or more and apply the accept gate; check 5–6 only when cheap. Keep any verified dissent visible under `Verified dissent`. `NONE` is a real answer.
5. **Apply.** When the session already has explicit edit authorization for the paths, fix accepted in-scope points inline now and run their checks. In a read-only, planning-only, or approval-gated session, leave the working tree untouched and list verified findings under `Proposed` / `For the user`. A point that needs a product or design decision goes to the user; a strategic doubt or hard-to-reverse step is a candidate for `ask-seniors`, named to the user, never run on your own. Exit `1` from the script means no member answered: report it, it is not a clean review.
6. **Report.** Keep only the merged findings, never the packet or raw answers.

## Output Contract

```markdown
**My list (before reading):** <one line>
**Juniors:** <member: answered | skipped: reason>, one line
**Applied:** <point (who / family): what changed, or "none (read-only / awaiting approval)">
**Proposed:** <verified findings left unapplied (who / family): what and where, or "none">
**Verified dissent:** <member (who / family): repo-verified finding or counter-evidence, even if others disagreed, or "none">
**Rejected:** <point (who / family): why>
**For the user:** <decisions or strategic doubts, or "none">
**Tokens:** <usage lines from stderr; `gs` members report no token usage>
```

## References

- [pool example](references/pool.example.tsv): default public panel (customize via `/setup-skills` -> `~/.config/skills/juniors-pool.tsv`).
- [packet](references/packet.md): packet schema (~3000 token cap).
- [prompt](references/prompt.md): blind junior reviewer instructions.
- [setup](references/setup.md): `/setup-skills`, `--diff`/`--depth`, backend logins, `bwrap` jail, and timeout setup.
