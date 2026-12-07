#!/usr/bin/env bash
# What a consultant can read and write from inside consult.sh's bwrap jail (fake CLIs, offline).
# Verifies jail boundaries: ignored files inside a submodule, files beside the CLI executable, user-data mounts,
# persistent writes to Gentle Shell's home, $HOME in non-repo (senior) mode, and isolated account homes.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
run=$root/skills/ask-seniors/scripts/consult.sh
# A node may have bwrap without user namespaces or overlay support: skip there, never fail the gate.
bwrap --ro-bind / / --tmpfs /tmp --dev /dev --proc /proc --unshare-pid --overlay-src /usr --tmp-overlay /usr true 2>/dev/null ||
  { echo "skip consult-security (bwrap missing or unusable)"; exit 0; }
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
export HOME="$t/home" PATH="$t/bin:/usr/bin:/bin" CONSULT_TIMEOUT=20
export CODEX_CONSULT_HOME="$t/codexhome" CLAUDE_CONSULT_DIR="$t/claudedir" GIT_CONFIG_GLOBAL=/dev/null
mkdir -p "$HOME/.gentle-shell/agent" "$HOME/.claude" "$t/bin" "$t/pkg" "$t/codexhome" "$t/claudedir" "$t/sub"
echo SETTINGS >"$HOME/.gentle-shell/agent/settings.json" # what Gentle Shell needs must stay visible
echo AUTH >"$t/codexhome/auth.json"; echo HOME-CANARY >"$HOME/canary"
# Places Gentle Shell keeps transcripts or history.
for h in agent/sessions agent/gentle-agents/sessions agent/gentle-agents/transcripts agent/claude-bridge/sessions \
  agent/desktop/sessions tower/sessions agent/pi-pretty/fff/history.mdb; do
  mkdir -p "$HOME/.gentle-shell/$h"; echo SESSION >"$HOME/.gentle-shell/$h/s1"
done
# Stores no name rule catches (subagent task records, caches, databases): only an allowlist hides them.
mkdir -p "$HOME/.gentle-shell/agent/gentle-agents/tasks" "$HOME/.gentle-shell/agent/web-search-cache"
echo TASK >"$HOME/.gentle-shell/agent/gentle-agents/tasks/t1"; echo CACHE >"$HOME/.gentle-shell/agent/web-search-cache/c1"
echo DB >"$HOME/.gentle-shell/agent/agent.db"
echo PRO-CONFIG >"$HOME/.claude.json"
# Like the real installs: PATH holds symlinks (and the user's own scripts); each CLI lives in its own package dir
# beside its helpers (Codex runs codex-code-mode-host from there).
export CONSULT_FAKE_PATHCANARY=$t/bin/sibling-canary; echo SIBLING >"$CONSULT_FAKE_PATHCANARY"

for r in repo sub; do
  git init -q "$t/$r"; git -C "$t/$r" config user.name T; git -C "$t/$r" config user.email t@example.invalid
done
printf '.env\n' >"$t/sub/.gitignore"; echo tracked >"$t/sub/tracked"
git -C "$t/sub" add . && git -C "$t/sub" commit -qm fixture
echo root >"$t/repo/tracked"; git -C "$t/repo" add . && git -C "$t/repo" commit -qm fixture
git -C "$t/repo" -c protocol.file.allow=always submodule add -q "$t/sub" sub 2>/dev/null
echo SUB-DOTENV >"$t/repo/sub/.env"

# One fake for every backend; it reports what it sees and whether a write to its own login dir survives.
cat >"$t/bin/fake" <<'EOF'
#!/usr/bin/env bash
case ${0##*/} in gentle-shell) own=$HOME/.gentle-shell ;; codex) own=$CODEX_HOME ;; claude) own=${CLAUDE_CONFIG_DIR:-$HOME/.claude} ;; esac
out=; prev=; for a in "$@"; do [ "$prev" = -o ] && out=$a; prev=$a; done
[ "${0##*/}" = gentle-shell ] || cat >/dev/null
r() { cat "$1" 2>/dev/null || echo hidden; }
ans="${0##*/} sub-env=$(r sub/.env) sub-tracked=$(r sub/tracked) sibling=$(r "$CONSULT_FAKE_PATHCANARY") helper=$(r "$(dirname "$0")/helper") home=$(r "$HOME/canary") own-write=$( (echo W >"$own/model-write") 2>/dev/null && echo yes || echo no)"
# Nothing outside the CLI's own needs: no inherited token, not even through /proc, and no host D-Bus session.
ans+=" env-token=${CONSULT_OTHER_TOKEN:-hidden} proc-token=$(grep -qa CONSULT_OTHER_TOKEN /proc/*/environ 2>/dev/null && echo seen || echo hidden) bus=$([ -e "/run/user/$(id -u)/bus" ] || [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && echo seen || echo hidden)"
case ${0##*/} in
  gentle-shell) ans+=" sessions=$(cat "$HOME"/.gentle-shell/{agent/sessions,agent/gentle-agents/sessions,agent/gentle-agents/transcripts,agent/claude-bridge/sessions,agent/desktop/sessions,tower/sessions,agent/pi-pretty/fff/history.mdb}/s1 2>/dev/null | head -1 | grep . || echo hidden) settings=$(r "$HOME/.gentle-shell/agent/settings.json") other=$(cat "$HOME"/.gentle-shell/agent/{gentle-agents/tasks/t1,web-search-cache/c1,agent.db} 2>/dev/null | grep -m1 . || echo hidden)" ;;
  claude) ans+=" pro-config=$(r "$HOME/.claude.json") config-dir=${CLAUDE_CONFIG_DIR:-default}" ;;
esac
if [ -n "$out" ]; then echo "$ans" >"$out"; elif [ "${0##*/}" = claude ]; then jq -nc --arg r "$ans" '{result: $r}'; else echo "$ans"; fi
EOF
chmod +x "$t/bin/fake"
for b in gentle-shell codex claude; do
  mkdir -p "$t/pkg/$b"; cp "$t/bin/fake" "$t/pkg/$b/$b"; echo HELPER >"$t/pkg/$b/helper"; ln -s "$t/pkg/$b/$b" "$t/bin/$b"
done
rm "$t/bin/fake"
printf 'Review.\n' >"$t/prompt"; printf 'GOAL: isolation\n' >"$t/packet"

# An unrelated credential in the orchestrator's environment, and a host session bus address.
uid=$(id -u)
export CONSULT_OTHER_TOKEN=other-canary DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus"
fail=0
expect() { grep -qxF "$1" "$t/out" || { echo "FAIL $2: want '$1'"; sed 's/^/  | /' "$t/out"; fail=1; }; }

printf '%s\n' "g	gs	m	low	f" "c	codex	m	low	f" >"$t/pool"
CONSULT_REPO=$t/repo "$run" "$t/pool" "$t/prompt" "$t/packet" >"$t/out" 2>/dev/null
expect "gentle-shell sub-env=hidden sub-tracked=tracked sibling=hidden helper=HELPER home=hidden own-write=yes env-token=hidden proc-token=hidden bus=hidden sessions=hidden settings=SETTINGS other=hidden" "repo mode gs"
expect "codex sub-env=hidden sub-tracked=tracked sibling=hidden helper=HELPER home=hidden own-write=yes env-token=hidden proc-token=hidden bus=hidden" "repo mode codex"
[ ! -e "$HOME/.gentle-shell/model-write" ] || { echo "FAIL gs write to its home persisted"; fail=1; }
# Codex keeps a writable home on purpose: an OAuth refresh inside the jail must not be thrown away.
[ -e "$t/codexhome/model-write" ] || { echo "FAIL codex home is not writable (OAuth refresh would be lost)"; fail=1; }

# Senior (non-repo) mode is jailed too: no member reads $HOME, whatever tools its CLI has.
printf '%s\n' "c	codex	m	low	f" "f	claude	m	low	f" >"$t/pool"
"$run" "$t/pool" "$t/prompt" "$t/packet" >"$t/out" 2>/dev/null
expect "codex sub-env=hidden sub-tracked=hidden sibling=hidden helper=HELPER home=hidden own-write=yes env-token=hidden proc-token=hidden bus=hidden" "senior mode codex"
expect "claude sub-env=hidden sub-tracked=hidden sibling=hidden helper=HELPER home=hidden own-write=yes env-token=hidden proc-token=hidden bus=hidden pro-config=hidden config-dir=$t/claudedir" "senior mode claude"

# The default Claude login (~/.claude) keeps its config in ~/.claude.json, outside the dir: Claude
# runs with its default config dir and sees that one file, instead of creating a stray ~/.claude/.claude.json.
printf 'p\tclaude\tm\tlow\tf\t~/.claude\n' >"$t/pool"
"$run" "$t/pool" "$t/prompt" "$t/packet" >"$t/out" 2>/dev/null
expect "claude sub-env=hidden sub-tracked=hidden sibling=hidden helper=HELPER home=hidden own-write=yes env-token=hidden proc-token=hidden bus=hidden pro-config=PRO-CONFIG config-dir=default" "default claude login"
[ ! -e "$HOME/.claude/.claude.json" ] || { echo "FAIL stray ~/.claude/.claude.json"; fail=1; }

# Isolated account HOME: symlinked codex/gs logins and file-token agy work with D-Bus unset.
mkdir -p "$t/isolated/.gemini/antigravity-cli"
printf 'TOK\n' >"$t/isolated/.gemini/antigravity-cli/antigravity-oauth-token"
printf 'OTHER\n' >"$t/isolated/.gemini/antigravity-cli/settings.json"
ln -s "$t/codexhome" "$t/isolated/.codex"
ln -s "$HOME/.gentle-shell" "$t/isolated/.gentle-shell"
cat >"$t/bin/agy" <<'EOF'
#!/usr/bin/env bash
tok=$(cat "$HOME/.gemini/antigravity-cli/antigravity-oauth-token" 2>/dev/null || echo hidden)
other=$(cat "$HOME/.gemini/antigravity-cli/settings.json" 2>/dev/null || echo hidden)
jq -nc --arg r "agy tok=$tok other=$other" '{status: "SUCCESS", response: $r}'
EOF
chmod +x "$t/bin/agy"
printf '%s\n' "c	codex	m	low	f" "g	gs	m	low	f" "n	agy	m	high	f" >"$t/pool"
HOME="$t/isolated" env -u DBUS_SESSION_BUS_ADDRESS -u CODEX_CONSULT_HOME -u CODEX_HOME "$run" "$t/pool" "$t/prompt" "$t/packet" >"$t/out" 2>/dev/null
expect "agy tok=TOK other=hidden" "isolated-home file-token agy"
grep -q '^codex .*own-write=yes' "$t/out" || { echo "FAIL isolated-home symlinked codex"; cat "$t/out"; fail=1; }
grep -q '^gentle-shell .*settings=SETTINGS' "$t/out" || { echo "FAIL isolated-home symlinked gs"; cat "$t/out"; fail=1; }

[ $fail = 0 ] && echo "PASS consult-security"
exit $fail
