---
name: ask-seniors
description: "One blind evidence-first review of a high-stakes plan by strong models from different provider families in parallel; integrate critically."
disable-model-invocation: true
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "2.2"
---

## Activation Contract

Run only when the user invokes this skill. The seniors are strong models from distinct provider families configured in `~/.config/skills/seniors-pool.tsv` (falling back to `references/pool.example.tsv`; run `/setup-skills` to configure your personal pool). They judge by stakes, not by topic: decisions that are hard to reverse, security-critical, or that set the shape of much later work. Routine, reversible checks belong to `ask-juniors`. The seniors are advisors, not an authority.

## Hard Rules

- At most one panel run per invocation, always through `scripts/ask-seniors.sh`.
- Supports `--depth standard|deep` (`standard`: concise 15-line cap, ~1k token packet; `deep`: curated 3–4k token dossier with raw `path:line` excerpts and 25–35 structured reply lines) and opt-in `--with-repo[=<dir>]` for jailed read-only repo inspection by tool-capable backends (`codex`, `claude`, `gs`; `agy` skips in repo mode).
- Members, models, effort, and focus live in `${SKILLS_CONFIG_DIR:-~/.config/skills}/seniors-pool.tsv` (`--pool <file>` overrides). Run `/setup-skills` to create or update your personal pool.
- Confinement is mandatory: `consult.sh` runs every member inside a `bwrap` jail and exits `2` if `bwrap` is absent — never run unconfined.
- Packets hold no secrets, credentials, private hostnames, raw logs, or repeated conversation history.
- A member that is unavailable, slow, malformed, or useless is reported as skipped and never retried; the others still count. All skipped: continue conservatively on your own verdict.

## Decision Gates

**Consult gate.** Run the panel only when the plan or decision is high-risk, ambiguous, hard to reverse, security-critical, or likely to waste a large implementation. Local context is enough: log `Seniors skipped: <reason>` and stop.

**Family weighting & accept gate.** Accept a change only when it improves correctness, safety, simplicity, maintainability, or implementation odds without adding scope. Verified repository constraints beat a senior unless the senior names a concrete failure mode.
- **Family weighting:** Count multiple models from the same provider (for example, two Anthropic models in one pool) as **1 provider family**. Agreement within one family is not independent consensus; weigh cross-family convergence and dissent from other families higher, and remember a member of your own model family shares your blind spots.
- One senior alone with a concrete, verifiable failure mode can still outweigh the majority. Discard generic advice, style churn, and overengineering.

## Execution Steps

1. **Own verdict first.** Review the plan privately, apply the consult gate, and write your own verdict in one line before reading any answer.
2. **Phase 0 — Evidence-first dossier.** For non-trivial codebase decisions (especially `--depth deep`), use `repo-scouts` (if available) or targeted reads to gather a curated **3–4k token dossier** containing **raw `path:line` excerpts**, not only paraphrased summaries. Fill `references/packet.md` into a temp file (`mktemp`), keeping `QUESTIONS` to at most 3 closed questions. Never include your own verdict: it invites agreement.
3. **Ask.** Run `<skill dir>/scripts/ask-seniors.sh [--depth standard|deep] [--with-repo[=<dir>]] <packet>` (up to 5 minutes). Every member receives `references/prompt.md`, its own focus, and the packet, blind to the others. If unconfigured, stderr notes the fallback to `pool.example.tsv` and points to `/setup-skills`. A member printing `skipped: not set up: <command>` needs that one-time login command (see [setup](references/setup.md)); the run still uses the other members.
4. **Integrate.** Apply family weighting and the accept gate to each `ANSWERS`, `FATAL`, and `ONE_CHANGE` line, labelled by who raised it. Check any `MISSING_EVIDENCE` request: if a missing fact could flip a high-stakes decision, look it up yourself; if the panel should weigh it again, suggest that the user run `/seniors-council` (never start it yourself). Do not rerun `ask-seniors`. Update the plan with accepted changes and continue.
5. **Report.** Keep only the compact answers and disposition, never the full packet or raw run logs.

## Output Contract

```markdown
**In short:** <2-3 lines in the user's language, no jargon: what the panel changed, why, and what happens next>
**My verdict (before reading):** <one line>
**<member>:** <compact output verbatim, or "skipped: <reason>">, one line per member of the active pool
**Accepted:** <change (who / family): why>
**Rejected:** <change (who / family): why>
**Missing evidence noted:** <item or "none">
**Tokens:** <usage lines from stderr>
```

## References

- [pool example](references/pool.example.tsv): default public panel (1 model per provider); customize via `/setup-skills` -> `~/.config/skills/seniors-pool.tsv`.
- [packet](references/packet.md): packet schema (`standard` ~1k tokens; `deep` 3–4k token evidence-first dossier).
- [prompt](references/prompt.md): blind reviewer instructions.
- [setup](references/setup.md): `/setup-skills`, pool lookup, `--depth`/`--with-repo`, per-backend logins, and `bwrap` jail.
