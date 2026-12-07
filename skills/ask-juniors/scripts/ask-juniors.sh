#!/usr/bin/env bash
# Junior panel: every member of the active juniors pool checks one packet, once, in parallel, reading the repo
# read-only inside a jail.
# Pool lookup: --pool <file>, else ${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/juniors-pool.tsv,
# else references/pool.example.tsv.
# Usage: ask-juniors.sh [--pool <pool.tsv>] <packet-file> [repo-dir, default: the git root of $PWD]; git repos only.
# Uses ask-seniors' runner (consult.sh): env and exit codes there.
set -euo pipefail
dir=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
pool=
if [ "${1:-}" = "--pool" ]; then
  [ $# -ge 2 ] || { echo "usage: ask-juniors.sh [--pool <pool.tsv>] <packet-file> [repo-dir]" >&2; exit 2; }
  pool=$2
  shift 2
fi
[ $# -ge 1 ] && [ $# -le 2 ] || { echo "usage: ask-juniors.sh [--pool <pool.tsv>] <packet-file> [repo-dir]" >&2; exit 2; }
if [ -z "$pool" ]; then
  cfg_dir=${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}
  if [ -f "$cfg_dir/juniors-pool.tsv" ]; then
    pool=$cfg_dir/juniors-pool.tsv
  else
    pool=$dir/references/pool.example.tsv
  fi
fi
root=${2:-}
# Separate from the export: "export X=$(cmd)" hides cmd's failure, and an empty CONSULT_REPO runs without repo mode.
[ -n "$root" ] || root=$(git rev-parse --show-toplevel 2>/dev/null) ||
  { echo "ask-juniors: not in a git repository; pass a repo dir" >&2; exit 2; }
export CONSULT_REPO=$root
export CONSULT_TIMEOUT=${CONSULT_TIMEOUT:-600} # reading the repo takes longer than answering from a packet
exec "$dir/../ask-seniors/scripts/consult.sh" "$pool" "$dir/references/prompt.md" "$1"
