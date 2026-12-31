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

## Hermes pin-warning source review

Public v0.23.0 context_pin.py resolves advertised windows from local endpoint
cache, metadata disk cache and hardcoded catalog. It warns once per model/pin
within a process on disagreement; no metadata from models endpoint does not
imply no warning. Rendered pinned labels and dated config warming logs are
different surfaces. The spec now states these distinctions, preserving the
2026-12-04 logs, warning example and named upstream capacity measurement.
Source: https://raw.githubusercontent.com/NousResearch/hermes-agent/v0.23.0/agent/context_pin.py

No exact public Argo-alias/window mapping was established. The recorded1M
upstream ceiling belongs to that named model/route/date; do not generalize
it to arbitrary selected models. Unconditional window examples remain a
separate unresolved applicability question. No source review here tests the
current VM or proves fallback/oversized-session behavior.
