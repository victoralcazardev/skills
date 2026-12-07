#!/usr/bin/env bash
# seniors-council round 2: one senior of the active seniors pool answers objections to its own round-1 answer.
# Pool lookup: --pool <file>, else ${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/seniors-pool.tsv,
# else ../ask-seniors/references/pool.example.tsv.
# Usage: council-reply.sh [--pool <pool.tsv>] <senior> <reply-packet>. Stateless: the packet carries the round-1
# packet, the senior's answer and the objections. Runner, env and exit codes: ask-seniors' consult.sh.
set -euo pipefail
unset CONSULT_REPO
dir=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
pool=
if [ "${1:-}" = "--pool" ]; then
  [ $# -ge 2 ] || { echo "usage: council-reply.sh [--pool <pool.tsv>] <senior> <reply-packet>" >&2; exit 2; }
  pool=$2
  shift 2
fi
[ $# -eq 2 ] || { echo "usage: council-reply.sh [--pool <pool.tsv>] <senior> <reply-packet>" >&2; exit 2; }
if [ -z "$pool" ]; then
  cfg_dir=${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}
  if [ -f "$cfg_dir/seniors-pool.tsv" ]; then
    pool=$cfg_dir/seniors-pool.tsv
  else
    pool=$dir/../ask-seniors/references/pool.example.tsv
  fi
fi
[[ -f $pool && -s $pool ]] || { echo "seniors-council: empty or missing pool: $pool" >&2; exit 2; }
one=$(mktemp); trap 'rm -f "$one"' EXIT
awk -F'\t' -v n="$1" '$1 !~ /^#/ && $1 == n' "$pool" >"$one"
[ -s "$one" ] || { echo "seniors-council: no senior named $1 in $pool" >&2; exit 2; }
"$dir/../ask-seniors/scripts/consult.sh" "$one" "$dir/references/reply-prompt.md" "$2"
