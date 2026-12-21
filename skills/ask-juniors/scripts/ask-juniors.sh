#!/usr/bin/env bash
# Junior panel: every member of the active juniors pool checks one packet, once, in parallel, reading the repo
# read-only inside a jail.
# Pool lookup: --pool <file>, else ${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}/juniors-pool.tsv,
# else references/pool.example.tsv (with a /setup-skills hint on stderr).
# Usage: ask-juniors.sh [--pool <pool.tsv>] [--depth standard|deep] [--diff <base>] <packet-file> [repo-dir]
# Uses ask-seniors' runner (consult.sh): env and exit codes there.
set -euo pipefail
dir=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
cfg_dir=${SKILLS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/skills}

usage() {
  echo "usage: ask-juniors.sh [--pool <pool.tsv>] [--depth standard|deep] [--diff <base>] <packet-file> [repo-dir]" >&2
  exit 2
}

consult_sh="$dir/../ask-seniors/scripts/consult.sh"
if [ ! -x "$consult_sh" ]; then
  echo "ask-juniors: missing $consult_sh (install ask-seniors alongside ask-juniors)" >&2
  exit 2
fi

pool=
depth=${CONSULT_DEPTH:-standard}
diff_base=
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
    --diff)
      [ $# -ge 2 ] || usage
      diff_base=$2; shift 2 ;;
    --diff=*)
      diff_base=${1#--diff=}; shift ;;
    --)
      shift
      while [ $# -gt 0 ]; do positional+=("$1"); shift; done ;;
    -*)
      echo "ask-juniors: unknown option: $1" >&2; usage ;;
    *)
      positional+=("$1"); shift ;;
  esac
done

[ "${#positional[@]}" -ge 1 ] && [ "${#positional[@]}" -le 2 ] || usage
packet=${positional[0]}
root=${positional[1]:-}

if [ -z "$pool" ]; then
  if [ -f "$cfg_dir/juniors-pool.tsv" ]; then
    pool=$cfg_dir/juniors-pool.tsv
  else
    pool=$dir/references/pool.example.tsv
    echo "ask-juniors: no personal pool at $cfg_dir/juniors-pool.tsv — using pool.example.tsv (run /setup-skills to configure your own pool)" >&2
  fi
fi

# Separate from the export: "export X=$(cmd)" hides cmd's failure, and an empty CONSULT_REPO runs without repo mode.
[ -n "$root" ] || root=$(git rev-parse --show-toplevel 2>/dev/null) ||
  { echo "ask-juniors: not in a git repository; pass a repo dir" >&2; exit 2; }

tmp_pkt=
trap 'rm -f "${tmp_pkt:-}"' EXIT
if [ -n "$diff_base" ]; then
  [[ -f $packet && -s $packet ]] || { echo "ask-juniors: empty or missing packet: $packet" >&2; exit 2; }
  base_sha=$(git -C "$root" rev-parse --verify "${diff_base}^{commit}" 2>/dev/null) ||
    { echo "ask-juniors: invalid --diff base '$diff_base' in $root" >&2; exit 2; }
  tmp_pkt=$(mktemp)
  diff_max=60000
  diff_body=$(git -C "$root" diff "$base_sha" --) || { echo "ask-juniors: git diff against '$diff_base' failed" >&2; exit 2; }
  {
    cat "$packet"
    printf '\n\nDIFF STAT (against %s):\n' "$diff_base"
    git -C "$root" diff --stat "$base_sha" --
    printf '\nDIFF (against %s):\n' "$diff_base"
    if [ "${#diff_body}" -gt "$diff_max" ]; then
      printf '%s\n\n[diff truncated at %d bytes; read full files in the repo snapshot]\n' "${diff_body:0:$diff_max}" "$diff_max"
    else
      printf '%s\n' "$diff_body"
    fi
  } >"$tmp_pkt"
  packet=$tmp_pkt
fi

export CONSULT_REPO=$root
export CONSULT_TIMEOUT=${CONSULT_TIMEOUT:-600} # reading the repo takes longer than answering from a packet
"$consult_sh" --depth "$depth" "$pool" "$dir/references/prompt.md" "$packet"
