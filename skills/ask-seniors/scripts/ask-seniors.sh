#!/usr/bin/env bash
# Senior panel: every member of the active seniors pool reviews one packet, once, in parallel.
# Pool lookup: --pool <file>, else ${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/seniors-pool.tsv,
# else references/pool.example.tsv (with a /setup-skills hint on stderr).
# Usage: ask-seniors.sh [--pool <pool.tsv>] [--depth standard|deep] [--with-repo[=<dir>]] <packet-file>
# Runner, env and exit codes: consult.sh.
set -euo pipefail
unset CONSULT_REPO
dir=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
cfg_dir=${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}

usage() {
  echo "usage: ask-seniors.sh [--pool <pool.tsv>] [--depth standard|deep] [--with-repo[=<dir>]] <packet-file>" >&2
  exit 2
}

pool=
depth=${CONSULT_DEPTH:-}
with_repo=0
repo_dir=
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
      with_repo=1; shift ;;
    --with-repo=*)
      with_repo=1; repo_dir=${1#--with-repo=}; shift ;;
    --)
      shift
      while [ $# -gt 0 ]; do positional+=("$1"); shift; done ;;
    -*)
      echo "ask-seniors: unknown option: $1" >&2; usage ;;
    *)
      positional+=("$1"); shift ;;
  esac
done

[ "${#positional[@]}" -eq 1 ] || usage
packet=${positional[0]}

if [ -z "$depth" ] && [ -f "$cfg_dir/preferences.env" ]; then
  pref_depth=$(sed -n 's/^CONSULT_DEFAULT_DEPTH=//p' "$cfg_dir/preferences.env" | head -1 | tr -d "\"'\r")
  [ -n "$pref_depth" ] && depth=$pref_depth
fi
depth=${depth:-standard}

if [ -z "$pool" ]; then
  if [ -f "$cfg_dir/seniors-pool.tsv" ]; then
    pool=$cfg_dir/seniors-pool.tsv
  else
    pool=$dir/references/pool.example.tsv
    echo "ask-seniors: no personal pool at $cfg_dir/seniors-pool.tsv — using pool.example.tsv (run /setup-skills to configure your own pool)" >&2
  fi
fi

args=(--depth "$depth")
if [ "$with_repo" = 1 ]; then
  if [ -z "$repo_dir" ]; then
    repo_dir=$(git rev-parse --show-toplevel 2>/dev/null) ||
      { echo "ask-seniors: --with-repo requires a git repository (or pass --with-repo=<dir>)" >&2; exit 2; }
  fi
  args+=(--with-repo "$repo_dir")
fi

exec "$dir/scripts/consult.sh" "${args[@]}" "$pool" "$dir/references/prompt.md" "$packet"
