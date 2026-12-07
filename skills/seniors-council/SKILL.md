---
name: seniors-council
description: "Blind senior-panel review plus one evidence-backed rebuttal round per senior; unresolved holds go to the user."
disable-model-invocation: true
license: Apache-2.0
metadata:
  author: victor
  version: "1.1"
---

## Activation Contract

Run only when the user invokes this skill. It is `ask-seniors` plus one exchange: you check the seniors' points
against what you can verify, object with evidence, and each senior concedes, holds or revises. Use it when a
senior's point could flip a high-stakes decision and you hold evidence the senior could not see; for a plain
second opinion, `ask-seniors` costs half. Same members, quotas and gates as `ask-seniors`: read its `SKILL.md`
first and follow it for round 1.

Why one round and not a debate: more discussion rounds lower accuracy, debate adds little over independent answers,
and models cave to bare pushback on judgment calls but rarely to verifiable evidence. The value is a senior
defending a point against evidence, nothing else.

## Hard Rules

- At most two rounds per invocation: round 1 is `ask-seniors.sh`, round 2 is `scripts/council-reply.sh` once per
  senior with objections. Never a third round, never a retry; a skipped member stays skipped.
- Round 2 is stateless and per senior: each sees only its own answer and your objections, never another senior's
  answer or name. A point of another senior that survived your check enters as your own evidence.
- An objection carries evidence the senior could not see and stays neutral (`references/reply-packet.md`). Never
  name the answer you want, never "reconsider" or "the others disagree".
- No secrets, credentials, private hostnames, logs or long code in any packet.

## Decision Gates

**Conflict ledger.** Before choosing objections, list every verified conflict that could reverse the decision:
between seniors, between a senior and you, including conflicts against your preferred option. Each entry ends in
exactly one place: an objection, or **For you** in the report. Nothing on it is dropped silently, and the
three-objection cap moves the overflow to **For you**, never out of the report. You are the only filter and
share a family with one senior; the ledger is what keeps that filter honest.

**Object gate.** Object to a senior's line only when it rests on a factual premise you hold evidence against
(repository fact, measurement, source) and the line could change the decision. A pure judgment or value
trade-off is never objected to: models cave on those 34-66% of the time, so a concession there means nothing.
It goes to **For you** with both positions. No objection for a senior: it gets no round 2. Empty ledger: stop
after round 1 and report as `ask-seniors` does.

**Hold gate.** After round 2, per objection:

| Senior's answer | Action |
| --- | --- |
| `CONCEDE` | Drop the point; read the senior's re-issued verdict for what moved. |
| `REVISED` | Apply `ask-seniors`' accept gate to the revised point. |
| `HOLD` without a concrete failure mode | Your evidence stands; reject the point and list it under **Rejected**. |
| `HOLD` with a concrete failure mode you still dispute | Ask the user (below); never decide it yourself. |
| `MISSING` | Note it; do not rerun. |
| `NEW` (not `"none"`) | Verify against the repo and apply `ask-seniors`' accept gate; if it conflicts with your evidence and could flip the decision, send it to **For you**. |

## Execution Steps

1. **Round 1.** Follow `ask-seniors` steps 1-3: own verdict first, packet, `ask-seniors.sh <packet>`.
2. **Check.** Verify each FATAL, ONE_CHANGE and ANSWERS line against the repository and sources you can reach.
   Write the conflict ledger, apply the object gate, and write one reply packet per objected senior in a temp
   file (`mktemp`), following `references/reply-packet.md`.
3. **Round 2.** Run `<skill dir>/scripts/council-reply.sh <senior> <reply-packet>` for each, all in one turn
   (up to 5 minutes each).
4. **Settle.** Apply the hold gate. For every disputed `HOLD`, ask the user with the interactive question tool:
   the senior's point and failure mode, your evidence, the pros and cons of each side, your recommendation and
   why. One question per dispute, batched in one call.
5. **Report**, then continue the user's task with the settled plan.

## Output Contract

```markdown
**My verdict (before reading):** <one line>
**Round 1:** <one line per member of the active seniors pool: compact output, or "skipped: <reason>">
**Objections:** <O<n> to <member>: the line, your evidence in one line>, or "none"
**Round 2:** <O<n>: CONCEDE|HOLD|REVISED|MISSING - reason>, plus each senior's NEW and re-issued VERDICT, FATAL and ONE_CHANGE lines
**Accepted:** <change (who): why>
**Rejected:** <change (who): why>
**For you:** <disputed holds asked and the answer; judgment conflicts with both positions; ledger overflow>, or "none"
**Tokens:** <usage lines from stderr of both rounds>
```

## Setup

Nothing beyond `ask-seniors`' setup: same pool (`~/.config/skills/seniors-pool.tsv`, falling back to `../ask-seniors/references/pool.example.tsv`), runner and jail.

## References

- [reply packet](references/reply-packet.md): round-2 objection packet schema and neutrality rules.
- [reply prompt](references/reply-prompt.md): round-2 rebuttal instructions.
- [ask-seniors](../ask-seniors/SKILL.md): round-1 workflow, gates, and output contract.
- [setup](../ask-seniors/references/setup.md): pool lookup, per-backend login, jail, and timeout setup.
