# Window applicability — evidence boundary

Baseline: PR #20 merge `e40bd8f`. No model request, runtime config, endpoint
capacity probe or Gateway operation performed.

The base spec already requires model-specific windows but also gives
unconditional 1M main/Haiku examples. The change preserves the exact dated
Opus probe, logs and historical configuration while distinguishing capacity
evidence for one model/route from examples for another. Selected models remain
unchanged; unknown capacity must be reported, never fabricated or silently
substituted. Both pin/base-url and escaped auxiliary keys remain.

Actual Argo alias capacities remain unverified for the current deployment.
This proposal reconciles applicability wording; it does not satisfy a runtime
capacity gate. In particular, the Opus measurement is not Haiku evidence.
The OpenClaw guessed 128000 warning remains; do not replace it with an
unverified universal 1M value. Model/window verification is separate approved work.

## Blocking owner decision and executable limits

Charlie selected option A on 2026-12-31: block the auxiliary-window
configuration pending model/route capacity evidence. Do not apply an unverified
historical 1M default or silently accept a catalog guess; report the blocked
configuration and continue unrelated authorized work. No selected model is
substituted. Fallback work is deferred by the owner. This does not disable or
rewrite a running agent, authorize a capacity probe, or prove actual capacity.
PR21's earlier merge did not choose this policy; the subsequent owner message did.

The verifier accepts the Hermes warming log only at1000000 tokens(config).
install-config.sh's PI_ROW hardcodes contextWindow1000000 for Pi's catalog
entries; it does not measure Haiku capacity. Alternate model windows are
therefore not supported end to end by this prose change. Executable
reconciliation needs separate approved scope; no scripts/assertions changed.
