# ask-juniors setup

- **Recommended first step:** Run `/setup-skills` to generate `~/.config/skills/juniors-pool.tsv` interactively (no secrets are ever written).
- **Pool lookup:** `ask-juniors.sh` reads `${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/juniors-pool.tsv`, falling back to `references/pool.example.tsv` (printing a `/setup-skills` hint to stderr). Pass `--pool <file>` to override for a single run. Requires `ask-seniors` installed alongside `ask-juniors` (shared `consult.sh` runner).
- **Diff & depth flags:**
  - `--diff <base>`: appends `git diff --stat <base>` and `git diff <base>` (capped at 60 KB) to the packet automatically; exits `2` if `<base>` is not a valid commit ref.
  - `--depth standard|deep`: optional depth setting passed through to `consult.sh`.
- **Backends:** `gs` runs `gentle-shell -- -p` with everything optional off (~8k input tokens/call; Gentle Shell holds keys via `/login <provider>`); `codex` and `claude` use their own CLI logins (see `../../ask-seniors/references/setup.md`). A member from the orchestrator's own model family adds the least independence.
- **Confinement & repo mode:** Every member runs inside a `bwrap` jail (system read-only; `$HOME`, `/tmp`, and user-data mounts empty; only its CLI, login dir, and scratch dir visible; `bwrap` is required — `consult.sh` exits `2` if absent and never runs unconfined) and reads a snapshot of tracked and untracked files, never gitignored ones. Claude also refuses reads outside the repo. Codex and Claude keep a writable login dir so OAuth refreshes persist; Gentle Shell's writes vanish.
- **Timeout:** `CONSULT_TIMEOUT` sets the per-member limit in seconds (wrapper default: `600`). Repo mode requires a git repository.
