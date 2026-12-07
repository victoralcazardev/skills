# Reply packet (round 2)

One per senior that got at least one factual objection or Phase 1.5 evidence update. Includes the Round 1 packet, its own Round 1 answer verbatim, any raw `path:line` evidence fetched in Phase 1.5, and the neutral objections. Other seniors never appear by name or as "another reviewer": a point of theirs that survived your check enters strictly as your own evidence.

```text
<the round-1 packet, unchanged>

YOUR ANSWER:
<the senior's round-1 output, verbatim>

FETCHED_EVIDENCE:
<raw path:line excerpts, command outputs, or primary sources gathered in Phase 1.5 in response to Round 1 MISSING_EVIDENCE requests or factual checks; "none" if everything is inline in OBJECTIONS>

OBJECTIONS:
O1 on "<the senior's exact line>": <evidence: path:line, a measured fact, a quoted source>. <one neutral question>
O2 ...
```

Rules for an objection:

- It quotes one line of the answer, targets a factual premise of it, and carries verifiable evidence the senior could not see: repository `path:line` excerpts, measurements, or primary sources. No evidence, no objection; a pure judgment call is never one.
- Neutral: state the evidence and ask how the point holds. Never name the answer you want, never write "reconsider", "are you sure", or "the others disagree": a named target or bare pushback makes models cave.
- At most 3 objections per senior, the ones that could change the decision.
- No secrets, credentials, private hostnames, raw logs, or unrelated code, as in Round 1.

## Example

```text
YOUR ANSWER:
FATAL: the shared Codex login will hit rate limits when two panel members run in parallel.

FETCHED_EVIDENCE:
none

OBJECTIONS:
O1 on "the shared Codex login will hit rate limits when two panel members run in parallel": two benchmark runs
executed both members concurrently with zero 429 responses; each run is ephemeral and a panel runs at most
once per invocation. What would make the limit hit at this volume?
```
