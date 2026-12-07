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

## Packaging Notes

- `npx skills add` (tested with `skills` CLI `1.10.1`) copies each skill with its `agents/`, `references/`, and `scripts/` directories, keeps script executable bits in both symlink and `--copy` modes, and resolves the sibling `../ask-seniors/scripts/consult.sh` path when the skills are installed together.
- `seniors-council` and `ask-juniors` depend on `ask-seniors`: a selective `-s` install without it exits `2` with an install hint.
- Plan handoffs stay under 220 characters and point at a plan with an embedded `## Execution Protocol`, for example:
  `/goal Execute docs/plans/<slug>.md wave by wave per Execution Protocol; print a 2-line <lang> update after each wave. Pause at human gates; stop on 2 failures.`
