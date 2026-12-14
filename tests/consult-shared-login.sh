#!/usr/bin/env bash
# Offline test of shared-login concurrency in skills/ask-seniors/scripts/consult.sh:
# two pool members share one writable login dir, both run concurrently without forced serialization,
# a simulated refresh/lock failure in one does not break the other, and consult.sh never reads credential
# contents directly. Fake backends only, no real credentials, no network.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
run=$root/skills/ask-seniors/scripts/consult.sh

# A node may have bwrap without user namespaces or overlay support: skip there, never fail the gate.
bwrap --ro-bind / / --tmpfs /tmp --dev /dev --proc /proc --unshare-pid --overlay-src /usr --tmp-overlay /usr true 2>/dev/null ||
  { echo "skip consult-shared-login (bwrap missing or unusable)"; exit 0; }

t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
fail=0
check() { if eval "$2"; then :; else echo "FAIL $1"; fail=1; fi; }

mkdir -p "$t/home" "$t/bin" "$t/shared" "$t/repo"
git init -q "$t/repo"
echo tracked >"$t/repo/marker"
git -C "$t/repo" config user.email t@example.invalid
git -C "$t/repo" config user.name t
git -C "$t/repo" add marker
git -C "$t/repo" commit -qm fixture
printf 'Review this fixture.\n' >"$t/prompt"
printf 'GOAL: shared-login concurrency\n' >"$t/packet"

# Dummy credential canary: consult.sh may test that auth.json exists, but must never read or print its contents.
canary="AUTH-TOKEN-CANARY-DO-NOT-PRINT-7f3a"
printf '{"token":"%s"}\n' "$canary" >"$t/shared/auth.json"

cat >"$t/bin/codex" <<'EOF'
#!/usr/bin/env bash
out= model=
while [ $# -gt 0 ]; do
  case $1 in
    -o) out=$2; shift ;;
    -m) model=$2; shift ;;
  esac
  shift
done
cat >/dev/null # consume the prompt
login=${CODEX_HOME:?}
markdir="$login/test-markers"
mkdir -p "$markdir"
date +%s%3N >"$markdir/$model.start"
# Benign atomic refresh in the shared login dir, like a rotated OAuth token.
tmp="$login/.refresh.$$.$RANDOM.tmp"
printf 'simulated-refreshed-token-%s-%s\n' "$model" "$$" >"$tmp"
mv -f "$tmp" "$login/session.json"
sleep 0.4
case "$model" in
  *fail*)
    echo "refresh failed: simulated shared-login refresh lock error" >&2
    exit 1 ;;
esac
printf 'fake answer from %s\n' "$model" >"$out"
echo '{"type":"turn.completed","usage":{"input_tokens":10,"output_tokens":5}}'
date +%s%3N >"$markdir/$model.end"
EOF
chmod +x "$t/bin/codex"

export HOME="$t/home" PATH="$t/bin:$PATH" CONSULT_TIMEOUT=10
unset CODEX_CONSULT_HOME CLAUDE_CONSULT_DIR CODEX_HOME CLAUDE_CONFIG_DIR

# a) Concurrent shared-login success: both members use the same temporary login dir and must overlap.
printf 'ok\tcodex\tm-ok\tlow\tfocus-one\t%s\nok2\tcodex\tm-ok2\tlow\tfocus-two\t%s\n' \
  "$t/shared" "$t/shared" >"$t/pool-ok.tsv"
rm -rf "$t/shared/test-markers"
rc=0; "$run" --with-repo "$t/repo" "$t/pool-ok.tsv" "$t/prompt" "$t/packet" >"$t/out-ok" 2>"$t/err-ok" || rc=$?
check "shared-login success: exit 0 and both answers collected" \
  '[ $rc = 0 ] && grep -qx "=== ok (m-ok) ===" "$t/out-ok" && grep -qx "=== ok2 (m-ok2) ===" "$t/out-ok" && grep -qx "fake answer from m-ok" "$t/out-ok" && grep -qx "fake answer from m-ok2" "$t/out-ok"'
check "shared-login success: no skipped member" '! grep -q " skipped: " "$t/out-ok"'
s1=$(cat "$t/shared/test-markers/m-ok.start" 2>/dev/null || echo "")
e1=$(cat "$t/shared/test-markers/m-ok.end" 2>/dev/null || echo "")
s2=$(cat "$t/shared/test-markers/m-ok2.start" 2>/dev/null || echo "")
e2=$(cat "$t/shared/test-markers/m-ok2.end" 2>/dev/null || echo "")
if [[ $s1 =~ ^[0-9]+$ && $e1 =~ ^[0-9]+$ && $s2 =~ ^[0-9]+$ && $e2 =~ ^[0-9]+$ ]]; then
  max_start=$s1; if [ "$s2" -gt "$max_start" ]; then max_start=$s2; fi
  min_end=$e1; if [ "$e2" -lt "$min_end" ]; then min_end=$e2; fi
  check "shared-login success: member execution windows overlap (parallel, no forced serialization)" \
    '[ "$max_start" -lt "$min_end" ]'
else
  check "shared-login success: both members wrote start and end markers" 'false'
fi
check "shared-login success: atomic refreshes completed in shared dir" \
  '[ -s "$t/shared/session.json" ] && ! find "$t/shared" -maxdepth 1 -name "*.tmp" -print -quit | grep -q .'
check "shared-login success: credential contents never printed" '! grep -qF "$canary" "$t/out-ok" "$t/err-ok"'

# b) Simulated shared-login refresh failure in one member: the other member's answer stays intact.
printf 'ok\tcodex\tm-ok\tlow\tfocus-one\t%s\nbad\tcodex\tm-fail\tlow\tfocus-two\t%s\n' \
  "$t/shared" "$t/shared" >"$t/pool-fail.tsv"
rm -rf "$t/shared/test-markers"
rc=0; "$run" "$t/pool-fail.tsv" "$t/prompt" "$t/packet" >"$t/out-fail" 2>"$t/err-fail" || rc=$?
check "failure isolation: exit 0 and member 1 answer collected" \
  '[ $rc = 0 ] && grep -qx "=== ok (m-ok) ===" "$t/out-fail" && grep -qx "fake answer from m-ok" "$t/out-fail"'
check "failure isolation: only member 1 answer collected" \
  '[ "$(grep -c "^fake answer from " "$t/out-fail")" = 1 ]'
check "failure isolation: member 2 error reported clearly in summary" \
  'grep -qx "=== bad (m-fail) ===" "$t/out-fail" && grep -qx "bad skipped: refresh failed: simulated shared-login refresh lock error" "$t/out-fail"'
check "failure isolation: credential contents never leaked" '! grep -qF "$canary" "$t/out-fail" "$t/err-fail"'

# c) Static guard: no direct credential content inspection, no forced serialization; login dir is mount-only.
code=$(grep -vE '^[[:space:]]*#' "$run")
cred_bad=0
if printf '%s\n' "$code" | grep -Ei '(auth\.json|AGY_TOKEN_FILE|\$agy_tok|oauth-token|credentials)' |
   grep -Eq '(^|[^[:alnum:]_])(cat|grep|jq|sed|awk|head|tail|cut|tr|strings|xxd|od|base64|read|source)([^[:alnum:]_]|$)|\$\(<'; then
  cred_bad=1
fi
check "static guard: consult.sh never reads credential file contents directly" '[ $cred_bad = 0 ]'
mount_ok=0
grep -qF -- '--bind "$own_src" "$own"' "$run" && mount_ok=1 || true
check "static guard: consult.sh passes the login dir to the jail as a mount" '[ $mount_ok = 1 ]'
lock_bad=0
if printf '%s\n' "$code" | grep -Eq '(^|[^[:alnum:]_])(flock|lockfile|lockf)([^[:alnum:]_]|$)'; then
  lock_bad=1
fi
check "static guard: consult.sh has no lock/serialization primitive" '[ $lock_bad = 0 ]'
bg_ok=0 wait_ok=0
grep -qE '\)[[:space:]]*&[[:space:]]*$' "$run" && bg_ok=1 || true
grep -qE '^wait[[:space:]]*$' "$run" && wait_ok=1 || true
check "static guard: consult.sh launches pool members in parallel and waits once" \
  '[ $bg_ok = 1 ] && [ $wait_ok = 1 ]'

[ $fail = 0 ] && echo "PASS consult-shared-login"
exit $fail
