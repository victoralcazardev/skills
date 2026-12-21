#!/usr/bin/env bash
# shellcheck disable=SC2016  # check() evaluates single-quoted assertion expressions by design
# Offline test of the consultant runner (skills/ask-seniors/scripts/consult.sh) with fake codex, claude,
# gentle-shell and agy CLIs: pool order, one focus per member, blind prompts, skipped members, bad arguments,
# the repo jail (what each member can see and write), config pool lookup, --pool override, and all wrappers.
set -euo pipefail
# A node may have bwrap without user namespaces or overlay support: skip there, never fail the gate.
bwrap --ro-bind / / --tmpfs /tmp --dev /dev --proc /proc --unshare-pid --overlay-src /usr --tmp-overlay /usr true 2>/dev/null ||
  { echo "skip consult (bwrap missing or unusable)"; exit 0; }
repo=$(cd "$(dirname "$0")/.." && pwd)
run=$repo/skills/ask-seniors/scripts/consult.sh
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
fail=0
check() { if eval "$2"; then :; else echo "FAIL $1"; fail=1; fi; }

mkdir -p "$t/bin" "$t/codexhome" "$t/nocodex" "$t/empty-xdg"
echo AUTH-X >"$t/codexhome/auth.json"
# Fakes echo the model, the effort and the focus line they were given, so the test sees what each member got.
cat >"$t/bin/codex" <<'EOF'
#!/usr/bin/env bash
out= model= effort= verb= cwd=
while [ $# -gt 0 ]; do
  case $1 in
    -o) out=$2; shift ;; -m) model=$2; shift ;; -C) cwd=$2; shift ;;
    -c) case $2 in model_reasoning_effort=*) effort=${2#*=} ;; model_verbosity=*) verb=${2#*=} ;; esac; shift ;;
  esac
  shift
done
p=$(cat); focus=$(grep '^YOUR FOCUS:' <<<"$p")
depth_hit=$(grep -c '^DEPTH: deep' <<<"$p" || true)
diff_hit=$(grep -c '^DIFF (against ' <<<"$p" || true)
printf 'codex %s %s verbosity=%s depth=%s diff=%s | %s | focuses=%s | first=%s | cwd=%s\n' "$model" "$effort" "$verb" "$depth_hit" "$diff_hit" "$focus" \
  "$(grep -c '^YOUR FOCUS:' <<<"$p")" "$(head -1 <<<"$p")" "$cwd" >"$out"
[ -z "${CONSULT_FAKE_PROBE:-}" ] || printf 'seen: cwd=%s marker=%s write=%s%s\n' "$PWD" "$(cat marker 2>/dev/null || echo none)" \
  "$(touch w 2>/dev/null && echo yes || echo no)" "$(for f in $CONSULT_FAKE_PROBE; do printf ' %s=%s' "${f##*/}" "$(cat "$f" 2>/dev/null || echo hidden)"; done)" >>"$out"
echo '{"type":"turn.completed","usage":{"input_tokens":10,"output_tokens":5}}'
EOF
cat >"$t/bin/claude" <<'EOF'
#!/usr/bin/env bash
model= effort= tools= settings=
while [ $# -gt 0 ]; do case $1 in --model) model=$2; shift ;; --effort) effort=$2; shift ;; --tools) tools=$2; shift ;; --settings) settings=$2; shift ;; esac; shift; done
p=$(cat); focus=$(grep '^YOUR FOCUS:' <<<"$p")
jq -nc --arg r "claude $model $effort tools=${tools:-none} | $focus | dir=${CLAUDE_CONFIG_DIR:-default}
settings=$settings" '{result: $r, usage: {input_tokens: 3, output_tokens: 4}, total_cost_usd: 0.01}'
EOF
# Gentle Shell fake; in repo mode it also reports what it can see and write from inside the jail.
cat >"$t/bin/gentle-shell" <<'EOF'
#!/usr/bin/env bash
model= thinking= p= tools=none
while [ $# -gt 0 ]; do
  case $1 in --model) model=$2; shift ;; --thinking) thinking=$2; shift ;; --tools) tools=$2; shift ;; -*) ;; *) p=$1 ;; esac
  shift
done
case $model in fail/*) echo "boom: provider said no" >&2; exit 1 ;; slow/*) sleep 5 ;; empty/*) exit 0 ;; esac
echo "gs $model $thinking tools=$tools diff=$(grep -c '^DIFF (against ' <<<"$p" || true) depth=$(grep -c '^DEPTH: deep' <<<"$p" || true) | $(grep '^YOUR FOCUS:' <<<"$p")"
[ -z "${CONSULT_FAKE_PROBE:-}" ] || printf 'seen: cwd=%s marker=%s write=%s%s\n' "$PWD" "$(cat marker 2>/dev/null || echo none)" \
  "$(touch w 2>/dev/null && echo yes || echo no)" "$(for f in $CONSULT_FAKE_PROBE; do printf ' %s=%s' "${f##*/}" "$(cat "$f" 2>/dev/null || echo hidden)"; done)"
EOF
# Antigravity fake: reports what it got and what it can see from inside the jail; the fake D-Bus proxy records its
# arguments and serves the socket the jail binds.
cat >"$t/bin/agy" <<'EOF'
#!/usr/bin/env bash
[ "${1:-}" != models ] || { echo "Fetching available models..." >&2
  printf '%s\t%s\n' gemini-4-neon-high "Gemini Neon (High)" gemini-4.1-neon-low "Gemini Neon (Low)" gemini-pro-orchestrator-neon "Orchestrator"
  [ "$(cat "$HOME/.gemini/antigravity-cli/antigravity-oauth-token" 2>/dev/null)" != ok ] || printf 'gemini-5-neon-high\tNeon 5\n'
  exit 0; }
model= effort= st= p=
while [ $# -gt 0 ]; do
  case $1 in -p) p=$2; shift ;; --model) model=$2; shift ;; --effort) effort=$2; shift ;; --settings) st=$2; shift ;; esac; shift
done
tok=$HOME/.gemini/antigravity-cli/antigravity-oauth-token # an account given in column 6: its token answers as @<token>
[ ! -f "$tok" ] || case $(cat "$tok") in spent*) echo "agy: RESOURCE_EXHAUSTED: quota" >&2; exit 1 ;; *) model=$model@$(cat "$tok") ;; esac
case $model in fail/*) echo "agy: auth failed" >&2; exit 1 ;; denied/*) echo '{"status":"SUCCESS","response":""}'; exit 0 ;;
  error/*) echo '{"status":"ERROR"}'; exit 0 ;; esac
r="agy $model $effort | $(grep '^YOUR FOCUS:' <<<"$p") | gemini=[$(ls -A "$HOME/.gemini")] neighbor=$(cat "${0%/*}/claude" >/dev/null 2>&1 && echo seen || echo hidden) bus=$( [ -S "${DBUS_SESSION_BUS_ADDRESS#unix:path=}" ] && echo socket || echo none)
settings=$st"
jq -nc --arg r "$r" '{status: "SUCCESS", response: $r, usage: {input_tokens: 7}}'
EOF
cat >"$t/bin/xdg-dbus-proxy" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$CONSULT_FAKE_PROXYLOG"
exec python3 -Ic 'import socket, sys, time; s = socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); time.sleep(60)' "$2"
EOF
chmod +x "$t/bin/"*
# Like the real install: codex is reached through a symlink chain (~/.local/bin -> packages/current -> release).
mkdir -p "$t/pkg/rel1/bin"; mv "$t/bin/codex" "$t/pkg/rel1/bin/codex"
ln -s rel1 "$t/pkg/current"; ln -s "$t/pkg/current/bin/codex" "$t/bin/codex"

printf 'GOAL: test\n' >"$t/packet"
printf 'TEMPLATE-LINE\n' >"$t/prompt.md"
printf '%s\n' '# comment line' \
  "openai	codex	gpt-x	medium	how it fails" \
  "anthropic	claude	claude-y	high	a simpler alternative" \
  "cheap	gs	prov/cheap	high	missing steps" \
  "broken	gs	fail/m	low	f1" \
  "slow	gs	slow/m	low	f2" \
  "empty	gs	empty/m	low	f3" \
  "fb	gs	fail/m,prov/backup	low	f4" \
  "alt	claude	claude-z	low	f5	$t/altdir" \
  "gemini	agy	gem-n	high	f6" \
  "agyden	agy	denied/m	high	f7" \
  "agyerr	agy	error/m	high	f8" >"$t/pool.tsv"

export CONSULT_FAKE_PROXYLOG=$t/proxylog DBUS_SESSION_BUS_ADDRESS=unix:path=$t/hostbus
export PATH="$t/bin:$PATH" CONSULT_TIMEOUT=2 CODEX_CONSULT_HOME="$t/codexhome" CLAUDE_CONSULT_DIR="$t/claudedir"
export XDG_CONFIG_HOME="$t/empty-xdg"
unset SKILLS_CONFIG_DIR
start=$SECONDS
rc=0; "$run" "$t/pool.tsv" "$t/prompt.md" "$t/packet" >"$t/out" 2>"$t/err" || rc=$?
# shellcheck disable=SC2034  # used inside check() eval expressions
out=$(cat "$t/out")
check "exit 0 with failing members (got $rc)" '[ $rc = 0 ]'
check "parallel: slow member does not add up (took $((SECONDS - start))s)" '[ $((SECONDS - start)) -le 4 ]'
check "sections in pool order" '[ "$(grep "^=== " "$t/out" | cut -d" " -f2 | tr "\n" " ")" = "openai anthropic cheap broken slow empty fb alt gemini agyden agyerr " ]'
check "codex gets model, effort, low verbosity, packet first, a scratch dir" 'grep -q "^codex gpt-x medium verbosity=low depth=0 diff=0 | YOUR FOCUS: how it fails | focuses=1 | first=Packet: | cwd=/.*[0-9]$" <<<"$out"'
check "claude gets model, effort, no tools and config dir" 'grep -q "^claude claude-y high tools=none | YOUR FOCUS: a simpler alternative | dir=$t/claudedir$" <<<"$out"'
check "column 6 sets the member's login dir" 'grep -q "^claude claude-z low tools=none | YOUR FOCUS: f5 | dir=$t/altdir$" <<<"$out"'
check "fallback: a failed model hands over to the next one, named in the header" 'grep -A1 "^=== fb (prov/backup) ===$" <<<"$out" | grep -q "^gs prov/backup low tools=none diff=0 depth=0 | YOUR FOCUS: f4$"'
check "gs gets model and thinking, no tools" 'grep -q "^gs prov/cheap high tools=none diff=0 depth=0 | YOUR FOCUS: missing steps$" <<<"$out"'
check "blind: a member never sees another focus" '! grep -q "how it fails.*simpler\|simpler.*how it fails" <<<"$out"'
check "failed member skipped with its error" 'grep -q "^broken skipped: boom: provider said no$" <<<"$out"'
check "slow member skipped as timeout" 'grep -q "^slow skipped: timeout after 2s$" <<<"$out"'
check "empty answer skipped" 'grep -q "^empty skipped: empty answer$" <<<"$out"'
check "usage on stderr, labelled" 'grep -q "^openai: .*\"input_tokens\":10" "$t/err" && grep -q "^anthropic: .*input_tokens" "$t/err"'
check "agy gets model and effort, a fresh ~/.gemini, only its own file of its bin dir, a bus socket" 'grep -qx "agy gem-n high | YOUR FOCUS: f6 | gemini=\[\] neighbor=hidden bus=socket" <<<"$out"'
check "agy denies every tool" 'grep -qxF "settings={\"toolPermission\":\"strict\",\"permissions\":{\"deny\":[\"command(*)\",\"read_file(*)\",\"write_file(*)\",\"read_url(*)\",\"execute_url(*)\",\"download_url(*)\",\"mcp(*)\"]}}" <<<"$out"'
check "agy proxy talks to the keyring only" 'grep -qx "unix:path=$t/hostbus .*/bus --filter --talk=org.freedesktop.secrets" "$t/proxylog"'
check "agy: an empty response (auto-denied tool) is skipped" 'grep -q "^agyden skipped: empty answer$" <<<"$out"'
check "agy: a non-SUCCESS status is skipped with it" 'grep -q "^agyerr skipped: agy status: ERROR$" <<<"$out"'
check "agy usage on stderr" 'grep -q "^gemini: {\"usage\":{\"input_tokens\":7}}" "$t/err"'
check "comment line ignored" '! grep -q "^=== #" "$t/out"'

# consult.sh --pool flag works identically.
printf 'solo\tgs\tprov/solo\tlow\tf-solo\n' >"$t/solo.tsv"
rc=0; "$run" --pool "$t/solo.tsv" "$t/prompt.md" "$t/packet" >"$t/out_flag" 2>/dev/null || rc=$?
check "consult.sh --pool override works" '[ $rc = 0 ] && grep -q "^gs prov/solo low tools=none diff=0 depth=0 | YOUR FOCUS: f-solo$" "$t/out_flag"'

# Codex not set up: that member is skipped with the login command; the rest still answer.
rc=0; CODEX_CONSULT_HOME="$t/nocodex" "$run" "$t/pool.tsv" "$t/prompt.md" "$t/packet" >"$t/out2" 2>/dev/null || rc=$?
check "codex not set up: exit 0" '[ $rc = 0 ]'
check "codex not set up: login hint" 'grep -q "^openai skipped: not set up: mkdir -p $t/nocodex && CODEX_HOME=$t/nocodex codex login$" "$t/out2"'
check "codex not set up: others answer" 'grep -q "^claude claude-y" "$t/out2"'

# Nobody answers: exit 1 and say so; the skips are still printed.
printf '%s\n' "a	gs	fail/m	low	f1" "b	gs	empty/m	low	f2" >"$t/dead.tsv"
rc=0; "$run" "$t/dead.tsv" "$t/prompt.md" "$t/packet" >"$t/out5" 2>"$t/err5" || rc=$?
check "no member answered: exit 1" '[ $rc = 1 ] && grep -q "^consult: no member answered$" "$t/err5"'
check "no member answered: skips printed" 'grep -q "^a skipped: boom" "$t/out5" && grep -q "^b skipped: empty answer$" "$t/out5"'

# Repo mode (juniors): members read the repo inside a bwrap jail that hides the rest of the disk.
if command -v bwrap >/dev/null; then
  # The jail shows a snapshot of tracked and untracked files, never gitignored ones such as .env.
  git init -q "$t/repo"; echo REPO-OK >"$t/repo/marker"; echo .env >"$t/repo/.gitignore"; echo DOTENV-X >"$t/repo/.env"
  # Canaries: the disk's /tmp, $HOME, and each CLI's login dir, which only that CLI may see.
  mkdir -p "$t/home/.gentle-shell"; echo SECRET-X >"$t/canary"; echo HOME-X >"$t/home/homecanary"; echo GS-X >"$t/home/.gentle-shell/gsmark"
  probe="$t/canary $t/home/homecanary .env $t/codexhome/auth.json $t/home/.gentle-shell/gsmark"
  printf '%s\n' "j	gs	prov/j	high	missing steps" "s	codex	gpt-s	low	checks" >"$t/repo.tsv"
  rc=0; HOME=$t/home CONSULT_FAKE_PROBE=$probe CONSULT_REPO=$t/repo "$run" "$t/repo.tsv" "$t/prompt.md" "$t/packet" >"$t/out6" 2>"$t/err6" || rc=$?
  check "repo mode: exit 0 (got $rc: $(tail -1 "$t/err6"))" '[ $rc = 0 ]'
  check "repo mode: gs gets read-only tools" 'grep -q "^gs prov/j high tools=read,grep,find,ls diff=0 depth=0 |" "$t/out6"'
  # shellcheck disable=SC2034  # used inside check() eval expressions
  seen="cwd=$t/repo marker=REPO-OK write=no canary=hidden homecanary=hidden .env=hidden"
  check "repo mode: gs reads the repo and its own home only, cannot write" 'grep -qxF "seen: $seen auth.json=hidden gsmark=GS-X" "$t/out6"'
  check "repo mode: codex reads the repo and its own home only, cannot write" 'grep -qxF "seen: $seen auth.json=AUTH-X gsmark=hidden" "$t/out6"'
  mkdir -p "$t/notgit"
  rc=0; CONSULT_REPO=$t/notgit "$run" "$t/repo.tsv" "$t/prompt.md" "$t/packet" >"$t/out8" 2>"$t/err8" || rc=$?
  check "repo mode: not a git repo refused" '[ $rc = 2 ] && [ ! -s "$t/out8" ] && grep -q "consult: CONSULT_REPO is not a git repository: $t/notgit" "$t/err8"'
  check "repo mode: codex works in the repo" 'grep -q "^codex gpt-s low verbosity=low depth=0 diff=0 .* cwd=$t/repo$" "$t/out6"'
  printf 'c\tclaude\tm\tlow\tf\n' >"$t/claude.tsv"
  rc=0; CONSULT_REPO=$t/repo "$run" "$t/claude.tsv" "$t/prompt.md" "$t/packet" >"$t/out7" 2>"$t/err7" || rc=$?
  check "repo mode: claude gets read-only tools" '[ $rc = 0 ] && grep -q "^claude m low tools=Read,Grep,Glob |" "$t/out7"'
  printf 'g\tagy\tm\thigh\tf\n' >"$t/agy.tsv"
  rc=0; CONSULT_REPO=$t/repo "$run" "$t/agy.tsv" "$t/prompt.md" "$t/packet" >"$t/out9" 2>/dev/null || rc=$?
  check "repo mode: agy refused (it cannot read headless)" '[ $rc = 1 ] && grep -q "^g skipped: agy has no repo mode$" "$t/out9"'
  check "repo mode: claude refuses reads outside the repo itself" 'grep -q "^settings={\"permissions\":{\"blockReadsOutsideWorkingDirectories\":true}}$" "$t/out7"'
else
  echo "skip repo mode (no bwrap)"
fi

# Bad arguments: exit 2, a message, nothing on stdout, no member launched.
bad() { # <label> <expected stderr> <env assignment or ""> <args...>
  # shellcheck disable=SC2034  # msg is read inside check() eval expression
  local label=$1 msg=$2 envset=$3 rc=0; shift 3
  # shellcheck disable=SC2086  # envset intentionally word-splits (empty or KEY=VAL)
  env $envset "$run" "$@" >"$t/bo" 2>"$t/be" || rc=$?
  check "$label: exit 2" '[ $rc = 2 ] && [ ! -s "$t/bo" ] && grep -qF "$msg" "$t/be"'
}
bad "packet is a directory" "consult: empty or missing file: $t" "" "$t/pool.tsv" "$t/prompt.md" "$t"
printf 'a|b\tgs\tm\tlow\tf\n' >"$t/pipe.tsv"
bad "name with a pipe" "consult: line 1: bad name 'a|b' (letters, digits, - and _ only)" "" "$t/pipe.tsv" "$t/prompt.md" "$t/packet"
printf 'x\tgs\ta,,b\tlow\tf\n' >"$t/emptymodel.tsv"
bad "empty model in a fallback list" "consult: line 1: unknown backend 'gs' or missing field" "" "$t/emptymodel.tsv" "$t/prompt.md" "$t/packet"
bad "non-numeric timeout" "consult: CONSULT_TIMEOUT must be a positive number of seconds: abc" "CONSULT_TIMEOUT=abc" "$t/pool.tsv" "$t/prompt.md" "$t/packet"
rc=0; "$run" "$t/pool.tsv" "$t/prompt.md" "$t/missing" >"$t/out3" 2>"$t/err3" || rc=$?
check "missing packet: exit 2" '[ $rc = 2 ] && [ ! -s "$t/out3" ] && grep -q "consult: empty or missing file: $t/missing" "$t/err3"'
printf 'x\tbogus\tm\tlow\tf\n' >"$t/bad.tsv"
rc=0; "$run" "$t/bad.tsv" "$t/prompt.md" "$t/packet" >"$t/out4" 2>"$t/err4" || rc=$?
check "unknown backend: exit 2" '[ $rc = 2 ] && grep -q "consult: line 1: unknown backend .bogus." "$t/err4"'

# Strict bwrap requirement: if bwrap is absent on PATH, consult.sh exits 2 and never runs unconfined.
mkdir -p "$t/nobwrap"
for tool in bash env cat grep sed awk tr sort uniq head tail cut mktemp rm mkdir readlink dirname wc git tar jq timeout getent id; do
  p=$(command -v "$tool" 2>/dev/null || true)
  [ -n "$p" ] && ln -sf "$p" "$t/nobwrap/$tool"
done
ln -sf "$t/bin/gentle-shell" "$t/nobwrap/gentle-shell"
rc=0; PATH="$t/nobwrap" "$run" "$t/solo.tsv" "$t/prompt.md" "$t/packet" >"$t/nb_out" 2>"$t/nb_err" || rc=$?
check "missing bwrap: exit 2 and never runs unconfined" '[ $rc = 2 ] && [ ! -s "$t/nb_out" ] && grep -q "consult: needs bwrap" "$t/nb_err"'

# The public example pools: five tab-separated fields, a known backend, at least two members (seniors) / three (juniors).
for s in ask-seniors:2 ask-juniors:3; do
  f=$repo/skills/${s%:*}/references/pool.example.tsv
  n=$(grep -v '^#' "$f" | grep -c .) || n=0
  check "${s%:*}: at least ${s#*:} members in pool.example.tsv (got $n)" '[ $n -ge ${s#*:} ]'
  check "${s%:*}: well-formed lines" '! grep -v "^#" "$f" | grep . | awk -F"\t" "NF < 5 || NF > 6 || \$2 !~ /^(codex|claude|gs|agy)$/ {bad=1} END {exit !bad}"'
done

# The wrappers, run end to end with the fakes and fallback pools (empty XDG_CONFIG_HOME).
sen=$repo/skills/ask-seniors/scripts/ask-seniors.sh jun=$repo/skills/ask-juniors/scripts/ask-juniors.sh
cou=$repo/skills/seniors-council/scripts/council-reply.sh
rc=0; "$sen" "$t/packet" >"$t/w1" 2>/dev/null || rc=$?
check "ask-seniors: fallback pool.example.tsv runs openai, anthropic and gemini" '[ $rc = 0 ] && [ "$(grep "^=== " "$t/w1" | cut -d" " -f2 | tr "\n" " ")" = "openai anthropic gemini " ]'
rc=0; "$jun" >/dev/null 2>"$t/w2" || rc=$?
check "ask-juniors: no packet is exit 2" '[ $rc = 2 ] && grep -q "^usage: ask-juniors.sh \[--pool <pool.tsv>\] \[--depth standard|deep\] \[--diff <base>\] <packet-file> \[repo-dir\]" "$t/w2"'
rc=0; (cd "$t/notgit" && "$jun" "$t/packet") >"$t/w3" 2>"$t/w4" || rc=$?
check "ask-juniors: outside a git repo it refuses, never runs unjailed" '[ $rc = 2 ] && [ ! -s "$t/w3" ] && grep -q "ask-juniors: not in a git repository; pass a repo dir" "$t/w4"'
mkdir -p "$t/repo/sub"
rc=0; (cd "$t/repo/sub" && "$jun" "$t/packet") >"$t/w5" 2>/dev/null || rc=$?
check "ask-juniors: from a subdir, three fallback members read the git root in repo mode" '[ $rc = 0 ] && [ "$(grep -c "^=== " "$t/w5")" = 3 ] && grep -q "tools=read,grep,find,ls" "$t/w5"'
check "ask-juniors: 600 s per member" 'grep -q "CONSULT_TIMEOUT:-600" "$jun"'

# Config contract: SKILLS_CONFIG_DIR and XDG_CONFIG_HOME override fallback, and --pool overrides both.
mkdir -p "$t/cfg-dir" "$t/xdg-cfg/skills"
printf 'cfg-sen\tgs\tprov/cfg-sen\tlow\tcfg-focus\n' >"$t/cfg-dir/seniors-pool.tsv"
printf 'xdg-sen\tgs\tprov/xdg-sen\tlow\txdg-focus\n' >"$t/xdg-cfg/skills/seniors-pool.tsv"
printf 'cfg-jun\tgs\tprov/cfg-jun\tlow\tjun-focus\n' >"$t/cfg-dir/juniors-pool.tsv"
printf 'flag-m\tgs\tprov/flag-m\tlow\tflag-focus\n' >"$t/flag-pool.tsv"

rc=0; XDG_CONFIG_HOME="$t/xdg-cfg" "$sen" "$t/packet" >"$t/cfg1" 2>/dev/null || rc=$?
check "ask-seniors: XDG_CONFIG_HOME/skills/seniors-pool.tsv overrides example" '[ $rc = 0 ] && grep -q "^=== xdg-sen (prov/xdg-sen) ===$" "$t/cfg1"'
rc=0; SKILLS_CONFIG_DIR="$t/cfg-dir" XDG_CONFIG_HOME="$t/xdg-cfg" "$sen" "$t/packet" >"$t/cfg2" 2>/dev/null || rc=$?
check "ask-seniors: SKILLS_CONFIG_DIR beats XDG_CONFIG_HOME" '[ $rc = 0 ] && grep -q "^=== cfg-sen (prov/cfg-sen) ===$" "$t/cfg2"'
rc=0; SKILLS_CONFIG_DIR="$t/cfg-dir" "$sen" --pool "$t/flag-pool.tsv" "$t/packet" >"$t/cfg3" 2>/dev/null || rc=$?
check "ask-seniors: --pool beats SKILLS_CONFIG_DIR" '[ $rc = 0 ] && grep -q "^=== flag-m (prov/flag-m) ===$" "$t/cfg3"'

rc=0; SKILLS_CONFIG_DIR="$t/cfg-dir" "$jun" "$t/packet" "$t/repo" >"$t/cfg4" 2>/dev/null || rc=$?
check "ask-juniors: SKILLS_CONFIG_DIR/juniors-pool.tsv overrides example" '[ $rc = 0 ] && grep -q "^=== cfg-jun (prov/cfg-jun) ===$" "$t/cfg4"'
rc=0; SKILLS_CONFIG_DIR="$t/cfg-dir" "$jun" --pool "$t/flag-pool.tsv" "$t/packet" "$t/repo" >"$t/cfg5" 2>/dev/null || rc=$?
check "ask-juniors: --pool beats SKILLS_CONFIG_DIR" '[ $rc = 0 ] && grep -q "^=== flag-m (prov/flag-m) ===$" "$t/cfg5"'

# seniors-council round 2: one senior, from active seniors pool, with the council's reply prompt.
rc=0; "$cou" >/dev/null 2>"$t/c1" || rc=$?
check "seniors-council: no args is exit 2" '[ $rc = 2 ] && grep -q "^usage: council-reply.sh \[--pool <pool.tsv>\] \[--depth standard|deep\] \[--with-repo\[=<dir>\]\] \[--model <id>\] <senior> <reply-packet>" "$t/c1"'
rc=0; "$cou" nobody "$t/packet" >"$t/c2" 2>"$t/c3" || rc=$?
check "seniors-council: unknown senior is exit 2, nobody asked" '[ $rc = 2 ] && [ ! -s "$t/c2" ] && grep -q "^seniors-council: no senior named nobody in " "$t/c3"'
rc=0; "$cou" anthropic "$t/packet" >"$t/c4" 2>/dev/null || rc=$?
check "seniors-council: only the named senior answers from fallback pool" '[ $rc = 0 ] && [ "$(grep "^=== " "$t/c4" | cut -d" " -f2)" = anthropic ] && grep -q "YOUR FOCUS: a simpler or better plan" "$t/c4"'
rc=0; SKILLS_CONFIG_DIR="$t/cfg-dir" "$cou" cfg-sen "$t/packet" >"$t/c5" 2>/dev/null || rc=$?
check "seniors-council: honors SKILLS_CONFIG_DIR/seniors-pool.tsv" '[ $rc = 0 ] && [ "$(grep "^=== " "$t/c5" | cut -d" " -f2)" = cfg-sen ] && grep -q "YOUR FOCUS: cfg-focus" "$t/c5"'
rc=0; SKILLS_CONFIG_DIR="$t/cfg-dir" "$cou" --pool "$t/flag-pool.tsv" flag-m "$t/packet" >"$t/c6" 2>/dev/null || rc=$?
check "seniors-council: --pool beats SKILLS_CONFIG_DIR" '[ $rc = 0 ] && [ "$(grep "^=== " "$t/c6" | cut -d" " -f2)" = flag-m ] && grep -q "YOUR FOCUS: flag-focus" "$t/c6"'
rc=0; "$cou" --pool "$t/flag-pool.tsv" --model pinned/m flag-m "$t/packet" >"$t/c7" 2>/dev/null || rc=$?
check "seniors-council: --model replaces the pool's fallback list" '[ $rc = 0 ] && [ "$(grep "^=== " "$t/c7")" = "=== flag-m (pinned/m) ===" ]'
check "seniors-council: uses the reply prompt and fallback example pool" 'grep -q "references/reply-prompt.md" "$cou" && grep -q "ask-seniors/references/pool.example.tsv" "$cou"'
for s in ask-seniors ask-juniors; do
  check "$s: wrapper falls back to pool.example.tsv" 'grep -q "references/pool.example.tsv" "$repo/skills/$s/scripts/$s.sh"'
done

# v2 features: --depth standard|deep, --with-repo, --diff <base>, /setup-skills hint, partial-install guard, missing bwrap with --with-repo.
printf 'cod\tcodex\tgpt-x\thigh\tf-deep\n' >"$t/cod.tsv"
rc=0; "$run" --depth deep "$t/cod.tsv" "$t/prompt.md" "$t/packet" >"$t/d1" 2>/dev/null || rc=$?
check "--depth deep sets codex verbosity=medium and injects DEPTH directive" '[ $rc = 0 ] && grep -q "^codex gpt-x high verbosity=medium depth=1 diff=0 |" "$t/d1"'
rc=0; "$run" --depth bogus "$t/cod.tsv" "$t/prompt.md" "$t/packet" >"$t/d2" 2>"$t/d2e" || rc=$?
check "--depth bogus exits 2" '[ $rc = 2 ] && [ ! -s "$t/d2" ] && grep -q "consult: --depth must be" "$t/d2e"'

# Unconfigured fallback prints clean /setup-skills hint on stderr.
rc=0; "$sen" "$t/packet" >"$t/h1" 2>"$t/h1e" || rc=$?
check "ask-seniors unconfigured prints /setup-skills hint on stderr" '[ $rc = 0 ] && grep -q "run /setup-skills to configure your own pool" "$t/h1e"'
rc=0; "$jun" "$t/packet" "$t/repo" >"$t/h2" 2>"$t/h2e" || rc=$?
check "ask-juniors unconfigured prints /setup-skills hint on stderr" '[ $rc = 0 ] && grep -q "run /setup-skills to configure your own pool" "$t/h2e"'

# ask-seniors --with-repo enables jailed read-only tools and rejects non-git dirs.
printf 'cod\tcodex\tgpt-x\thigh\tf-repo\ncl\tclaude\tm\thigh\tf-repo\n' >"$t/senrepo.tsv"
rc=0; "$sen" --pool "$t/senrepo.tsv" --with-repo="$t/repo" --depth deep "$t/packet" >"$t/sr1" 2>"$t/sr1e" || rc=$?
check "ask-seniors --with-repo=<dir> --depth deep works in jail" '[ $rc = 0 ] && grep -q "^codex gpt-x high verbosity=medium depth=1 .* cwd=$t/repo$" "$t/sr1" && grep -q "^claude m high tools=Read,Grep,Glob |" "$t/sr1"'
rc=0; "$sen" --pool "$t/senrepo.tsv" --with-repo="$t/notgit" "$t/packet" >"$t/sr2" 2>"$t/sr2e" || rc=$?
check "ask-seniors --with-repo=<notgit> exits 2" '[ $rc = 2 ] && [ ! -s "$t/sr2" ] && grep -q "CONSULT_REPO is not a git repository" "$t/sr2e"'
rc=0; PATH="$t/nobwrap" "$run" --with-repo "$t/repo" "$t/solo.tsv" "$t/prompt.md" "$t/packet" >"$t/nb2" 2>"$t/nb2e" || rc=$?
check "missing bwrap with --with-repo exits 2 and never runs unconfined" '[ $rc = 2 ] && [ ! -s "$t/nb2" ] && grep -q "consult: needs bwrap" "$t/nb2e"'

# ask-juniors --diff <base> injects git diff into packet and rejects unknown base refs.
git -C "$t/repo" config user.email t@example.com
git -C "$t/repo" config user.name t
git -C "$t/repo" add marker .gitignore
git -C "$t/repo" commit -qm "base"
echo "changed line" >>"$t/repo/marker"
rc=0; "$jun" --pool "$t/solo.tsv" --diff HEAD "$t/packet" "$t/repo" >"$t/df1" 2>"$t/df1e" || rc=$?
check "ask-juniors --diff HEAD enriches packet with diff" '[ $rc = 0 ] && grep -q "^gs prov/solo low tools=read,grep,find,ls diff=1 depth=0 |" "$t/df1"'
rc=0; "$jun" --pool "$t/solo.tsv" --diff nonexistent-ref "$t/packet" "$t/repo" >"$t/df2" 2>"$t/df2e" || rc=$?
check "ask-juniors --diff invalid ref exits 2" '[ $rc = 2 ] && [ ! -s "$t/df2" ] && grep -q "invalid --diff base" "$t/df2e"'
git -C "$t/repo" branch marker 2>/dev/null || true # a branch named like a file: still a diff, not a path filter
rc=0; "$jun" --pool "$t/solo.tsv" --diff marker "$t/packet" "$t/repo" >"$t/df3" 2>"$t/df3e" || rc=$?
check "ask-juniors --diff with a branch named like a file" '[ $rc = 0 ] && grep -q "diff=1" "$t/df3" && ! grep -q "ambiguous" "$t/df3e"'

# Partial-install guard: seniors-council / ask-juniors without sibling ask-seniors exit 2 with install hint.
mkdir -p "$t/partial/seniors-council/scripts" "$t/partial/ask-juniors/scripts"
cp "$cou" "$t/partial/seniors-council/scripts/"
cp "$jun" "$t/partial/ask-juniors/scripts/"
rc=0; "$t/partial/seniors-council/scripts/council-reply.sh" openai "$t/packet" >"$t/pi1" 2>"$t/pi1e" || rc=$?
check "partial install: council-reply.sh exits 2 with ask-seniors hint" '[ $rc = 2 ] && grep -q "install ask-seniors alongside seniors-council" "$t/pi1e"'
rc=0; "$t/partial/ask-juniors/scripts/ask-juniors.sh" "$t/packet" "$t/repo" >"$t/pi2" 2>"$t/pi2e" || rc=$?
check "partial install: ask-juniors.sh exits 2 with ask-seniors hint" '[ $rc = 2 ] && grep -q "install ask-seniors alongside ask-juniors" "$t/pi2e"'

# A model glob resolves to the newest listed id of the backend's own catalog, never a hidden or non-matching one.
jq -n '{models: [{slug: "gpt-6.2-astra", visibility: "list"}, {slug: "gpt-6.3-astra", visibility: "list"},
  {slug: "gpt-6.10-terra", visibility: "list"}, {slug: "gpt-6.9-astra", visibility: "hide"}, {slug: "gpt-reserve", visibility: "list"}]}' \
  >"$t/codexhome/models_cache.json"
printf 'cod\tcodex\tgpt-[0-9]*-astra\thigh\tf\nag\tagy\tgemini-[0-9]*-neon\thigh\tf\nno\tcodex\tgpt-[0-9]*-nova\thigh\tf\ncl\tclaude\tclaude-*\thigh\tf\n' >"$t/latest.tsv"
rc=0; "$run" "$t/latest.tsv" "$t/prompt.md" "$t/packet" >"$t/lt" 2>/dev/null || rc=$?
check "codex glob runs the newest listed match" '[ $rc = 0 ] && grep -q "^=== cod (gpt-6.3-astra) ===$" "$t/lt" && grep -q "^codex gpt-6.3-astra high " "$t/lt"'
check "agy glob runs the newest match without effort suffix" 'grep -q "^=== ag (gemini-4.1-neon) ===$" "$t/lt" && grep -q "^agy gemini-4.1-neon high " "$t/lt"'
check "glob without a match skips the member" 'grep -q "^no skipped: no codex model matches gpt-\[0-9\]\*-nova$" "$t/lt"'
check "glob on another backend skips the member" 'grep -q "^cl skipped: a model glob needs backend codex or agy$" "$t/lt"'

# Column 6 for agy is a fallback list of account homes: an account out of quota hands over to the next one.
for a in spent ok; do mkdir -p "$t/ag-$a/.gemini/antigravity-cli"; echo "$a" >"$t/ag-$a/.gemini/antigravity-cli/antigravity-oauth-token"; done
printf 'two\tagy\tm\thigh\tf\t%s,%s\none\tagy\tm\thigh\tf\t%s\nnone\tagy\tm\thigh\tf\t%s\n' \
  "$t/ag-spent" "$t/ag-ok" "$t/ag-spent" "$t/ag-none" >"$t/acct.tsv"
rc=0; "$run" "$t/acct.tsv" "$t/prompt.md" "$t/packet" >"$t/ac" 2>/dev/null || rc=$?
check "agy: a spent account falls back to the next, by token file and without the bus" \
  '[ $rc = 0 ] && grep -qx "agy m@ok high | YOUR FOCUS: f | gemini=\[antigravity-cli\] neighbor=hidden bus=none" "$t/ac"'
check "agy: the last spent account skips the member with its error" 'grep -qx "one skipped: agy: RESOURCE_EXHAUSTED: quota" "$t/ac"'
printf 'gl\tagy\tgemini-[0-9]*-neon\thigh\tf\t%s,%s\n' "$t/ag-spent" "$t/ag-ok" >"$t/acctglob.tsv"
mkdir -p "$t/codexfresh"; echo AUTH-F >"$t/codexfresh/auth.json"
printf 'cx\tcodex\tgpt-[0-9]*-astra\thigh\tf\t%s\n' "$t/codexfresh" >>"$t/acctglob.tsv"
rc=0; "$run" "$t/acctglob.tsv" "$t/prompt.md" "$t/packet" >"$t/ag" 2>/dev/null || rc=$?
check "agy: each fallback account resolves the glob from its own catalog" \
  '[ $rc = 0 ] && grep -qx "=== gl (gemini-5-neon) ===" "$t/ag" && grep -q "^agy gemini-5-neon@ok high " "$t/ag"'
check "codex: a login without a catalog resolves the glob from the default one" 'grep -q "^codex gpt-6.3-astra high " "$t/ag"'
check "agy: an account without a token is not set up" 'grep -qx "none skipped: not set up: env -u DBUS_SESSION_BUS_ADDRESS HOME=$t/ag-none agy" "$t/ac"'

[ $fail = 0 ] && echo "PASS consult"
exit $fail
