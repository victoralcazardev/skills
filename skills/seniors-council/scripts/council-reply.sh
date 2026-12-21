#!/usr/bin/env bash
# seniors-council round 2: one senior of the active seniors pool answers objections to its own round-1 answer.
# Pool lookup: --pool <file>, else ${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/seniors-pool.tsv,
# else ../ask-seniors/references/pool.example.tsv (with a /setup-skills hint on stderr).
# Usage: council-reply.sh [--pool <pool.tsv>] [--depth standard|deep] [--with-repo[=<dir>]] [--model <id>] <senior> <reply-packet>
# --model: the id in that senior's round-1 header, so the rebuttal cannot come from another model of its fallback list.
# Stateless: the packet carries the round-1 packet, the senior's answer and the objections. Runner: consult.sh.
set -euo pipefail
unset CONSULT_REPO
dir=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
cfg_dir=${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}

usage() {
  echo "usage: council-reply.sh [--pool <pool.tsv>] [--depth standard|deep] [--with-repo[=<dir>]] [--model <id>] <senior> <reply-packet>" >&2
  exit 2
}

consult_sh="$dir/../ask-seniors/scripts/consult.sh"
if [ ! -x "$consult_sh" ]; then
  echo "seniors-council: missing $consult_sh (install ask-seniors alongside seniors-council)" >&2
  exit 2
fi

pool=
depth=${CONSULT_DEPTH:-}
with_repo=0
repo_dir=
model=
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
    --model)
      [ $# -ge 2 ] || usage
      model=$2; shift 2 ;;
    --with-repo)
      with_repo=1; shift ;;
    --with-repo=*)
      with_repo=1; repo_dir=${1#--with-repo=}; shift ;;
    --)
      shift
      while [ $# -gt 0 ]; do positional+=("$1"); shift; done ;;
    -*)
      echo "seniors-council: unknown option: $1" >&2; usage ;;
    *)
      positional+=("$1"); shift ;;
  esac
done

[ "${#positional[@]}" -eq 2 ] || usage
senior=${positional[0]}
packet=${positional[1]}

if [ -z "$depth" ] && [ -f "$cfg_dir/preferences.env" ]; then
  pref_depth=$(sed -n 's/^CONSULT_DEFAULT_DEPTH=//p' "$cfg_dir/preferences.env" | head -1 | tr -d "\"'\r")
  [ -n "$pref_depth" ] && depth=$pref_depth
fi
depth=${depth:-standard}

if [ -z "$pool" ]; then
  if [ -f "$cfg_dir/seniors-pool.tsv" ]; then
    pool=$cfg_dir/seniors-pool.tsv
  else
    pool=$dir/../ask-seniors/references/pool.example.tsv
    echo "seniors-council: no personal pool at $cfg_dir/seniors-pool.tsv — using pool.example.tsv (run /setup-skills to configure your own pool)" >&2
  fi
fi

[[ -f $pool && -s $pool ]] || { echo "seniors-council: empty or missing pool: $pool" >&2; exit 2; }
one=$(mktemp); trap 'rm -f "$one"' EXIT
awk -F'\t' -v OFS='\t' -v n="$senior" -v m="$model" '$1 !~ /^#/ && $1 == n { if (m != "") $3 = m; print }' "$pool" >"$one"
[ -s "$one" ] || { echo "seniors-council: no senior named $senior in $pool" >&2; exit 2; }

args=(--depth "$depth")
if [ "$with_repo" = 1 ]; then
  if [ -z "$repo_dir" ]; then
    repo_dir=$(git rev-parse --show-toplevel 2>/dev/null) ||
      { echo "seniors-council: --with-repo requires a git repository (or pass --with-repo=<dir>)" >&2; exit 2; }
  fi
  args+=(--with-repo "$repo_dir")
fi

"$consult_sh" "${args[@]}" "$one" "$dir/references/reply-prompt.md" "$packet"
