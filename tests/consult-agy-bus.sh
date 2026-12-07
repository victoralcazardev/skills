#!/usr/bin/env bash
# The agy member's jail through the real xdg-dbus-proxy, with a fake agy: only the keyring service is reachable
# (systemd is not), the agy file is bound alone, ~/.gemini is empty, the environment is clean, and the proxy is
# gone after success, failure and timeout. Never reads a credential. Skips without a desktop bus or the proxy.
set -euo pipefail
command -v xdg-dbus-proxy >/dev/null && command -v busctl >/dev/null && [[ -n ${DBUS_SESSION_BUS_ADDRESS:-} ]] ||
  { echo 'skip consult-agy-bus (no desktop bus or xdg-dbus-proxy)'; exit 0; }
bwrap --ro-bind / / --tmpfs /tmp --dev /dev --proc /proc --unshare-pid true 2>/dev/null ||
  { echo 'skip consult-agy-bus (bwrap missing or unusable)'; exit 0; }
root=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
mkdir -p "$t/home/.local/bin"
export HOME=$t/home PATH=$t/home/.local/bin:/usr/bin:/bin CONSULT_TIMEOUT=2 VERIFY_SENTINEL=marker
printf neighbor >"$HOME/.local/bin/neighbor"
cat >"$HOME/.local/bin/agy" <<'FAKE'
#!/bin/bash
set -eu
model=
while (($#)); do case $1 in --model) model=$2; shift;; esac; shift; done
case $model in slow) sleep 9;; fail) echo deliberate >&2; exit 9;; esac
[[ ! -e ${0%/*}/neighbor && -z $(ls -A "$HOME/.gemini") && -z ${VERIFY_SENTINEL:-} ]]
if busctl --user --timeout=1 call org.freedesktop.systemd1 /org/freedesktop/systemd1 org.freedesktop.systemd1.Manager ListUnits >"$TMPDIR/denied" 2>&1; then exit 8; fi
grep -q 'org.freedesktop.DBus.Error.ServiceUnknown' "$TMPDIR/denied"
printf '{"status":"SUCCESS","response":"OK"}\n'
FAKE
chmod +x "$HOME/.local/bin/agy"
printf RULES >"$t/prompt"; printf GOAL >"$t/packet"
proxies() { (pgrep -x xdg-dbus-proxy || :) | sort; }
before=$(proxies)
for model in ok fail slow; do
  printf 'n\tagy\t%s\thigh\tfocus\n' "$model" >"$t/pool"
  rc=0; "$root/skills/ask-seniors/scripts/consult.sh" "$t/pool" "$t/prompt" "$t/packet" >"$t/out" 2>"$t/err" || rc=$?
  case $model in ok) want=0; line=OK;; fail) want=1; line='n skipped: deliberate';; slow) want=1; line='n skipped: timeout after 2s';; esac
  [[ $rc == "$want" ]] || { echo "FAIL $model: exit $rc, want $want"; exit 1; }
  grep -qxF "$line" "$t/out" || { echo "FAIL $model: no line '$line'"; cat "$t/out"; exit 1; }
  [[ $(proxies) == "$before" ]] || { echo "FAIL $model: xdg-dbus-proxy left running"; exit 1; }
done
echo 'PASS consult-agy-bus (3 cases)'
