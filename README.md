<div align="center">

# Agent Skills

**Harness-agnostic, evidence-first workflows for AI coding agents.**

[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
[![Skills](https://img.shields.io/badge/skills-14-10b981.svg)](#skills-catalog)
[![Harnesses](https://img.shields.io/badge/harnesses-Claude%20%7C%20Codex%20%7C%20Antigravity%20%7C%20Gentle%20Shell%20%7C%20OpenCode%20%7C%20omp%20%7C%20Cursor-6366f1.svg)](#harness-compatibility)
[![CI](https://github.com/victoralcazardev/skills/actions/workflows/ci.yml/badge.svg)](https://github.com/victoralcazardev/skills/actions/workflows/ci.yml)

*Research faster · Plan in parallel waves · Consult jailed multi-model panels · Harden & document · Close sessions safely*

</div>

---

## Why This Repo

Most agent skill packs lock you into a single tool, bloat your context window with always-on instructions, or leak personal paths and model configs into shared prompts.

This repository separates **portable skill logic** (here) from **personal configuration** (`~/.config/skills/`):

- **Works everywhere:** flat `skills/<name>/SKILL.md` layout + synced `agents/openai.yaml` policies for Claude Code, Codex, Antigravity, Gentle Shell, OpenCode, `omp`, and Cursor.
- **Zero context bloat for heavy workflows:** high-cost, destructive, or setup skills declare `disable-model-invocation: true` + `allow_implicit_invocation: false` so they load *only* when you invoke them.
- **Strict confinement:** multi-model panel scripts execute every reviewer inside a Linux `bwrap` jail (`exit 2` if `bwrap` is absent — never silently unconfined).
- **Zero credentials or machine coupling:** pools, preferences, and optional quota hooks live in `~/.config/skills/` (generated interactively via `/setup-skills`).

---

## How the 5 Modules Fit Together

```mermaid
flowchart LR
    S["/setup-skills (one-time config)"] -. "~/.config/skills/" .-> M3

    subgraph M1["1. Discovery"]
        RS["repo-scouts"]
        IS["internet-scouts"]
    end

    subgraph M2["2. Planning"]
        WP["write-plan"]
        IP["improve-plan"]
        P2E["plan-to-execution"]
    end

    subgraph M3["3. Multi-Model Panels"]
        AS["ask-seniors"]
        SC["seniors-council"]
        AJ["ask-juniors"]
    end

    subgraph M4["4. Quality & Knowledge"]
        HD["hardening"]
        DK["document-knowledge"]
        IM["improve-skill"]
    end

    subgraph M5["5. Session Lifecycle (Linux / experimental)"]
        CP["checkpoint"]
        CS["close-session"]
    end

    M1 --> M2
    M2 --> M3
    M3 --> M4
    M4 --> M5
```

---

## Skills Catalog

### 1. Discovery & Research

| Skill | Invocation | What it does |
| --- | --- | --- |
| [`repo-scouts`](skills/repo-scouts/SKILL.md) | Model-invoked | Parallel read-only codebase exploration across multi-harness subagents with exact `path:line` evidence. |
| [`internet-scouts`](skills/internet-scouts/SKILL.md) | Model-invoked | Parallel external docs/web research with explicit current-date freshness checks (`stale?` / `unverified` flags). |

### 2. Planning & Execution (2+1 Suite)

| Skill | Invocation | What it does |
| --- | --- | --- |
| [`write-plan`](skills/write-plan/SKILL.md) | Model-invoked | Writes atomic Orchestrator v2 plans (1–3 files per task, `[parallel]`/`[serial]` waves, embedded Execution Protocol, `<220`-char `/goal` + plain handoffs). |
| [`improve-plan`](skills/improve-plan/SKILL.md) | Model-invoked | Audits and hardens an existing plan against repo facts and the Orchestrator v2 schema before implementation. |
| [`plan-to-execution`](skills/plan-to-execution/SKILL.md) | **User-invoked** | Zero-context-load converter for handing a plan to a single weaker or local unattended executor via micro-slices and a ledger. |

### 3. Multi-Model Panels

| Skill | Invocation | What it does |
| --- | --- | --- |
| [`ask-seniors`](skills/ask-seniors/SKILL.md) | **User-invoked** | One blind parallel review of a high-stakes decision by strong models from distinct provider families (`--depth standard\|deep`, `--with-repo`). |
| [`seniors-council`](skills/seniors-council/SKILL.md) | **User-invoked** | **Evidence-First Council:** Phase 0 raw `path:line` dossier → blind Round 1 → Phase 1.5 scout evidence fetch → one stateless rebuttal round. |
| [`ask-juniors`](skills/ask-juniors/SKILL.md) | Model-invoked | Cheap parallel operational critique of a plan or diff (`--diff <base>`) inside a read-only `bwrap` repo jail. |

### 4. Quality, Knowledge & Meta

| Skill | Invocation | What it does |
| --- | --- | --- |
| [`hardening`](skills/hardening/SKILL.md) | Model-invoked | Structured production-readiness audit across correctness, security, resilience, performance, and **observability** lenses. |
| [`document-knowledge`](skills/document-knowledge/SKILL.md) | Model-invoked | Routes durable discoveries, decisions, and runbooks to the right repo doc (`docs/DECISIONS.md`, `docs/runbooks/`, `AGENTS.md`). |
| [`improve-skill`](skills/improve-skill/SKILL.md) | **User-invoked** | Audits and upgrades a skill with a lightweight `evals/` trigger/behavior/negative regression convention. |

### 5. Session Lifecycle

> [!NOTE]
> Both session skills are **`Linux / experimental`** — built for solo-developer Linux + git workflows with no speculative cross-harness PR/quota frameworks.

| Skill | Invocation | Status | What it does |
| --- | --- | --- | --- |
| [`close-session`](skills/close-session/SKILL.md) | **User-invoked** | `Linux / experimental` | One command per repo (`finish.sh`): merges origin, runs the gate, pushes, updates the main checkout even when other agents are working in it, deploys, and removes only this session's worktree. Then it waits for GitHub Actions (`ci-status.sh`) and fixes what it broke. Commits are secret-scanned. |
| [`checkpoint`](skills/checkpoint/SKILL.md) | Model-invoked | `Linux / experimental` | Checks optional `~/.config/skills/quota-check.sh` (or `unmeasured`), commits WIP safely, and emits a `<220`-char `/goal` + plain resume handoff. |

### Onboarding

| Skill | Invocation | What it does |
| --- | --- | --- |
| [`setup-skills`](skills/setup-skills/SKILL.md) | **User-invoked** | Interactive setup (`/setup-skills`): inspects installed CLIs, previews drafts, and writes `~/.config/skills/` without storing secrets. |

---

## Invocation Policy: Model-Invoked vs User-Invoked

Every skill keeps `SKILL.md` (`disable-model-invocation`) strictly synced with `agents/openai.yaml` (`policy.allow_implicit_invocation`), enforced by [`tests/check-skills.sh`](tests/check-skills.sh):

| Mode | Skills | Context cost | Why |
| --- | --- | --- | --- |
| **Model-invoked** (`allow_implicit_invocation: true`) | `repo-scouts`, `internet-scouts`, `write-plan`, `improve-plan`, `ask-juniors`, `hardening`, `document-knowledge`, `checkpoint` | Lightweight trigger line | Everyday workflows the agent should activate proactively when relevant. |
| **User-invoked only** (`disable-model-invocation: true`, `allow_implicit_invocation: false`) | `ask-seniors`, `seniors-council`, `plan-to-execution`, `improve-skill`, `close-session`, `setup-skills` | **Zero ambient load** | Expensive multi-model panels, git/push actions, specialized local-executor converters, and one-time onboarding run strictly on explicit `/skill` request. |

---

## Quick Start

### Option 1 — `npx skills add` (Recommended for interactive machines)

Install all 14 skills globally across Claude Code, Codex, OpenCode, and other compatible agents:

```bash
npx -y skills add victoralcazardev/skills -g -y
```

Or install a subset with `-s`:

```bash
npx -y skills add victoralcazardev/skills -g -y -s repo-scouts write-plan improve-plan ask-seniors seniors-council setup-skills
```

> [!IMPORTANT]
> Selective `-s` installs of `seniors-council` or `ask-juniors` **must also include `ask-seniors`**, because they share `ask-seniors/scripts/consult.sh` via sibling relative paths.

### Option 2 — Claude Code Plugin Marketplace

This repository ships [`.claude-plugin/marketplace.json`](.claude-plugin/marketplace.json) and [`.claude-plugin/plugin.json`](.claude-plugin/plugin.json):

```bash
claude plugin marketplace add victoralcazardev/skills
claude plugin install evidence-first-skills@victoralcazardev-skills
```

### Option 3 — Manual / Pinned Git Checkout (Recommended for headless nodes & dotfiles)

```bash
git clone https://github.com/victoralcazardev/skills.git ~/src/skills
~/src/skills/scripts/link-skills.sh            # links into ~/.agents/skills (+ ~/.claude/skills & ~/.gemini/config/skills if present)
```

For headless nodes or reproducible environments, pin an exact tag or commit SHA (`git checkout --detach v1.1.0`) rather than running unpinned package installs.

---

## Personal Configuration (`~/.config/skills/`)

All 14 skills work out of the box with clean defaults. To configure your own multi-model pools, language preferences, or local quota hook, run:

```text
/setup-skills
```

Or manage `${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/` directly:

| File | Used by | Purpose |
| --- | --- | --- |
| `seniors-pool.tsv` | `ask-seniors`, `seniors-council` | Tab-separated strong reviewer models (`name`, `backend`, `model`, `effort`, `focus`, optional `login_dir`). |
| `juniors-pool.tsv` | `ask-juniors` | Tab-separated cheap/fast models with operational checklists. |
| `preferences.env` | `ask-seniors`, `seniors-council`, others | Non-secret defaults (`SKILLS_LANGUAGE`, `CONSULT_DEFAULT_DEPTH=standard\|deep`, optional `CODEX_CONSULT_HOME`/`CLAUDE_CONSULT_DIR`, optional `CLOSE_SESSION_REMOTE=1`: `close-session` may push and deploy without asking). |
| `quota-check.sh` *(optional, `+x`)* | `checkpoint` | Read-only quota probe printing JSON (`five_hour`, `seven_day`) or `unmeasured`. When absent, `checkpoint` safely defaults to `unmeasured`. |

> [!CAUTION]
> **Never put API keys or OAuth tokens in `~/.config/skills/`.** Each CLI (`codex`, `claude`, `agy`, `gentle-shell`) manages its own login directory; `consult.sh` mounts only that member's login dir inside an isolated `bwrap` jail (`$HOME`, `/tmp`, `/var/tmp`, and the host D-Bus masked; a member whose login lives in the system keyring gets a proxy to that keyring only) and exits `2` if `bwrap` is unavailable.

---

## Harness Compatibility

| Harness | Discovery root | Parallel scouts | Multi-model panels |
| --- | --- | --- | --- |
| **Claude Code** | `~/.claude/skills` / plugin | `Agent` / `Task` (`Explore`, `haiku`) | Full (`bwrap` on Linux) |
| **Codex** | `~/.agents/skills` | Parallel workers / batched reads | Full (`bwrap` on Linux) |
| **Antigravity** | `~/.gemini/config/skills` | `invoke_subagent` (`research` / `self` `flash`) | Full (`bwrap` on Linux) |
| **Gentle Shell** | `~/.agents/skills` | Configured explore subagent | Full (`bwrap` on Linux) |
| **OpenCode / `omp`** | `~/.agents/skills` | `task` subagent on fast model | Full (`bwrap` on Linux) |
| **Cursor** | `.agents/skills` / rules | Parallel subagents / search | Manual / inline fallback |

---

## Development & Testing

Every validation and behavior suite runs **100% offline** in throwaway temp directories:

```bash
bash tests/run-all.sh          # full offline gate (frontmatter, links, openai.yaml sync, privacy scan, consult jail, close-session)
bash tests/check-skills.sh     # skill metadata, link integrity, invocation sync, and private-leak validator
./scripts/link-skills.sh --dry-run --prune
```

See [`SCOPE.md`](SCOPE.md) for explicit scope boundaries, non-goals, and packaging notes. Security reports: [`SECURITY.md`](SECURITY.md). Licensed under [Apache-2.0](LICENSE).
