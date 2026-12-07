# Senior packet

Choose the size matching `--depth`:
- **`standard` (default):** at most ~1000 tokens — quick architectural second opinion.
- **`deep` (recommended for high-stakes plans & `seniors-council`):** curated **3–4k token dossier** assembled in Phase 0 with **raw `path:line` excerpts** (not only paraphrased summaries), so seniors judge real code/config facts rather than the orchestrator's framing.

Fill every section; write `"none"` when a section is empty. Seniors cost what they write, not what they read: give them concrete evidence and closed questions.

```text
DECISION: <what is being decided, one sentence>
CONTEXT: <the system and the situation, only what the decision depends on; at most 5 lines>
OPTIONS: <2-3 alternatives considered, each with why it lost>
CHOSEN: <the current choice and why>
SETTLED: <what is decided and not up for review: user decisions, hard constraints>
EVIDENCE: <measured facts, numbers, sources; mark guesses as guesses>
EVIDENCE_EXCERPTS: <raw path:line snippets (code, config, schema, or test output) that the decision hinges on; "none" if purely conceptual>
UNKNOWNS: <what nobody knows yet>
QUESTIONS: <at most 3, closed: "A or B?", "Is X enough for Y?"; each able to change the plan>
```

Never include: secrets, credentials, private hostnames, personal data, raw logs, full unrelated files, or your own verdict.

## Example

```text
DECISION: How junior reviewer models get repository access.
CONTEXT: A bash runner sends one packet to 3 cheap models in parallel. They must read the repo to check claims;
their CLIs can read any file the user can read.
OPTIONS: (a) paste the diff in the packet: no access, but models guess about code they cannot see. (b) the CLIs'
own read-only modes: they block writes, not reads outside the repo.
CHOSEN: (c) a bwrap jail: system read-only, $HOME and /tmp empty, the repo read-only, each CLI's own login dir.
SETTLED: juniors get read-only repo access (user decision); no silent unconfined fallback.
EVIDENCE: jail tested with all backends: they read tracked/untracked files, a canary in $HOME is invisible, writes fail.
EVIDENCE_EXCERPTS:
  scripts/consult.sh:39  command -v bwrap >/dev/null || { echo "consult: needs bwrap ..." >&2; exit 2; }
  scripts/consult.sh:93  a+=(--tmpfs /tmp --dev /dev --proc /proc --die-with-parent --unshare-pid)
UNKNOWNS: whether a CLI writes caches outside its login dir and breaks under the jail.
QUESTIONS: Q1 Is exposing each CLI's own login dir to its model an acceptable residual risk? Q2 Should the jail
also cut the network except the provider endpoint?
```
