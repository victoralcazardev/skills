# Launching a Cheap Repo Scout per Harness

Pick the cheapest read-only subagent available in your active harness and dispatch disjoint scouts in parallel in a single assistant turn.

When the user's or host's instructions name a dispatcher or model for exploration, use that and ignore this table.

| Harness | Recommended mechanism | Model / sandbox notes |
| --- | --- | --- |
| **Claude Code** | `Agent` (or `Task`) tool with `subagent_type: "Explore"` or a read-only explore prompt; launch all disjoint scouts in one turn | Pass `model: "haiku"` (aliases: `haiku`, `sonnet`, `opus`) so exploration stays fast and cheap; built-in `Explore` is not guaranteed cheap without an explicit alias. Check `/tasks` to verify active subagent models (`CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1` or `availableModels` can override per-call `model`). |
| **Antigravity** | `invoke_subagent` with `TypeName: "research"` and the filled brief as `Prompt`; launch all disjoint scouts in one turn and wait reactively for replies | Use `Model: "flash_lite"` (default for fast file/symbol mapping) or `Model: "flash"` (denser multi-file traces). `research` runs in a read-only, no-network sandbox — ideal for local repo mapping. |
| **Gentle Shell** | Configured explore/scout subagent (e.g., `subagent_run` with `agent: "gentle-ai-explore"` or parallel read-only subagents) with the filled brief as `task` | Uses the configured explore profile model; dispatch all scouts in a single assistant turn. |
| **Codex** | Parallel read-only subagents / background workers when enabled in the session | If subagents are unavailable or disabled, fall back to batched read-only commands (`rg`, `git grep`, bounded file reads) in the parent. |
| **OpenCode** | `task` tool with an `explore` (or read-only) subagent on a fast/cheap model | Launch disjoint scouts in parallel; keep the subagent strictly read-only. |
| **`omp`** | `task` tool with `agent: "scout"` (or configured read-only explore subagent) | Uses the configured fast/cheap scout model; launch disjoint scouts in parallel. |
| **Cursor** | Parallel read-only subagents (when enabled) or targeted codebase search scoped per folder/layer | Keep each scout or search pass bounded to a disjoint directory or concern. |
| **Inline fallback** | No subagents available (or delegation disabled): batch targeted read-only searches (`rg`, `fd`, `git grep`) and small line-bounded reads directly in the parent | Immediately distill results into `path:line` facts so raw file dumps do not bloat parent context. |

## Portability Rules

- **Read-only always:** prefer sandboxed or read-only explore agents; scouts must never edit files or run destructive commands.
- **Parallel fan-out:** whenever the harness supports multiple tool calls in one turn, dispatch all independent scouts together rather than sequentially.
- **Parent verification:** always open the exact `path:line` cited by a cheap scout before editing code or basing a critical design decision on it.
