# Hardening lenses

Check each lens against the scoped code. Report a finding only with evidence and a real consequence.

| Lens | Look for |
| --- | --- |
| Correctness | Wrong results, off-by-one, wrong conditions, unhandled states, broken edge cases (empty, missing, duplicate, large, concurrent, non-ASCII) |
| Error handling | Swallowed exceptions, generic catches, errors that lose context, partial writes with no rollback, silent fallbacks that hide failures |
| Security | Unvalidated input at trust boundaries, injection, secrets in code or logs, overly broad permissions, unsafe deserialization |
| Types and contracts | `any`/untyped boundaries, implicit formats, nullable values used as present, contracts other code relies on |
| Dead code and redundancy | Unused code, duplicate logic, code that rebuilds something the repo or the standard library already has |
| Simplicity | Needless indirection, deep nesting, flags that are never used, abstractions with one caller |
| Performance | Repeated work in loops, unbounded reads, N+1 calls, blocking I/O on hot paths. Flag only with a plausible real load. |
| Robustness | Timeouts, retries, idempotency, resource cleanup, behavior on re-run and interruption |
| Observability | Missing or context-free logs at key boundaries, secrets or PII leaked in logs/traces, unactionable error messages (missing operation, input, or next step), wrong or ambiguous exit codes, missing health or metrics signals, or failures that cannot be diagnosed in production or headless runs |
| Tests | Behavior with no test, tests that assert nothing observable, flaky or order-dependent tests |
| Readability | Misleading names, comments that contradict the code, missing why-comments on non-obvious decisions |
| Integration and docs | Callers, config, CLI help, README or `AGENTS.md` lines that the code no longer matches |

## Do not flag

- Style preferences the formatter or linter already decides.
- Rewrites to a different paradigm or library.
- Hypothetical scale with no evidence of the load.
- Pre-existing issues outside the scope. List them under Pending only when they are serious.
