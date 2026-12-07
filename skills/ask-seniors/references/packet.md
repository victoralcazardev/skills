# Senior packet

At most ~1000 tokens. Fill every section; write "none" when a section is empty. The seniors are expensive in
what they write, not in what they read: give them the context a decision needs, and keep the questions closed.

```text
DECISION: <what is being decided, one sentence>
CONTEXT: <the system and the situation, only what the decision depends on; at most 5 lines>
OPTIONS: <2-3 alternatives considered, each with why it lost>
CHOSEN: <the current choice and why>
SETTLED: <what is decided and not up for review: user decisions, hard constraints>
EVIDENCE: <measured facts, numbers, sources; mark guesses as guesses>
UNKNOWNS: <what nobody knows yet>
QUESTIONS: <at most 3, closed: "A or B?", "Is X enough for Y?"; each able to change the plan>
```

Never include: secrets, credentials, private hostnames, personal data, logs, long code, your own verdict.

## Example

```text
DECISION: How junior reviewer models get repository access.
CONTEXT: A bash runner sends one packet to 3 cheap models in parallel (Gentle Shell and Codex CLIs). They must
read the repo to check claims; their CLIs can read any file the user can read.
OPTIONS: (a) paste the diff in the packet: no access, but models guess about code they cannot see. (b) the CLIs'
own read-only modes: they block writes, not reads outside the repo.
CHOSEN: (c) a bwrap jail: system read-only, $HOME and /tmp empty, the repo read-only, each CLI's own login dir.
SETTLED: juniors get read-only repo access (user decision); no run cap.
EVIDENCE: jail tested with both CLIs: they read README.md, a canary in $HOME is invisible, writes fail.
UNKNOWNS: whether a CLI writes caches outside its login dir and breaks under the jail.
QUESTIONS: Q1 Is exposing each CLI's own login dir to its model an acceptable residual risk? Q2 Should the jail
also cut the network except the provider endpoint?
```
