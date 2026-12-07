# Report template

````markdown
## Improved plan
<the full plan, or "updated in <path>" plus a short outline>

Write each step as:
N. <action> | files: <paths> | check: <command or observable result> | done when: <acceptance>
   Precaution: <only where a weaker agent could go wrong>

## Changes
| # | Finding (evidence) | Change | Impact |
| --- | --- | --- | --- |

## Assumptions
- <assumption> (unverified | user-stated | checked: <evidence>)

## Decisions taken
- <each decision the user made in the Ask step, so the `/goal` run needs no question; otherwise "none">

## Criteria
| Criterion | Score | Evidence |
| --- | --- | --- |

## Summary
<four short plain lines in the user's language: what we are doing, the whole plan, what is left, the benefits>

## Implementation prompt
```text
<filled implementation prompt, shape below>
```
````

Implementation prompt shape. Fill every placeholder and keep it under about 25 lines. It starts with `/goal ` so
the whole implementation runs as one uninterrupted phase, and the new session leads the work as orchestrator, so
the user never has to add either by hand. For a plan small enough to implement now (decision gate), drop the
orchestrator, worktree and subagent lines.

```text
/goal Repository: <absolute path>. Read <AGENTS.md path> first, then the plan: <path to the plan file, or the numbered steps inline>.
You are the orchestrator and lead of this work: run the plan step by step and verify every result. Launch writer subagents in parallel only when two or more units have files that do not overlap and each is several minutes of work; give mapping and research to a read-only explore subagent; otherwise do the work yourself.
Check the real state first: `git status --short` and `git log --oneline -15`. If the plan disagrees with the repo, the repo wins: note the difference in the plan before continuing.
Work in a new worktree from <default branch>. Give each subagent absolute worktree paths, the plan path and its step.
Goal: <one sentence>.
Constraints: <settled decisions, files out of scope, no new dependencies unless listed>.
All decisions are taken; do not ask me questions. Human gates: <paid runs, deploys, changes outside the repo such as global agent/user config directories; or "none">: mark that step waiting-human, skip it and continue with the rest.
Do the steps in order. After each step, run <check command>, confirm <expected result> and record it in the plan. Then give me a report of two or three short lines in <user language>: what is done, the check result, what comes next; after each phase, one line on where the whole plan stands.
If a check fails twice, or a step needs a decision the plan does not make, end the goal as blocked and report why.
Done when: <global acceptance criteria>.
Report: the changed files, the checks you ran with their real results, and anything left pending.
```
