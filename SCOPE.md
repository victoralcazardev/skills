# Scope & Non-Goals

This repository contains harness-agnostic agent skills following the open Agent Skills convention (`skills/<name>/SKILL.md` plus optional `agents/openai.yaml`, `references/`, and `scripts/`).

## In Scope

- Reusable, portable agent skills across coding harnesses (Claude Code, Codex, Antigravity, OpenCode, Cursor, Gentle Shell, `omp`, and CLI fallbacks).
- Separation between public skill logic (this repository) and user-specific configuration (`${SKILLS_CONFIG_DIR:-~/.config/skills}/`).
- Offline-testable helper scripts with strict confinement guarantees (for example, `bwrap` enforcement in multi-model consultations — never silently unconfined).
- Experimental Linux/git solo-developer session workflows (`close-session`, `checkpoint`), explicitly labelled as `Linux / experimental`.

## Non-Goals

- **No credentials, personal account names, or machine-specific paths.** All personal model pools, quota hooks, and preferences live in `~/.config/skills/` outside this repository.
- **No speculative cross-harness adapter frameworks.** Skills degrade cleanly using plain instructions and optional local hooks instead of maintaining fragile vendor-specific runtime wrappers.
- **No unpinned auto-execution on headless nodes.** Production/headless consumers should pin a commit or release tag via `git`.
- **No bundled third-party skills.** External skills are referenced as optional capabilities (*"if available, otherwise..."*), never vendored here.

## Empirical Validation Notes

### `npx skills add` script packaging (Phase 2 spike)

Validated with `skills` CLI `1.10.1` in throwaway `HOME="$TMP_HOME"` and `XDG_CONFIG_HOME="$TMP_XDG"` directories (never touching real `$HOME`):

- **Commands tested:**
  - Default (symlink) mode, local path:
    `HOME="$TMP_HOME" XDG_CONFIG_HOME="$TMP_XDG" npx -y skills add <repo> -g -y -a claude-code codex -s ask-seniors seniors-council close-session`
  - Copy mode: same command with `--copy`.
  - Git clone source: same command with `file://<repo>` instead of `<repo>`.
  - Partial install: `-s seniors-council ask-juniors` (omitting `ask-seniors`).
- **Installed layout:**
  - **Default mode** (both local path and `file://` git clone): copies each skill (including `agents/`, `references/`, `scripts/`) into the universal canonical directory `$TMP_HOME/.agents/skills/<skill>/` (used by Codex) and writes `$TMP_HOME/.agents/.skill-lock.json`. Creates a directory-level relative symlink at `$TMP_HOME/.claude/skills/<skill> -> ../../.agents/skills/<skill>`.
  - **`--copy` mode**: writes independent full copies into both `$TMP_HOME/.agents/skills/<skill>/` and `$TMP_HOME/.claude/skills/<skill>/` (no symlinks).
- **Executable bits (`test -x`):** Preserved (`0755`) on all 8 scripts across default mode (local path and `file://` clone) and `--copy` mode, under both `.agents/skills/` and `.claude/skills/`:
  - `ask-seniors/scripts/ask-seniors.sh`, `ask-seniors/scripts/consult.sh`
  - `seniors-council/scripts/council-reply.sh`
  - `close-session/scripts/cleanup-worktree.sh`, `ignored-safe.sh`, `integrate.sh`, `repo-lock.sh`, `resolve-reviewer-model.sh`
- **Sibling relative path resolution:**
  - With `ask-seniors` and `seniors-council` installed together, invoking `council-reply.sh openai "$TMP_DIR/missing.md"` from both `$TMP_HOME/.agents/skills/` and `$TMP_HOME/.claude/skills/` (symlinked and `--copy`) resolves `../ask-seniors/references/pool.example.tsv` and executes `../ask-seniors/scripts/consult.sh`, returning `consult.sh`'s exit `2` (`consult: empty or missing file`) — not `No such file or directory` or `Permission denied`.
  - `ask-seniors/scripts/ask-seniors.sh "$TMP_DIR/missing.md"` executes `consult.sh` and returns exit `2`.
  - `close-session/scripts/cleanup-worktree.sh` invoked from both `.agents/skills/` and `.claude/skills/` returns exit `2` on missing args and exit `0` against a throwaway git repo (resolving sibling `ignored-safe.sh` via `BASH_SOURCE[0]`).
  - **Partial-install edge case:** Installing only `-s seniors-council` or `-s ask-juniors` without `ask-seniors` breaks the `../ask-seniors/scripts/consult.sh` sibling lookup (exit `2` on missing example pool when unconfigured; bash exit `127` when a user pool exists in `$XDG_CONFIG_HOME/skills/`).
- **Packaging adjustments for Phase 3 & Phase 4:**
  - No bundling workaround or chmod shim is needed for `npx skills add` or `.claude-plugin/{plugin,marketplace}.json`; the flat `skills/<name>/` layout and sibling paths work as-is when installed together.
  - Phase 3 (Task 14): add an explicit check for `../ask-seniors/scripts/consult.sh` in `council-reply.sh` and `ask-juniors.sh` so a partial `-s` install without `ask-seniors` exits `2` with a clear install hint instead of bash exit `127`.
  - Phase 4 (Task 18): document in `README.md` that selective `-s` installs of `seniors-council` or `ask-juniors` must include `ask-seniors`.

### `<220`-char handoff + mid-wave progress protocol (Phase 2 spike)

Validated **2/2 PASS** in clean-context subagent trials (plain `208`-char and `/goal` `210`-char single-line handoffs pointing to a wave plan with an embedded `## Execution Protocol`):

- **Parallel wave dispatch:** Referencing `per Execution Protocol` in the `<220`-char prompt reliably triggers simultaneous subagent dispatch for `[parallel]` waves without repeating parallel instructions in the handoff line.
- **Turn-boundary anti-stall rule:** Emitting the 2-line progress update alongside the plan `[x]` edit or the next wave's tool call (never in a tool-less turn) ensures visible updates between waves without stalling autonomous loops.
- **Validated `<220`-char templates** (160 chars `/goal`, 154 chars plain with `docs/plans/<slug>.md`):
  - `/goal Execute docs/plans/<slug>.md wave by wave per Execution Protocol; print a 2-line <lang> update after each wave. Pause at human gates; stop on 2 failures.`
  - `Execute docs/plans/<slug>.md wave by wave per Execution Protocol; print a 2-line <lang> update after each wave. Pause at human gates; stop on 2 failures.`
