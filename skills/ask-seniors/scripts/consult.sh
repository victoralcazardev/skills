#!/usr/bin/env bash
# One blind round of a consultant panel: every pool member answers the same packet, in parallel,
# each with its own focus and without seeing the others. Shared by ask-seniors, ask-juniors, and seniors-council.
# Usage: consult.sh [--depth standard|deep] [--with-repo <dir>] [--pool] <pool.tsv> <prompt.md> <packet-file>
# Pool line: name<TAB>backend<TAB>model<TAB>effort<TAB>focus[<TAB>login dir]   backend: codex | claude | gs
# (Gentle Shell) | agy (Antigravity CLI); '#' starts a comment. model may be a fallback list "a,b": when a fails, b answers instead.
# A model with '*' (codex, agy) is a glob: the newest matching id (sort -V) of the backend's catalog answers, so the pool
# follows new releases (codex: $CODEX_HOME/models_cache.json, listed models only; agy: `agy models`, effort suffix dropped).
# The login dir (codex, claude; '~' allowed) overrides CODEX_CONSULT_HOME / CLAUDE_CONSULT_DIR for that member; for agy it is
# an account home whose token file answers (~ = the main account). A list "a,b" is an account fallback: when every
# model fails on a (out of quota, say), b answers instead.
# Env: CONSULT_TIMEOUT (seconds per member, all its fallbacks together, default 300),
#      CONSULT_DEPTH (standard | deep, default standard),
#      CODEX_CONSULT_HOME (default ${CODEX_HOME:-~/.codex}),
#      CLAUDE_CONSULT_DIR (default ${CLAUDE_CONFIG_DIR:-~/.claude}),
#      both also read from ${SKILLS_CONFIG_DIR:-~/.config/skills}/preferences.env when unset,
#      GS_CONSULT_HOME (default ~/.gentle-shell),
#      AGY_TOKEN_FILE (default ~/.gemini/antigravity-cli/antigravity-oauth-token),
#      CONSULT_REPO (repo mode, git repos only: members read a snapshot of its tracked and untracked files,
#      never gitignored ones such as .env, with read-only tools).
# Every member runs in a bwrap jail: the system read-only; $HOME, /tmp and user-data mounts empty; only its CLI
# executable, its own login dir and its scratch dir (plus the snapshot in repo mode) visible.
# Output: one "=== <name> (<model>) ===" section per member in pool order; a failed member prints
# "<name> skipped: <reason>"; a model is never retried, only replaced by the next one in its list. Token usage goes to stderr.
# Exit 0: at least one member answered; 1: none did; 2: bad arguments or missing bwrap.
set -euo pipefail

usage() {
  echo "usage: consult.sh [--depth standard|deep] [--with-repo <dir>] [--pool] <pool.tsv> <prompt.md> <packet-file>" >&2
  exit 2
}

depth=${CONSULT_DEPTH:-standard}
repo_arg=${CONSULT_REPO:-}
pool=
positional=()

while [ $# -gt 0 ]; do
  case "$1" in
    --pool)
      [ $# -ge 2 ] || usage
      pool=$2; shift 2 ;;
    --depth)
      [ $# -ge 2 ] || usage
      depth=$2; shift 2 ;;
    --depth=*)
      depth=${1#--depth=}; shift ;;
    --with-repo)
      [ $# -ge 2 ] || usage
      repo_arg=$2; shift 2 ;;
    --with-repo=*)
      repo_arg=${1#--with-repo=}; shift ;;
    --)
      shift
      while [ $# -gt 0 ]; do positional+=("$1"); shift; done ;;
    -*)
      echo "consult: unknown option: $1" >&2; usage ;;
    *)
      positional+=("$1"); shift ;;
  esac
done

if [ -n "$pool" ]; then
  [ "${#positional[@]}" -eq 2 ] || usage
  prompt=${positional[0]} packet=${positional[1]}
else
  [ "${#positional[@]}" -eq 3 ] || usage
  pool=${positional[0]} prompt=${positional[1]} packet=${positional[2]}
fi

case "$depth" in
  standard|deep) ;;
  *) echo "consult: --depth must be 'standard' or 'deep' (got '$depth')" >&2; exit 2 ;;
esac

for f in "$pool" "$prompt" "$packet"; do
  [[ -n $f && -f $f && -s $f ]] || { echo "consult: empty or missing file: $f" >&2; usage; }
done
timeout=${CONSULT_TIMEOUT:-300}
[[ $timeout =~ ^[1-9][0-9]*$ ]] || { echo "consult: CONSULT_TIMEOUT must be a positive number of seconds: $timeout" >&2; exit 2; }
kill_after=10 # SIGKILL a member still alive this long after the timeout's TERM
# Optional CODEX_CONSULT_HOME / CLAUDE_CONSULT_DIR let users point panels at isolated login dirs
# (skipping ~/.codex/AGENTS.md and keeping OAuth refresh-token rotation separate from interactive sessions).
pref() { # <key>: a path from preferences.env, read as data (never sourced); a leading ~ or $HOME is expanded
  local f=${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/preferences.env v
  [ -f "$f" ] || return 0
  v=$(sed -n "/^$1=/{s///p;q;}" "$f" | tr -d "\"'\r")
  v=${v/#\~/$HOME}; v=${v/#\$HOME/$HOME}
  printf '%s' "$v"
}
CODEX_CONSULT_HOME=${CODEX_CONSULT_HOME:-$(pref CODEX_CONSULT_HOME)}
CLAUDE_CONSULT_DIR=${CLAUDE_CONSULT_DIR:-$(pref CLAUDE_CONSULT_DIR)}
codex_home=${CODEX_CONSULT_HOME:-${CODEX_HOME:-$HOME/.codex}}
claude_dir=${CLAUDE_CONSULT_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}}
gs_home=${GS_CONSULT_HOME:-$HOME/.gentle-shell}
command -v bwrap >/dev/null || { echo "consult: needs bwrap (the jail every member runs in)" >&2; exit 2; }
repo=
if [[ -n $repo_arg ]]; then
  repo=$(git -C "$repo_arg" rev-parse --show-toplevel 2>/dev/null) || { echo "consult: CONSULT_REPO is not a git repository: $repo_arg" >&2; exit 2; }
  sys='You are a read-only reviewer. Read the repository files you need; never try to modify anything.'
else
  sys='Answer from the prompt only. Use no tools.'
fi

codex_verbosity=low
[ "$depth" = deep ] && codex_verbosity=medium

names=() n=0
while IFS=$'\t' read -r name backend model effort focus home || [[ -n $name ]]; do # last line may lack a newline
  n=$((n + 1))
  [[ -z $name || $name == \#* ]] && continue
  [[ $name =~ ^[A-Za-z0-9_-]+$ ]] || { echo "consult: line $n: bad name '$name' (letters, digits, - and _ only)" >&2; exit 2; }
  [[ $backend =~ ^(codex|claude|gs|agy)$ && $model =~ ^[^,]+(,[^,]+)*$ && -n $effort && -n $focus ]] ||
    { echo "consult: line $n: unknown backend '$backend' or missing field" >&2; exit 2; }
  dup=$(tr , '\n' <<<"$model" | sort | uniq -d | head -1)
  [[ -z $dup ]] || { echo "consult: line $n: model listed twice: $dup" >&2; exit 2; }
  [[ -z $home || $backend =~ ^(codex|claude|agy)$ ]] || { echo "consult: line $n: a login dir is for codex, claude and agy only" >&2; exit 2; }
  [[ -z $home || $home =~ ^[^,]+(,[^,]+)*$ ]] || { echo "consult: line $n: bad login dir list '$home'" >&2; exit 2; }
  names+=("$name"$'\x1f'"$backend"$'\x1f'"$model"$'\x1f'"$effort"$'\x1f'"$focus"$'\x1f'"$home")
done <"$pool"
[ ${#names[@]} -gt 0 ] || { echo "consult: no members in $pool" >&2; exit 2; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [[ -n $repo ]]; then
  # The members see a snapshot at the repo's own path: tracked files (submodules' too) and untracked ones, never
  # ignored ones. --no-recursion: a listed directory (a nested repo) must not pull in its ignored files.
  mkdir "$work/snap"
  # shellcheck disable=SC2016  # $displaypath is expanded by git submodule foreach
  { git -C "$repo" ls-files -z --cached --recurse-submodules; git -C "$repo" ls-files -z --others --exclude-standard
    git -C "$repo" submodule foreach --quiet --recursive 'printf "%s\0" "$displaypath"' |
      while IFS= read -r -d '' sm; do
        git -C "$repo/$sm" ls-files -z --others --exclude-standard |
          while IFS= read -r -d '' f; do printf '%s/%s\0' "$sm" "$f"; done
      done; } |
    tar -C "$repo" --null --no-recursion --ignore-failed-read -T - -cf - 2>/dev/null | tar -C "$work/snap" -xf -
fi

run() { # <own dir> <rw|overlay> <command> <args...>: under timeout, inside the jail
  local own=$1 how=$2 real m bin own_src real_home; shift 2
  real=$(readlink -f "$(command -v "$1")") || { echo "$1: command not found" >&2; return 127; }
  shift
  # A single-file CLI (agy) sits in ~/.local/bin beside the user's scripts: bind only the file.
  bin=${real%/*}; [[ -z ${bind_file:-} ]] || bin=$real
  # The CLI runs by its resolved path; only its package dir is bound (Codex runs helpers from there), never the
  # PATH dir that holds the symlink and the user's own scripts.
  # Own pid namespace: a timeout also ends whatever the CLI spawned.
  local a=(--ro-bind / /)
  # An isolated account HOME may sit outside or under the real passwd home: seal both.
  real_home=$(getent passwd "$(id -u)" 2>/dev/null | cut -d: -f6 || true)
  if [[ -n $real_home && $real_home != "$HOME" && -d $real_home ]]; then
    a+=(--tmpfs "$real_home")
    if [[ $HOME == "$real_home"/* ]]; then a+=(--dir "$HOME"); else a+=(--tmpfs "$HOME"); fi
  else
    a+=(--tmpfs "$HOME")
  fi
  a+=(--tmpfs /tmp --dev /dev --proc /proc --die-with-parent --unshare-pid)
  # /run/user and /run/dbus hold the session bus: through systemd-run --user a model could make the host read or
  # write any file. /var/tmp may hold TMPDIR scratch files from other sessions.
  for m in /var/tmp /mnt /media /run/media /srv /run/user /run/dbus; do if [ -d "$m" ]; then a+=(--tmpfs "$m"); fi; done
  # An empty environment plus what a CLI needs: the orchestrator's tokens for other services never reach a model
  # (it could read them in /proc/*/environ). bwrap itself starts with it, because with --unshare-pid bwrap stays
  # pid 1 inside the jail and --clearenv would clean only its child. CONSULT_FAKE_* lets the tests reach their fakes.
  local v env=()
  for v in PATH HOME USER LOGNAME LANG LC_ALL LC_CTYPE TERM TZ http_proxy https_proxy no_proxy HTTP_PROXY HTTPS_PROXY \
    NO_PROXY SSL_CERT_FILE SSL_CERT_DIR NODE_EXTRA_CA_CERTS CODEX_HOME CLAUDE_CONFIG_DIR $(compgen -v CONSULT_FAKE_ || true); do
    if [ -n "${!v+x}" ]; then env+=("$v=${!v}"); fi
  done
  # The member's own scratch dir: without TMPDIR, Gentle Shell falls back to its per-user temp dir, which can be
  # the parent of $d, and cleans it, deleting the answer file.
  env+=("TMPDIR=$d" "${extra_env[@]}")
  # overlay: writes to the login dir vanish (API-key CLIs). rw: OAuth CLIs must keep a refreshed token, or the
  # rotated one on disk stops working. Resolve symlinks (e.g. shared login dirs across isolated homes) for the host source path.
  own_src=$own
  if [ -L "$own" ]; then own_src=$(readlink -f "$own"); fi
  if [ ! -d "$own_src" ]; then :
  elif [ "$how" = overlay ]; then a+=(--overlay-src "$own_src" --tmp-overlay "$own")
  else a+=(--bind "$own_src" "$own"); fi
  a+=("${extra[@]}" --ro-bind "$bin" "$bin" --bind "$d" "$d")
  if [[ -n $repo ]]; then a+=(--ro-bind "$work/snap" "$repo" --chdir "$repo"); else a+=(--chdir "$d"); fi
  env -i "${env[@]}" bwrap "${a[@]}" timeout -k "$kill_after" "$timeout" "$real" "$@"
}

ask() { # <dir> <backend> <model> <effort> <login dir or "">: answer on stdout, usage and errors on stderr
  local d=$1 codex_home=${5:-$codex_home} claude_dir=${5:-$claude_dir} extra=() extra_env=() bind_file=
  rm -f "$d/out.txt" "$d/out.json" # a failed model's answer must never count for the next one
  printf '%s\n' "$sys" >"$d/sys.md"
  case $2 in
  codex)
    [[ -f $codex_home/auth.json ]] || { echo "not set up: mkdir -p $codex_home && CODEX_HOME=$codex_home codex login" >&2; return 3; }
    local disable=() f
    for f in apps browser_use browser_use_external browser_annotation_api computer_use image_generation \
      multi_agent plugins remote_plugin skill_search tool_suggest goals view_image sleep_tool hooks in_app_browser; do
      disable+=(--disable "$f")
    done
    unset CLAUDE_CONFIG_DIR
    export CODEX_HOME=$codex_home
    # model_verbosity is Codex's real output-length lever; a length request in the prompt is only a nudge.
    run "$codex_home" rw codex exec --ignore-user-config --ignore-rules --ephemeral \
      --skip-git-repo-check -s read-only -C "${repo:-$d}" -m "$3" \
      -c model_reasoning_effort="$4" -c model_verbosity="$codex_verbosity" -c web_search=disabled -c model_instructions_file="$d/sys.md" \
      -c skills.include_instructions=false -c include_environment_context=false \
      -c include_permissions_instructions=false -c include_apps_instructions=false \
      -c include_collaboration_mode_instructions=false "${disable[@]}" \
      --json -o "$d/out.txt" - <"$d/prompt.md" >"$d/events.jsonl" || return $? # errexit is off inside an || list
    grep -o '"usage":{[^}]*}' "$d/events.jsonl" | tail -1 >&2 || true
    cat "$d/out.txt"
    ;;
  claude)
    # No settings (hooks, CLAUDE.md, plugins), no MCP, no saved session; read-only tools in repo mode only.
    unset CODEX_HOME
    claude_dir=${claude_dir%/}
    if [[ $claude_dir == "$HOME/.claude" ]]; then
      # The default login keeps its config in ~/.claude.json, outside the dir; with CLAUDE_CONFIG_DIR set, Claude
      # would look for it inside and write a stray copy there.
      unset CLAUDE_CONFIG_DIR
      if [ -f "$HOME/.claude.json" ]; then extra=(--bind "$(readlink -f "$HOME/.claude.json")" "$HOME/.claude.json"); fi
    else
      export CLAUDE_CONFIG_DIR=$claude_dir
    fi
    # Repo mode: read-only tools, and Claude Code itself refuses reads outside the repo, a second wall besides the
    # jail, because the login dir it must see (~/.claude) also holds every past session transcript.
    local t="" st='{}'
    [[ -z $repo ]] || { t=Read,Grep,Glob; st='{"permissions":{"blockReadsOutsideWorkingDirectories":true}}'; }
    run "$claude_dir" rw claude -p --model "$3" --effort "$4" --tools "$t" --settings "$st" \
      --setting-sources "" --strict-mcp-config --no-session-persistence --system-prompt "$sys" \
      --output-format json <"$d/prompt.md" >"$d/out.json" || return $?
    jq -c '{usage: .usage | {input_tokens, output_tokens, cache_creation_input_tokens, cache_read_input_tokens}, cost_usd: .total_cost_usd}' "$d/out.json" >&2 || true
    jq -er 'select(.is_error != true) | .result | strings' "$d/out.json" ||
      { echo "claude error: $(jq -r '.result // .subtype // "no result"' "$d/out.json" 2>/dev/null)" >&2; return 1; }
    ;;
  gs)
    # Gentle Shell holds the provider keys itself, so no script reads a credential file. Everything optional is off:
    # ~8k input tokens per call.
    # shortcut: the prompt goes as one argument (Linux caps one at 128 KiB); fine for packets of a few k tokens.
    unset CODEX_HOME CLAUDE_CONFIG_DIR
    [ "$(wc -c <"$d/prompt.md")" -le 120000 ] ||
      { echo "prompt over 120000 bytes, too big for one gentle-shell argument: shorten the packet" >&2; return 2; }
    local tools=(--no-tools)
    [[ -z $repo ]] || tools=(--tools "read,grep,find,ls")
    local f
    rm -rf "$d/gs-agent"; mkdir "$d/gs-agent" # fresh for each model of a fallback list
    for f in auth.json models.json settings.json trust.json; do
      if [ -f "$gs_home/agent/$f" ]; then cp -p "$gs_home/agent/$f" "$d/gs-agent/"; fi
    done
    extra+=(--bind "$d/gs-agent" "$gs_home/agent")
    for f in tower tmp; do if [ -d "$gs_home/$f" ]; then extra+=(--tmpfs "$gs_home/$f"); fi; done
    local gs_src=$gs_home
    if [ -L "$gs_home" ]; then gs_src=$(readlink -f "$gs_home"); fi
    if [[ $gs_src != "$gs_home" ]]; then
      for f in bin runtime versions; do
        if [ -d "$gs_src/$f" ]; then extra+=(--ro-bind "$gs_src/$f" "$gs_src/$f"); fi
      done
      if [ -L "$gs_src/current" ]; then extra+=(--symlink "$(readlink "$gs_src/current")" "$gs_src/current"); fi
    fi
    run "$gs_home" overlay gentle-shell -- -p --no-session --no-extensions --no-skills --no-context-files --no-prompt-templates \
      --no-mcp --no-themes --offline "${tools[@]}" --system-prompt "$sys" --model "$3" --thinking "$4" "$(cat "$d/prompt.md")"
    ;;
  agy)
    unset CODEX_HOME CLAUDE_CONFIG_DIR
    [[ -z $repo ]] || { echo "agy has no repo mode" >&2; return 2; }
    [ "$(wc -c <"$d/prompt.md")" -le 120000 ] ||
      { echo "prompt over 120000 bytes, too big for one agy argument: shorten the packet" >&2; return 2; }
    local deny='"command(*)","read_file(*)","write_file(*)","read_url(*)","execute_url(*)","download_url(*)","mcp(*)"' px='' rc=0
    local st='{"toolPermission":"strict","permissions":{"deny":['"$deny"']}}' rt
    local agy_tok=${AGY_TOKEN_FILE:-$HOME/.gemini/antigravity-cli/antigravity-oauth-token} acct=${5:-$HOME}
    # Another account home holds its own token file (agy signs in without D-Bus there); the keyring is the main one's.
    if [[ $acct != "$HOME" ]]; then
      agy_tok=$acct/.gemini/antigravity-cli/antigravity-oauth-token
      [[ -f $agy_tok ]] || { echo "not set up: env -u DBUS_SESSION_BUS_ADDRESS HOME=$acct agy" >&2; return 3; }
    fi
    rt=/run/user/$(id -u)
    rm -rf "$d/gemini" "$d/bus"; mkdir "$d/gemini"
    if [[ $acct == "$HOME" && -n ${DBUS_SESSION_BUS_ADDRESS:-} ]] && command -v xdg-dbus-proxy >/dev/null; then
      xdg-dbus-proxy "$DBUS_SESSION_BUS_ADDRESS" "$d/bus" --filter --talk=org.freedesktop.secrets & px=$!
      trap 'kill "$px" 2>/dev/null || true; wait "$px" 2>/dev/null || true' EXIT
      for _ in $(seq 50); do [ -S "$d/bus" ] && break; sleep 0.1; done
      if [ ! -S "$d/bus" ]; then
        kill "$px" 2>/dev/null || true; wait "$px" 2>/dev/null || true; trap - EXIT
        echo "agy: xdg-dbus-proxy did not create socket within 5s" >&2; return 1
      fi
      extra+=(--dir "$rt" --bind "$d/bus" "$rt/bus" --bind "$d/gemini" "$HOME/.gemini")
      extra_env=("DBUS_SESSION_BUS_ADDRESS=unix:path=$rt/bus" "XDG_RUNTIME_DIR=$rt")
    elif [[ -f $agy_tok ]]; then
      mkdir -p "$d/gemini/antigravity-cli"
      extra+=(--bind "$d/gemini" "$HOME/.gemini" --bind "$(readlink -f "$agy_tok")" "$HOME/.gemini/antigravity-cli/antigravity-oauth-token")
    else
      echo "agy needs a D-Bus session and xdg-dbus-proxy (its login is in the keyring)" >&2; return 3
    fi
    bind_file=1
    run "" rw agy -p "$(cat "$d/prompt.md")" --model "$3" --effort "$4" --output-format json \
      --disable-slash-commands --settings "$st" >"$d/out.json" || rc=$?
    if [[ -n $px ]]; then kill "$px" 2>/dev/null || true; wait "$px" 2>/dev/null || true; trap - EXIT; fi
    [ "$rc" = 0 ] || return "$rc"
    jq -c '{usage}' "$d/out.json" >&2 || true
    jq -er 'select(.status == "SUCCESS") | .response' "$d/out.json" ||
      { echo "agy status: $(jq -r '.status // "no status"' "$d/out.json" 2>/dev/null)" >&2; return 1; }
    ;;
  esac
}

newest() { # <backend> <glob> <login dir or "">: the newest model id matching the glob, from the backend's own catalog
  local ids id best=
  case $1 in
  codex)
    local f=${3:-$codex_home}/models_cache.json
    [ -f "$f" ] || f=$codex_home/models_cache.json # a login that never ran has no catalog yet; the default one has
    ids=$(jq -r '.models[] | select(.visibility == "list") | .slug' "$f") || return 2 ;;
  agy)
    # The account's own catalog, signed in like its run (own HOME, no bus), under the member timeout.
    local acct=${3:-$HOME} e=()
    [[ $acct == "$HOME" ]] || { mkdir -p "$acct/.run"; e=(-u DBUS_SESSION_BUS_ADDRESS HOME="$acct" XDG_RUNTIME_DIR="$acct/.run"); }
    ids=$(env "${e[@]}" timeout -k "$kill_after" "$timeout" agy models 2>/dev/null) || return 2
    ids=$(cut -f1 <<<"$ids" | sed -E 's/-(low|medium|high|xhigh)$//') ;;
  *) echo "a model glob needs backend codex or agy" >&2; return 2 ;;
  esac
  # shellcheck disable=SC2053  # $2 is the glob
  while read -r id; do [[ $id != $2 ]] || best=$id; done < <(sort -uV <<<"$ids")
  [[ -n $best ]] || { echo "no $1 model matches $2" >&2; return 2; }
  echo "$best"
}

i=0
for m in "${names[@]}"; do
  IFS=$'\x1f' read -r name backend model effort focus home <<<"$m"
  d=$work/$i; i=$((i + 1)); mkdir -p "$d"
  # Data first, instructions and focus last: models use the end of a long prompt best.
  {
    printf 'Packet:\n'
    cat "$packet"
    printf '\n'
    cat "$prompt"
    if [ "$depth" = deep ]; then
      printf '\nDEPTH: deep — analyze the curated dossier and path:line evidence thoroughly; reply in 25-35 structured lines with concrete risks, counter-evidence, and an explicit MISSING EVIDENCE section (path or question) if any critical context is absent.\n'
    fi
    printf 'YOUR FOCUS: %s\n' "$focus"
  } >"$d/prompt.md"
  ( IFS=, read -ra models <<<"$model"
    IFS=, read -ra homes <<<"$home"; [ ${#homes[@]} -gt 0 ] || homes=("")
    : >"$d/err"
    end=$((SECONDS + timeout)) # one deadline per member, shared by every model and account it tries
    for hh in "${homes[@]}"; do
    hh=${hh/#\~/$HOME}
    for mm in "${models[@]}"; do
      rc=0; timeout=$((end - SECONDS))
      [ "$timeout" -gt 0 ] || { rc=124; break 2; }
      [[ $mm != *'*'* ]] || mm=$(newest "$backend" "$mm" "$hh" 2>"$d/err.try") || rc=$?
      timeout=$((end - SECONDS)) # the catalog lookup spent part of it
      [ "$timeout" -gt 0 ] || { rc=124; break 2; }
      [ "$rc" != 0 ] || { ask "$d" "$backend" "$mm" "$effort" "$hh" >"$d/answer" 2>"$d/err.try" </dev/null || rc=$?; }
      if [ "$rc" = 0 ] && grep -q '[^[:space:]]' "$d/answer"; then
        mv "$d/err.try" "$d/err"; echo "$mm" >"$d/model"; break 2
      fi
      cat "$d/err.try" >>"$d/err"
    done
    done
    echo "$rc" >"$d/rc" ) &
done
wait

i=0 answered=0
for m in "${names[@]}"; do
  IFS=$'\x1f' read -r name backend model effort focus home <<<"$m"
  d=$work/$i; i=$((i + 1)); rc=$(cat "$d/rc" 2>/dev/null || echo 1)
  echo "=== $name ($(cat "$d/model" 2>/dev/null || echo "$model")) ==="
  if [ "$rc" = 124 ] || [ "$rc" = 137 ]; then # 137: timeout had to use KILL
    echo "$name skipped: timeout after ${timeout}s"
  elif [ "$rc" != 0 ]; then
    reason=$(grep . "$d/err" | tail -1 | cut -c1-500) || true
    echo "$name skipped: ${reason:-exit $rc, no error output}"
  elif ! grep -q '[^[:space:]]' "$d/answer"; then
    echo "$name skipped: empty answer"
  else
    cat "$d/answer"; answered=$((answered + 1))
    # Gentle Shell's stderr is startup chatter, not usage.
    [[ $backend == gs ]] || { grep . "$d/err" | sed "s/^/$name: /" >&2 || true; }
  fi
done
[ $answered -gt 0 ] || { echo "consult: no member answered" >&2; exit 1; }
