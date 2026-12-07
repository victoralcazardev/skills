# Security Policy

## Supported versions

Only the latest release on `main` receives fixes.

## Reporting a vulnerability

Please report vulnerabilities privately through GitHub's
[private vulnerability reporting](https://github.com/victoralcazardev/skills/security/advisories/new),
not in a public issue. Include the affected skill or script, the steps to reproduce, and the impact.
You should get a first reply within 7 days.

## Scope

In scope:

- Escapes from the `bwrap` jail used by `skills/ask-seniors/scripts/consult.sh` (reading files outside the
  mounted login directory or repository, writing to the host, reaching host D-Bus).
- A script running a model unconfined instead of exiting `2` when `bwrap` is missing.
- Skills or scripts that write credentials or tokens into `~/.config/skills/`, the repository, or logs.
- Unsafe git behavior in `close-session` scripts (pushing untested commits, deleting another session's work).

Out of scope: vulnerabilities in the third-party CLIs (`claude`, `codex`, `agy`, `gentle-shell`) or model
providers themselves; report those to their vendors.
