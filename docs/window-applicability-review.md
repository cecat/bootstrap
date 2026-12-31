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

Gandalf's review identifies a default-policy choice: retain the recorded
Opus/Haiku1M auxiliary configuration explicitly as unverified, or stop that
configuration until model/route capacity evidence is available. Neither
choice proves actual capacity; increasing a configured number cannot make
a smaller upstream window larger. No default change is applied pending
Charlie's decision. PR21 was merged on 2026-12-31, but that merge did not
select either policy or establish model capacity; this decision remains open.

The verifier accepts the Hermes warming log only at1000000 tokens(config).
install-config.sh's PI_ROW hardcodes contextWindow1000000 for Pi's catalog
entries; it does not measure Haiku capacity. Alternate model windows are
therefore not supported end to end by this prose change. Executable
reconciliation needs separate approved scope; no scripts/assertions changed.
