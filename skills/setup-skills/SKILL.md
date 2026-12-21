---
name: setup-skills
description: "Trigger: /setup-skills, configure skills, set up pools or preferences. Explore installed CLIs and create ~/.config/skills/ configs interactively."
disable-model-invocation: true
license: Apache-2.0
metadata:
  author: "Victor Alcazar"
  version: "1.0"
---

## Activation Contract

Run only when the user invokes `/setup-skills` (first-time setup or reconfiguration). Scaffolds user-local configuration under `${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/` so multi-model panels (`ask-seniors`, `seniors-council`, `ask-juniors`), preferences, and optional hooks (`checkpoint`) work without editing repo files.

## Hard Rules

- **Read-only until confirmed:** Steps 1–3 never create directories or write files. Write only after explicit user confirmation of the full draft preview.
- **No secrets on disk:** Never write API keys, OAuth tokens, passwords, or private credentials into any file under `~/.config/skills/`, and never read or print auth files during exploration.
- **Respect `$SKILLS_CONFIG_DIR`:** Resolve `config_dir="${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}"` in every step so custom and test paths work cleanly.
- **Skip irrelevant sections:** Do not ask about pools or hooks the user does not intend to use or lacks CLIs for. Preserve untouched existing files.

## Decision Gates

| Finding | Action |
| --- | --- |
| `bwrap` missing | Warn that `ask-seniors`, `seniors-council`, and `ask-juniors` require `bwrap` and refuse to run unconfined; still allow writing `preferences.env` or pools for later |
| Fewer than 2 panel CLIs (`codex`, `claude`, `agy`, `gentle-shell`) installed | Skip `seniors-pool.tsv` interview (note that 2+ providers are needed for an independent panel) |
| No repo-capable CLI (`codex`, `claude`, `gentle-shell`) installed | Skip `juniors-pool.tsv` interview (`agy` has no repo mode) |
| User does not use `checkpoint` or has no local quota script | Skip `quota-check.sh` cleanly (`checkpoint` defaults to `unmeasured`) |
| Existing config files found in `$config_dir` | Report them in Step 1; offer to keep, update, or overwrite only the files the user chooses |

## Execution Steps

### Step 1 — Explore (read-only)

Run one read-only shell command to inspect:
1. Installed CLIs and tools (`command -v`):
   - **Panel backends:** `claude`, `codex`, `agy`, `gentle-shell`
   - **Other harnesses (informational):** `omp`, `opencode`
   - **Support tools:** `bwrap` (required jail for panels), `gitleaks` (secret scanning), `jq` (JSON parsing)
2. Target config directory `config_dir="${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}"` and existing files: `preferences.env`, `seniors-pool.tsv`, `juniors-pool.tsv`, `quota-check.sh` (present/non-empty, plus `+x` on `quota-check.sh`).
3. Related skills installed alongside this skill or in the active skills directory (`ask-seniors`, `seniors-council`, `ask-juniors`, `checkpoint`) to know which sections are relevant.

Present a compact **Ready vs Missing** summary table. Done when every CLI, tool, and existing config file is reported without modifying disk.

### Step 2 — Interview (short, recommended-first)

Ask in short batched steps (interactive question tool when available, else concise numbered options). Lead every choice with the recommended default so the user can accept in a word. Skip sections settled by Step 1 or declined by the user. Consult [templates](references/templates.md) for schemas and starter rows.

1. **Language & defaults (`preferences.env`):**
   - `SKILLS_LANGUAGE`: report/handoff language (recommended: user's current language, e.g., `en` or `es`).
   - `CONSULT_DEFAULT_DEPTH`: `standard` (recommended — concise review) or `deep` (fuller dossier and answers).
   - Optional isolated login dirs (`CODEX_CONSULT_HOME`, `CLAUDE_CONSULT_DIR`): recommended **unset** (use each CLI's default); set only if the user keeps dedicated consult logins separate from interactive sessions.
2. **Senior panel pool (`seniors-pool.tsv`):** ask only if the user plans to use `ask-seniors` / `seniors-council` and has 2+ panel CLIs installed.
   - Recommend 1 strong model per available provider family (e.g., OpenAI via `codex`, Anthropic via `claude`, Google via `agy` or `gs`; `gs` can also reach any other provider configured in Gentle Shell).
   - Explain **family weighting**: adding 2 models from the same provider family counts as 1 family when weighing consensus (shared blind spots), and parallel `claude` members should use separate login dirs in column 6 if OAuth refresh contention occurs.
   - Note optional comma-separated model fallbacks (`a,b`) and optional column 6 login dir override (`codex`/`claude` only).
3. **Junior panel pool (`juniors-pool.tsv`):** ask only if the user plans to use `ask-juniors` and has at least one repo-capable CLI (`codex`, `claude`, `gentle-shell`).
   - Recommend cheap/fast models paired with observable operational checklists (missing pieces & edge cases, verification, consistency).
4. **Optional quota hook (`quota-check.sh` for `checkpoint`):** ask only if the user uses `checkpoint` and has a local read-only quota script; otherwise skip cleanly (`checkpoint` falls back to `unmeasured`).

Done when every applicable section has an explicit choice or skip decision.

### Step 3 — Preview & Confirm

Read [templates](references/templates.md) to format each selected file cleanly. Show the user:
- The exact absolute target path for every file to be written under `"$config_dir"`.
- The full draft contents of each file (confirming zero secrets/tokens/keys).
- Which existing files (if any) will be overwritten vs kept untouched.

Stop and wait for explicit user confirmation (or requested edits) before proceeding to Step 4.

### Step 4 — Write & Smoke-Verify

After explicit confirmation:
1. Create `"$config_dir"` (`mkdir -p`) and write only the confirmed files.
2. Run the verification checks from [templates](references/templates.md):
   - Every written `*-pool.tsv`: valid TAB-separated 5- or 6-column rows, valid member names (`[A-Za-z0-9_-]+`), valid backends (`codex|claude|gs|agy` for seniors; `codex|claude|gs` for juniors), no duplicate fallback models, column 6 used only on `codex`/`claude`, or `agy` in the senior pool.
   - `preferences.env` (if written): `bash -n` syntax check and secret-pattern check.
   - `quota-check.sh` (if written): `chmod +x` and `bash -n` syntax check.
3. Report the summary and an optional manual smoke-test command from [templates](references/templates.md) (substituting the resolved `ask-seniors` path from Step 1 when known).

## Output Contract

```markdown
**Config dir:** `<resolved $config_dir>`
**Written:** `<file>: <ok | skipped>` (one line per file)
**Verification:** `<TSV / syntax / chmod +x check results>`
**Next step (optional):** `<one safe smoke-test command for the configured skills>`
```

## References

- [templates](references/templates.md): schemas, starter templates for `preferences.env`, `seniors-pool.tsv`, `juniors-pool.tsv`, `quota-check.sh`, verification checks, and smoke-test commands.
