# Remaining model and fallback contracts

Baseline: PR #18 merge `0a15a39`. Documentation/source review only; no model,
failover, credential or Gateway operation performed.

OpenClaw's selection-source table says an explicit agent primary has no
fallback unless its model object has its own fallbacks. The optional base
spec now preserves each selected primary and requests per-agent chains where
needed, not only a defaults chain that explicit selections ignore. Shared
primary agents still use defaults. Endpoint completion is not failover proof.
Source: https://docs.openclaw.ai/concepts/model-failover

This is a changed optional written build contract, not a live configuration
change. Oversized-session behavior and real switches remain untested; the
owner's dated failover runbook stays unchanged. Hermes window/warning and
fresh-build token-skip contracts remain under review, not waived.
