#!/usr/bin/env bash
# Wait for the GitHub Actions runs of a commit that finish.sh pushed, and say how they ended.
#
#   ci-status.sh <path> <pushed commit>
#
# <path> is any checkout of the repo. Read-only, holds no lock; it can take as long as the CI does, so run it in the
# background. Prints one line per workflow. CI_WAIT_MINUTES (40) is the longest wait.
# Exit 0 green, or there is nothing to wait for. 1 red. 2 usage. 3 unknown: no gh, no answer, cancelled, or still running.
set -euo pipefail
[ $# = 2 ] || { sed -n '4p' "${BASH_SOURCE[0]}" | cut -c3- >&2; exit 2; }
cd "$1" || exit 2
sha=$(git rev-parse --verify -q "$2^{commit}") || { echo "ci: $2 is not a commit" >&2; exit 2; }
case $(git remote get-url origin 2>/dev/null) in *github.com[:/]*) ;; *) echo "ci: none, origin is not on GitHub"; exit 0 ;; esac
if ! command -v gh >/dev/null || ! command -v jq >/dev/null; then echo "ci: unknown, it needs gh and jq"; exit 3; fi

poll=${CI_POLL_SECONDS:-15} grace=${CI_GRACE_SECONDS:-60}
end=$((SECONDS + ${CI_WAIT_MINUTES:-40} * 60)) start=$SECONDS runs="" # empty: GitHub has not answered yet
while :; do
  # `dynamic` runs are GitHub's own (Dependabot, dependency graph). A workflow started twice counts once, the last time.
  if new=$(timeout 60 gh run list --commit "$sha" --limit 50 --json databaseId,workflowDatabaseId,workflowName,status,conclusion,event,url |
    jq -c '[.[] | select(.event != "dynamic")] | group_by(.workflowDatabaseId) | map(max_by(.databaseId))'); then
    runs=$new
    # GitHub takes some seconds to create the runs of a push, and not all at once: no verdict before the grace ends.
    if [ $((SECONDS - start)) -ge "$grace" ]; then
      [ "$runs" != "[]" ] || { echo "ci: no run for this commit"; exit 0; }
      ! jq -e 'all(.status == "completed")' <<<"$runs" >/dev/null || break
    fi
  fi
  if [ "$SECONDS" -ge "$end" ]; then
    [ -n "$runs" ] && echo "ci: still running after the longest wait" || echo "ci: unknown, GitHub does not answer"
    exit 3
  fi
  sleep "$poll"
done
jq -r '.[] | "ci: \(.workflowName) \(.conclusion) \(.url)"' <<<"$runs"
jq -e 'all(.conclusion | IN("success", "skipped", "neutral"))' <<<"$runs" >/dev/null && exit 0
# A newer push cancels the older run: that is not a failure of this commit.
jq -e 'any(.conclusion | IN("success", "skipped", "neutral", "cancelled") | not)' <<<"$runs" >/dev/null && exit 1
exit 3
