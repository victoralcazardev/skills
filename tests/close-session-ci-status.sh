#!/usr/bin/env bash
# close-session's ci-status.sh against a fake gh: what each GitHub answer means for the session. Offline.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script="$here/../skills/close-session/scripts/ci-status.sh"
root=$(mktemp -d "${TMPDIR:-/tmp}/close-session-ci.XXXXXX")
trap 'rm -rf "$root"' EXIT
command -v jq >/dev/null || { echo "SKIP: needs jq"; exit 0; }
export HOME="$root" GIT_CONFIG_GLOBAL="$root/gitconfig" CI_POLL_SECONDS=0 CI_GRACE_SECONDS=0 CI_WAIT_MINUTES=1
git config --global user.email test@example.com
git config --global user.name Test
git init -q "$root/repo"
git -C "$root/repo" commit -q --allow-empty -m base
git -C "$root/repo" remote add origin https://github.com/example/repo.git
mkdir "$root/bin"
# Answer n of the fake is the file answer.n; the last one repeats. An answer "down" fails.
cat >"$root/bin/gh" <<'F'
#!/usr/bin/env bash
n=$(($(cat "$HOME/calls" 2>/dev/null || echo 0) + 1)); echo "$n" >"$HOME/calls"
while [ ! -f "$HOME/answer.$n" ]; do n=$((n - 1)); done
[ "$(cat "$HOME/answer.$n")" != down ] || exit 1
cat "$HOME/answer.$n"
F
chmod +x "$root/bin/gh"
export PATH="$root/bin:$PATH"

failures=0
run() { # <id> <workflow> <status> <conclusion> [event] [workflow id, its name by default]
  printf '{"databaseId":%s,"workflowName":"%s","status":"%s","conclusion":"%s","event":"%s","workflowDatabaseId":"%s","url":"u%s"}' \
    "$1" "$2" "$3" "$4" "${5:-push}" "${6:-$2}" "$1"
}
expect() { # <name> <exit> <text in the output> <answer>...
  local name=$1 want=$2 text=$3 n=0 rc=0 out; shift 3
  rm -f "$root"/answer.* "$root/calls"
  for a in "$@"; do n=$((n + 1)); printf '%s' "$a" >"$root/answer.$n"; done
  out=$("$script" "$root/repo" HEAD 2>/dev/null) || rc=$?
  [ "$rc" = "$want" ] || { echo "FAIL: $name: exit $rc, want $want"; failures=$((failures + 1)); }
  [[ $out == *"$text"* ]] || { echo "FAIL: $name: '$out' lacks '$text'"; failures=$((failures + 1)); }
}
expect "green" 0 "tests success" "[$(run 1 tests completed success)]"
expect "red names the run" 1 "tests failure u1" "[$(run 1 tests completed failure),$(run 2 lint completed success)]"
expect "waits for the end" 1 "tests failure" "[$(run 1 tests in_progress '')]" "[$(run 1 tests completed failure)]"
expect "one lost answer is not a verdict" 0 "tests success" down "[$(run 1 tests completed success)]"
expect "a rerun replaces the first result" 0 "tests success" "[$(run 2 tests completed success),$(run 1 tests completed failure)]"
expect "two workflows with one name" 1 "CI failure u1" "[$(run 2 CI completed success push b),$(run 1 CI completed failure push a)]"
CI_GRACE_SECONDS=1 CI_POLL_SECONDS=1 expect "a workflow that appears late" 1 "lint failure" "[$(run 1 tests completed success)]" "[$(run 1 tests completed success),$(run 2 lint completed failure)]"
expect "cancelled by a newer push" 3 "cancelled" "[$(run 1 tests completed cancelled)]"
expect "GitHub's own runs do not count" 0 "no run" "[$(run 1 Dependabot completed failure dynamic)]"
expect "no CI for this commit" 0 "no run" "[]"
CI_WAIT_MINUTES=0 expect "still running" 3 "still running" "[$(run 1 tests queued '')]"
CI_WAIT_MINUTES=0 expect "no answer is not green" 3 "does not answer" down
git -C "$root/repo" remote set-url origin "$root/elsewhere"
expect "not on GitHub" 0 "not on GitHub" down
[ "$failures" = 0 ] || exit 1
echo "OK close-session-ci-status"
