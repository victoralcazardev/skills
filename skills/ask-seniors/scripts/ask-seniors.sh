#!/usr/bin/env bash
# Senior panel: every member of the active seniors pool reviews one packet, once, in parallel.
# Pool lookup: --pool <file>, else ${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/seniors-pool.tsv,
# else references/pool.example.tsv.
# Usage: ask-seniors.sh [--pool <pool.tsv>] <packet-file>. Runner, env and exit codes: consult.sh.
set -euo pipefail
unset CONSULT_REPO
dir=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
pool=
if [ "${1:-}" = "--pool" ]; then
  [ $# -ge 2 ] || { echo "usage: ask-seniors.sh [--pool <pool.tsv>] <packet-file>" >&2; exit 2; }
  pool=$2
  shift 2
fi
[ $# -eq 1 ] || { echo "usage: ask-seniors.sh [--pool <pool.tsv>] <packet-file>" >&2; exit 2; }
if [ -z "$pool" ]; then
  cfg_dir=${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}
  if [ -f "$cfg_dir/seniors-pool.tsv" ]; then
    pool=$cfg_dir/seniors-pool.tsv
  else
    pool=$dir/references/pool.example.tsv
  fi
fi
exec "$dir/scripts/consult.sh" "$pool" "$dir/references/prompt.md" "$1"
