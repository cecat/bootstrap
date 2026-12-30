# Validation-contract reconciliation

Baseline: PR #16 merge `0f22945`. No live token, model, channel, doctor or
runtime test was run; this is a proposed staged-instruction correction.

- Pi's getMe example now matches the existing host token-check implementation:
  printf sends a curl config URL through stdin with `-K -` and a 20-second
  bound. Curl's local manual confirms config filename '-' means stdin.
  The token is not a curl argument; tracing/verbose URL output is prohibited
  and report output must not echo a token-bearing error URL.
- Completion distinguishes the explicitly required private Active Memory
  chat.send acceptance test from prohibited ad hoc/live-bot messaging.
  Human channel round-trips remain required and are not delegated to Pi.

These changes reconcile existing procedures, not new runtime authorization
for this assistant. Central env versus required vendor credential files,
fresh-build versus token skip, seed lifecycle and fallback/window semantics
remain open and are not silently resolved.

The host-script comparison verifies stdin transport and timeout, not guaranteed
safe output: its rejection/unreachable diagnostics are not fully sanitized.
The specification forbids token-bearing reports, but that is an instruction,
not implemented redaction. No checker-output safety guarantee is claimed;
any executable sanitization change requires separate scope and review.
