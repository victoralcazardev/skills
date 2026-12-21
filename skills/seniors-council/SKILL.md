---
name: seniors-council
description: "Evidence-first blind senior panel plus scout-verified evidence fetch and one stateless rebuttal round; strategic requests add a nine-part synthesis; unresolved holds go to the user."
disable-model-invocation: true
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "2.0"
---

## Activation Contract

Run only when the user invokes this skill. It implements **Evidence-First Council**: a curated raw-evidence dossier (Phase 0), a blind senior panel (Round 1), targeted scout fetching of any missing evidence seniors request (Phase 1.5), and one stateless evidence-backed rebuttal round per objected senior (Round 2). Use it when a high-stakes decision could flip on verifiable facts; for a plain second opinion, `ask-seniors` costs half. Same pool, quotas, family weighting, and confinement guarantees as `ask-seniors`: read [ask-seniors](../ask-seniors/SKILL.md) first. See [rationale](references/rationale.md) for why this shape outperforms open multi-round debate.

## Hard Rules

- At most two model rounds per invocation: Round 1 is `ask-seniors.sh` (typically `--depth deep`), Round 2 is `scripts/council-reply.sh` once per senior with objections or requested evidence. Never a third round, never a retry; a skipped member stays skipped.
- Round 2 is stateless and per senior: each sees only the Round 1 packet, its own Round 1 answer, newly fetched `path:line` evidence (Phase 1.5), and your neutral objections — never another senior's answer or name. Another senior's verified point enters strictly as your own evidence.
- An objection carries verifiable evidence the senior could not see and stays neutral ([reply packet](references/reply-packet.md)). Never name the answer you want, never write "reconsider" or "the others disagree".
- **Family weighting:** Two models from the same provider count as **1 provider family**. Never treat same-family agreement as multi-family consensus.
- Confinement is mandatory (`bwrap` required; `consult.sh` exits `2` if absent). No secrets, credentials, private hostnames, or raw logs in any packet.

## Decision Gates

**Conflict ledger.** Before choosing objections, list every verified conflict that could reverse the decision: between seniors, between a senior and you, including conflicts against your preferred option. Each entry ends in exactly one place: an objection, or **For you** in the report. Nothing is dropped silently; any overflow past 3 objections per senior goes to **For you**.

**Object gate.** Send Round 2 to a senior only when (a) a line rests on a factual premise you hold verifiable evidence against (repository `path:line`, measurement, primary source) and could change the decision, OR (b) the senior requested concrete `MISSING_EVIDENCE` in Round 1 that you fetched in Phase 1.5 and that bears on the decision. Never object to a pure judgment or value trade-off (models cave 34–66% of the time on bare judgment pushback): send judgment splits straight to **For you** with both positions. Empty ledger and no decision-changing missing evidence: stop after Round 1 and report as `ask-seniors` does.

**Hold gate.** After Round 2, per objection:

| Senior's answer | Action |
| --- | --- |
| `CONCEDE` | Drop the point; read the senior's re-issued verdict for what moved. |
| `REVISED` | Apply `ask-seniors`' family weighting and accept gate to the revised point. |
| `HOLD` without a concrete failure mode | Your evidence stands; reject the point and list it under **Rejected**. |
| `HOLD` with a concrete failure mode you still dispute | Ask the user (below); never decide it yourself. |
| `MISSING` | Note it; do not rerun. |
| `NEW` (not `"none"`) | Verify against the repo and apply `ask-seniors`' accept gate; if it conflicts with your evidence and could flip the decision, send it to **For you**. |

## Execution Steps

1. **Phase 0 — Evidence-first dossier.** Write your own one-line verdict privately first. Then dispatch parent scouts (`repo-scouts` / `internet-scouts` if available, else targeted parent reads) to assemble a curated **3–4k token dossier** with **raw `path:line` excerpts** (code, schemas, configs, measurements — not only paraphrased summaries). Fill `../ask-seniors/references/packet.md` into a temp file (`mktemp`), omitting your own verdict.
2. **Round 1 — Blind review.** Run `../ask-seniors/scripts/ask-seniors.sh --depth deep <packet>` (or `standard` for smaller decisions; add `--with-repo[=<dir>]` only when tool-capable seniors must browse directly). Collect every member's answer and any `MISSING_EVIDENCE` requests.
3. **Phase 1.5 — Scout evidence fetch & verification.** Before drafting objections, use parent scouts (or targeted reads) to:
   - Fetch every concrete `MISSING_EVIDENCE` file/line or question seniors requested in Round 1.
   - Independently verify every `FATAL`, `ONE_CHANGE`, and `ANSWERS` claim against the real repo or primary sources.
   Build the conflict ledger, apply the object gate, and write one reply packet per objected/evidence-updated senior (`mktemp`) following `references/reply-packet.md`.
4. **Round 2 — Stateless rebuttal.** Run `<skill dir>/scripts/council-reply.sh --depth deep --model <id> <senior> <reply-packet>` (`<id>`: the model in that senior's `=== name (model) ===` round-1 header) for each selected senior, all in one turn (up to 5 minutes each).
5. **Settle.** Apply the hold gate and family weighting. For every disputed `HOLD` with a concrete failure mode, ask the user with the interactive question tool (or direct structured question): the senior's point and failure mode, your verified evidence, pros/cons of each side, and your recommendation. Batch disputes into one interaction.
6. **Report**, then continue the user's task with the settled plan.

## Output Contract

```markdown
**In short:** <2-3 lines in the user's language, no jargon: what the panel changed, why, and what happens next>
**My verdict (before reading):** <one line>
**Round 1:** <one line per member of the active seniors pool: compact output, or "skipped: <reason>">
**Phase 1.5 evidence fetched:** <raw path:line or sources fetched for Round 1 requests/checks, or "none">
**Objections:** <O<n> to <member>: the line, your evidence in one line>, or "none"
**Round 2:** <O<n>: CONCEDE|HOLD|REVISED|MISSING - reason>, plus each senior's NEW and re-issued VERDICT, FATAL and ONE_CHANGE lines
**Accepted:** <change (who / family): why>
**Rejected:** <change (who / family): why>
**For you:** <disputed holds asked and the answer; judgment conflicts with both positions; ledger overflow>, or "none"
**Tokens:** <usage lines from stderr of both rounds>
```

## Strategic Synthesis Mode

Trigger on strategic requests only — open-ended strategy, roadmap, architecture, or major-decision asks. Short or focused review requests keep the concise standard report without strategic sections.

When triggered, append a `**Strategic synthesis:**` block to the standard report with all nine elements, in order:

1. **Diagnosis:** what is actually going on, grounded in the dossier and council evidence.
2. **Main problem:** the single root issue the decision must address.
3. **Top bottlenecks and levers:** the few constraints that dominate and the highest-leverage moves.
4. **Assumptions:** what the synthesis takes as given and what would invalidate it.
5. **Alternatives:** the live options, including the rejected one and why.
6. **Disagreements:** unresolved senior or user splits, with both positions.
7. **Recommendation:** the chosen direction and its rationale.
8. **Roadmap:** ordered stages from now to the outcome.
9. **First experiment:** the cheapest test that could falsify the recommendation.

The synthesis reads from the settled standard report and keeps its core rules: blind Round 1, evidence-only objections, the two-round maximum, and family weighting intact; a strategic request never unlocks a third round.

## Setup

Uses the same personal pool as `ask-seniors`: run `/setup-skills` to configure `~/.config/skills/seniors-pool.tsv` (falls back to `../ask-seniors/references/pool.example.tsv`). Requires `ask-seniors` installed alongside `seniors-council` (shared `consult.sh` runner).

## References

- [rationale](references/rationale.md): why evidence-first dossiers, Phase 1.5 fetches, single-round rebuttals, and family weighting work.
- [reply packet](references/reply-packet.md): round-2 objection + fetched-evidence packet schema and neutrality rules.
- [reply prompt](references/reply-prompt.md): round-2 rebuttal instructions.
- [ask-seniors](../ask-seniors/SKILL.md): round-1 workflow, family weighting, gates, and output contract.
- [setup](../ask-seniors/references/setup.md): `/setup-skills`, pool lookup, `--depth`/`--with-repo`, logins, and `bwrap` jail.
