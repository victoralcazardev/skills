#!/usr/bin/env bash
# Edge cases of skills/ask-seniors/scripts/consult.sh:
# a failing or timed-out member is skipped on every backend, a pool whose last line has no newline still
# counts, and a surplus argument is rejected.
set -euo pipefail
# A node may have bwrap without user namespaces or overlay support: skip there, never fail the gate.
bwrap --ro-bind / / --tmpfs /tmp --dev /dev --proc /proc --unshare-pid --overlay-src /usr --tmp-overlay /usr true 2>/dev/null ||
  { echo "skip consult-edge (bwrap missing or unusable)"; exit 0; }
repo=$(cd "$(dirname "$0")/.." && pwd)
run=$repo/skills/ask-seniors/scripts/consult.sh
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/codex"
touch "$t/codex/auth.json"
printf 'RULES\n' >"$t/prompt"
printf 'GOAL\n' >"$t/packet"

# One fake for all backends: it answers, then exits 7 for model "fail" and sleeps past the timeout for "slow".
cat >"$t/bin/member" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
backend=${0##*/}
model= out=
while [ $# -gt 0 ]; do
  case $1 in
    -m|--model) model=$2; shift ;;
    -o) out=$2; shift ;;
  esac
  shift
done
if [ "$backend" != gentle-shell ]; then cat >/dev/null; fi
[ "$model" != slow ] || sleep 3
[ "$model" != silent ] || exit 9
case $backend in
  codex)
    printf 'ANSWER\n' >"$out"
    printf '{"usage":{"input_tokens":1}}\n'
    ;;
  claude)
    if [ "$model" = limit ]; then printf '{"is_error":true,"result":"usage limit reached","usage":{}}\n'
    elif [ "$model" = login ]; then jq -nc --arg r "dir=${CLAUDE_CONFIG_DIR:-default}" '{result: $r, usage: {}}'
    else printf '{"result":"ANSWER","usage":{}}\n'; fi ;;
  gentle-shell) printf 'ANSWER\n' ;;
esac
if [ "$model" = fail ]; then
  echo 'provider denied' >&2
  exit 7
fi
EOF
chmod +x "$t/bin/member"
for backend in codex claude gentle-shell; do
  cp "$t/bin/member" "$t/bin/$backend"
done
export PATH="$t/bin:$PATH"
# A clean HOME: no ~/.gentle-shell, like a node without Gentle Shell.
mkdir -p "$t/home"
export HOME="$t/home" CODEX_CONSULT_HOME="$t/codex" CONSULT_TIMEOUT=1

fail=0
check() { # <label> <expected rc> <expected stdout> <args...>
  local label=$1 expected_rc=$2 expected_out=$3 rc=0
  shift 3
  "$run" "$@" >"$t/out" 2>"$t/err" || rc=$?
  printf '%s' "$expected_out" >"$t/expected"
  if [ "$rc" != "$expected_rc" ] || ! cmp -s "$t/expected" "$t/out"; then
    echo "FAIL $label (rc $rc, want $expected_rc)"; sed 's/^/  | /' "$t/out"; fail=1
  fi
}

for backend in codex claude gs; do
  printf 'x\t%s\tfail\tlow\tfocus\n' "$backend" >"$t/pool"
  check "$backend failure is skipped" 1 $'=== x (fail) ===\nx skipped: provider denied\n' "$t/pool" "$t/prompt" "$t/packet"
  printf 'x\t%s\tslow\tlow\tfocus\n' "$backend" >"$t/pool"
  check "$backend timeout is skipped" 1 $'=== x (slow) ===\nx skipped: timeout after 1s\n' "$t/pool" "$t/prompt" "$t/packet"
done

printf 'x\tgs\tsilent\tlow\tfocus\n' >"$t/pool"
check "a silent failure names its exit code" 1 $'=== x (silent) ===\nx skipped: exit 9, no error output\n' "$t/pool" "$t/prompt" "$t/packet"

head -c 130000 /dev/zero | tr '\0' a >"$t/big"
printf 'x\tgs\tok\tlow\tfocus\n' >"$t/pool"
check "an oversized prompt for gs is a clear skip" 1 $'=== x (ok) ===\nx skipped: prompt over 120000 bytes, too big for one gentle-shell argument: shorten the packet\n' "$t/pool" "$t/prompt" "$t/big"

printf 'x\tgs\tok\tlow\tfocus' >"$t/pool"
check "last pool line without newline counts" 0 $'=== x (ok) ===\nANSWER\n' "$t/pool" "$t/prompt" "$t/packet"

printf 'x\tclaude\tlimit\tlow\tfocus\n' >"$t/pool"
check "a claude error envelope with exit 0 is not an answer" 1 $'=== x (limit) ===\nx skipped: claude error: usage limit reached\n' "$t/pool" "$t/prompt" "$t/packet"
printf 'x\tgs\tslow,ok\tlow\tfocus\n' >"$t/pool"
check "fallbacks share the member's deadline" 1 $'=== x (slow,ok) ===\nx skipped: timeout after 1s\n' "$t/pool" "$t/prompt" "$t/packet"

mkdir -p "$t/cfg" "$t/home/prefclaude"
# shellcheck disable=SC2016  # a literal $HOME, as users write it
printf 'CLAUDE_CONSULT_DIR="$HOME/prefclaude"\nIGNORED=$(touch %s/ran)\n' "$t" >"$t/cfg/preferences.env"
printf 'x\tclaude\tlogin\tlow\tfocus\n' >"$t/pool"
SKILLS_CONFIG_DIR=$t/cfg check "login dir from preferences.env" 0 "=== x (login) ==="$'\n'"dir=$t/home/prefclaude"$'\n' "$t/pool" "$t/prompt" "$t/packet"
[ ! -e "$t/ran" ] || { echo 'FAIL preferences.env was executed'; fail=1; }

printf 'x\tgs\tok\tlow\tfocus\n' >"$t/pool"
printf '\n' >>"$t/pool"
check "surplus argument rejected" 2 '' "$t/pool" "$t/prompt" "$t/packet" unexpected

[ $fail = 0 ] && echo 'PASS consult-edge'
exit $fail
