#!/usr/bin/env bash
# State across fallback attempts and the submodule snapshot:
# a failed model's answer file never counts for the next model, a model is never listed twice, and untracked
# non-ignored files inside a submodule reach the snapshot.
set -euo pipefail
# A node may have bwrap without user namespaces or overlay support: skip there, never fail the gate.
bwrap --ro-bind / / --tmpfs /tmp --dev /dev --proc /proc --unshare-pid --overlay-src /usr --tmp-overlay /usr true 2>/dev/null ||
  { echo "skip consult-state (bwrap missing or unusable)"; exit 0; }
root=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
export HOME="$t/home" PATH="$t/bin:/usr/bin:/bin" GIT_CONFIG_GLOBAL=/dev/null
export CODEX_CONSULT_HOME="$HOME/.codex-consult"
mkdir -p "$CODEX_CONSULT_HOME" "$t/bin" "$t/pkg" "$t/sub"
touch "$CODEX_CONSULT_HOME/auth.json"
printf 'Review\n' >"$t/prompt"
printf 'Goal\n' >"$t/packet"

cat >"$t/pkg/codex" <<'FAKE'
#!/usr/bin/env bash
model= out=
while [ $# -gt 0 ]; do
  case $1 in
    -m) model=$2; shift ;;
    -o) out=$2; shift ;;
  esac
  shift
done
printf '%s\n' "$model" >>"$CODEX_HOME/attempts"
case $model in
  fail) printf 'STALE\n' >"$out"; exit 7 ;;
  empty) exit 0 ;;
  snapshot)
    if [ -r "a&b/untracked" ] && [ -r "a&b/child dir/untracked file" ] && [ -r "a&b/child dir/tracked" ] &&
      [ ! -e .env ] && [ ! -e "a&b/.env" ] && [ ! -e "a&b/child dir/.env" ]; then
      printf 'PRESENT\n' >"$out"
    else
      printf 'MISSING\n' >"$out"
    fi ;;
esac
FAKE
chmod +x "$t/pkg/codex"
ln -s "$t/pkg/codex" "$t/bin/codex"
run="$root/skills/ask-seniors/scripts/consult.sh"
fail=0

printf 'x\tcodex\tfail,empty\tlow\tfocus\n' >"$t/pool"
rc=0
"$run" "$t/pool" "$t/prompt" "$t/packet" >"$t/out" 2>"$t/err" || rc=$?
if [ "$rc" = 0 ] || grep -q STALE "$t/out"; then
  echo 'FAIL stale failed answer accepted'
  fail=1
fi

: >"$CODEX_CONSULT_HOME/attempts"
printf 'x\tcodex\tfail,fail\tlow\tfocus\n' >"$t/pool"
rc=0
"$run" "$t/pool" "$t/prompt" "$t/packet" >"$t/out" 2>"$t/err" || rc=$?
if [ "$rc" != 2 ] || [ -s "$CODEX_CONSULT_HOME/attempts" ] || ! grep -q "consult: line 1: model listed twice: fail" "$t/err"; then
  echo 'FAIL a model listed twice is not rejected before any attempt'
  fail=1
fi

for r in repo sub leaf; do
  git init -q "$t/$r"
  git -C "$t/$r" config user.name Verifier
  git -C "$t/$r" config user.email verifier@example.invalid
  printf 'tracked\n' >"$t/$r/tracked"
  printf '.env\n' >"$t/$r/.gitignore"
  git -C "$t/$r" add .
  git -C "$t/$r" commit -qm fixture
done
# Nested: repo/"a&b"/"child dir" (a path with a space), an untracked file and an ignored .env at every level.
git -C "$t/sub" -c protocol.file.allow=always submodule add -q "$t/leaf" "child dir" 2>/dev/null
git -C "$t/sub" commit -qam nested
git -C "$t/repo" -c protocol.file.allow=always submodule add -q "$t/sub" "a&b" 2>/dev/null
git -C "$t/repo" -c protocol.file.allow=always submodule update -q --init --recursive 2>/dev/null
printf 'CANARY\n' >"$t/repo/a&b/untracked"
printf 'NESTED\n' >"$t/repo/a&b/child dir/untracked file"
printf 'SECRET\n' | tee "$t/repo/.env" "$t/repo/a&b/.env" >"$t/repo/a&b/child dir/.env"
printf 'x\tcodex\tsnapshot\tlow\tfocus\n' >"$t/pool"
CONSULT_REPO="$t/repo" "$run" "$t/pool" "$t/prompt" "$t/packet" >"$t/out" 2>"$t/err"
if ! grep -qx PRESENT "$t/out"; then
  echo 'FAIL untracked submodule file omitted, or its ignored .env shown'
  fail=1
fi
[ "$fail" = 0 ] && echo 'PASS consult-state'
exit "$fail"
