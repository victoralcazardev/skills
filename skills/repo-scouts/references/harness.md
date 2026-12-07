# Launching a cheap repo scout per harness

| Harness | How |
| --- | --- |
| Gentle Shell | `subagent_run` with `agent: "gentle-ai-explore"` and the filled brief as `task`; launch all scouts in one assistant message (uses the configured explore profile model) |
| omp | `task` with `agent: "scout"` (configured fast scout model, e.g. Haiku) |
| Claude Code | Agent tool with `model: "haiku"` (read-only explore prompt) |
| Other | Cheapest read-only subagent available; none: inspect inline with targeted search |
