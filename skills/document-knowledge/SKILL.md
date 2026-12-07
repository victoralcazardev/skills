---
name: document-knowledge
description: "Trigger: after research, a decision with alternatives, a hard-won gotcha, or when the user repeats context; /document-knowledge. Persist non-derivable project knowledge into the repo's canonical docs."
license: Apache-2.0
metadata:
  author: victor
  version: "1.0"
---

## Activation Contract

Run after research, a decision between real alternatives, a hard-won gotcha, when the user repeats context, or on `/document-knowledge`. The goal: the repo keeps the knowledge so nobody has to repeat it, without documentation bloat.

## Hard Rules

- One fact, one place: update the existing doc that owns the topic before creating anything.
- Root `AGENTS.md` / `CLAUDE.md`: edit only after the user confirms, and only one-line pointers.
- Engram holds personal and cross-repo knowledge only; never copy repo content into it.
- Never write secrets, tokens, credentials, private hostnames or personal data into docs; reference where they live instead.
- Read-only session: propose the edits, write nothing.
- Mark anything not verified in this session as `unverified` or `user-stated`.
- Leave committing to `work-unit-commits`, ODD, or `close-session`; produce no commit or commit message.

## Decision Gates

**Write gate.** Write only when the knowledge is not derivable from code, git, or existing docs AND (the user repeated it OR it was hard-won). Otherwise skip it and say why in one line.

**Destination (first fit wins).**

1. The existing doc of that kind, updated in place.
2. One line in the nearest area-level nested `AGENTS.md`.
3. The default layout, created lazily (`references/layout.md`).

**Branch.** Knowledge that is true for the whole repo (lessons, `AGENTS.md`, decision logs, glossary) goes to the default branch in the main checkout, even when the session works in a feature worktree: a worktree that is removed or never merged loses it. Knowledge about the feature itself stays with the feature.

**Permissions.**

| Tier | Actions |
| --- | --- |
| Direct | Update an existing doc; add one line to a nested area `AGENTS.md` |
| Confirm | New doc, structural change, deletion, root `AGENTS.md` / `CLAUDE.md` pointer, skill proposal |
| Propose only | Everything, when the session is read-only |

**Skill proposal.** Propose a new skill only when a procedure ran 2+ times and has decisions or gates.

## Execution Steps

1. **Discover.** List existing docs, indexes (`docs/README.md`, README doc tables), and nested `AGENTS.md` files. Done when you know which doc, if any, already owns each topic.
2. **Classify** each item by kind (`references/layout.md`) and apply the write gate.
3. **Choose the destination** with the order and permission tier above; ask once for every Confirm item together.
4. **Delegate** when the kind has an owner:
   - ADR (hard to reverse, surprising, real trade-off): `domain-modeling`.
   - Research needing cited primary sources: `research`.
   - Doc shape for a new or restructured doc: use the `cognitive-doc-design` skill if available in your agent skills directory (deferring to repo templates); otherwise keep the doc concise and scannable.
   - Approved new skill: use the `skill-creator` skill (and its local `references/`) if available in your agent skills directory; otherwise follow `writing-for-agents` if available.
5. **Write or update.** Capture, scaled to the content (none is mandatory): what, why, evidence or sources, alternatives with rejection reasons, risks or limits, status (`validated` | `partial` | `open`), next steps. Match the repo's existing format.
6. **Supersede** obsolete docs by prepending `> Superseded by <link> (YYYY-MM-DD)`. Delete only with confirmation. ADRs use `domain-modeling` status instead.
7. **Index.** Update existing indexes for every new or superseded doc. Create `docs/README.md` only when this run creates `docs/`.

## Output Contract

```markdown
**Written:** <path: one-line summary, per edit or proposal>
**Skipped:** <item: reason>
**Unverified:** <claims recorded as unverified or user-stated>
```

## References

- `references/layout.md`: default layout and doc-kind table.
