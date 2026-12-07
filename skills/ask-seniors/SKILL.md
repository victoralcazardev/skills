---
name: ask-seniors
description: "One blind review of a high-stakes plan by the strongest models of different companies in parallel; integrate critically."
disable-model-invocation: true
license: Apache-2.0
metadata:
  author: victor
  version: "2.1"
---

## Activation Contract

Run only when the user invokes this skill. The seniors are the strongest models of different companies on scarce quotas (configured in `~/.config/skills/seniors-pool.tsv`, falling back to `references/pool.example.tsv`), and you are expensive too: optimize decision quality per token. They judge by stakes, not by topic: decisions that are hard to reverse, security-critical or that set the shape of much later work, including an operational step that cannot be undone. Routine, reversible checks belong to `ask-juniors`. The seniors are advisors, not an authority.

## Hard Rules

- At most one panel run per invocation, always through `scripts/ask-seniors.sh`. Answers are capped by shape (at most 15 lines; Codex also gets `model_verbosity=low`), because Claude has no length setting. Members, models and focus live in `~/.config/skills/seniors-pool.tsv` (honoring `$SKILLS_CONFIG_DIR`, falling back to `references/pool.example.tsv`; `--pool <file>` overrides); a newer model is a one-line edit there.
- The packet holds no secrets, credentials, private hostnames, logs, long code or repeated history.
- A member that is unavailable, slow, malformed or useless is reported as skipped and never retried; the others still count. All skipped: continue conservatively on your own verdict.

## Decision Gates

**Consult gate.** Run the panel only when the plan or decision is high-risk, ambiguous, hard to reverse, security-critical, or likely to waste a large implementation. Local context is enough: log `Seniors skipped: <reason>` and stop.

**Accept gate.** Accept a change only when it improves correctness, safety, simplicity, maintainability or the odds of a successful implementation without adding scope. Verified repository constraints beat a senior unless the senior names a concrete failure mode. Agreement is not truth: two seniors agreeing is a signal to check, and one senior alone with a concrete failure mode can be right. A member of your own model family shares your blind spots: weigh dissent from other families more. Discard generic advice, style churn and overengineering.

## Execution Steps

1. **Own verdict first.** Review the plan privately, apply the consult gate, and write your own verdict in one line before reading any answer.
2. **Packet.** Fill `references/packet.md` into a temp file (`mktemp`), at most ~1000 tokens: `DECISION`, `CONTEXT`, `OPTIONS`, `CHOSEN`, `SETTLED`, `EVIDENCE`, `UNKNOWNS`, `QUESTIONS` (at most 3, closed). Give the context the decision needs: the seniors cost what they write, not what they read. Never include your own verdict: it invites agreement.
3. **Ask.** Run `<skill dir>/scripts/ask-seniors.sh <packet>` (up to 5 minutes). Every member gets `references/prompt.md`, its own focus and the packet, blind to the others. A member printing `skipped: not set up: <command>` needs that one-time command from the user (see [setup](references/setup.md)); the run still uses the other members.
4. **Integrate.** Apply the accept gate to each ANSWERS, FATAL and ONE_CHANGE line, labelled by who raised it; `MISSING` or `NEED MORE ROOM` means the packet fell short: note it for next time, do not rerun; update the plan with the accepted ones and continue the user's task autonomously.
5. **Report.** Keep only the compact answers, never the packet or the run log.

## Output Contract

```markdown
**My verdict (before reading):** <one line>
**<member>:** <compact output verbatim, or "skipped: <reason>">, one line per member of the active pool
**Accepted:** <change (who): why>
**Rejected:** <change (who): why>
**Tokens:** <usage lines from stderr>
```

## References

- [pool example](references/pool.example.tsv): default panel members, models, fallbacks and focus (override via `~/.config/skills/seniors-pool.tsv`).
- [packet](references/packet.md): packet schema (~1000 token cap).
- [prompt](references/prompt.md): blind reviewer instructions.
- [setup](references/setup.md): pool lookup, per-backend login, jail and timeout setup.
