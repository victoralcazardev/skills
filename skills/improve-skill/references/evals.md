# Lightweight Regression Eval Convention (`evals/`)

Keep skill changes from silently regressing by defining **2–3 fast regression cases** before editing and verifying them after editing in a clean context. No external eval framework is required; if the repo already has an eval runner, add the cases to that runner instead.

## File Convention

Store optional persisted cases inside the skill directory at `<skill-dir>/evals/cases.yaml` (create `evals/` only when persisting cases for a skill that failed in practice):

```yaml
skill: <skill-name>
cases:
  - id: trigger-primary
    kind: trigger # trigger | behavior | negative
    prompt: "<realistic user request in the language the user prompts in>"
    expect:
      - "Activates <skill-name> (or follows its workflow without extra prompting)"
    forbid:
      - "Silently skips the skill or asks redundant setup questions"

  - id: behavior-regression
    kind: behavior
    prompt: "<failing request distilled from the real session, free of secrets>"
    expect:
      - "<observable output shape, gate, or rule that matches the accepted version>"
    forbid:
      - "<the exact wrong behavior that previously occurred>"

  - id: negative-near-miss
    kind: negative
    prompt: "<plausible look-alike request that belongs outside this skill>"
    expect:
      - "Does not activate <skill-name>, or stops cleanly at its Activation Contract / Decision Gate"
    forbid:
      - "Applies <skill-name>'s edits or procedure to an out-of-scope request"
```

## Case Design Rules

- **Start with 2–3 fast cases** covering the failure mode plus its boundary:
  - *Activation fix:* 1 missed positive `trigger` + 1 already-working `trigger` + 1 near-miss `negative` case.
  - *Behavior / consistency / quality fix:* 1 failing `behavior` case + 1 already-working `behavior` case + 1 `negative` boundary case.
- **Make assertions observable:** check concrete outputs, gates, or refusals rather than vague style judgments.
- **Keep prompts self-contained and sanitized:** strip secrets, credentials, personal paths, and private hostnames before saving under `evals/`.

## Before / After Protocol

1. **Before editing (baseline):** write the 2–3 cases and record each case's baseline status (`FAIL` for the reproduced failure, `PASS` for existing working behavior and negative boundary).
2. **After editing (clean context):** run the same 2–3 cases in a clean subagent without this conversation's history (or a fresh turn/session if subagents are unavailable), supplying only the edited `SKILL.md` and each case prompt.
3. **Compare and report:** record `case id: before -> after` in the verification output. Keep the edit only when the failing case flips `FAIL -> PASS` and no existing case regresses (`PASS -> FAIL`).
4. **Persist selectively:** save `<skill-dir>/evals/cases.yaml` when the repo keeps skill evals or the user approves keeping regression cases alongside the skill.
