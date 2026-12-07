# Launching a cheap scout per harness

| Harness | How |
| --- | --- |
| Gentle Shell | `subagent_run` with `agent: "gentle-ai-explore"` and the brief as `task`; launch every scout in one assistant message. Read-only local and web tools (uses the configured explore profile model) |
| omp | `task` with `agent: "scout"` (configured fast scout model, e.g. Haiku) |
| Claude Code | Agent tool with `model: "haiku"` (aliases only: `haiku`, `sonnet`, `opus`); the built-in Explore agent is not cheap |
| Other | Cheapest subagent available; none: search inline |

Claude Code drops the per-call model silently when `CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1` is set or the alias falls outside `availableModels`; `/tasks` shows the model each subagent ran on. Source: https://code.claude.com/docs/en/sub-agents (checked 2026-10-29).
