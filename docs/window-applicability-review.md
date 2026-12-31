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
