# Version-dependent contract reconciliation

Baseline: PR #15 merge `94ff31f`. Read-only vendor/source review; no runtime
configuration, doctor, model probe, update or verifier execution performed.

## OpenClaw compaction proposal

The base spec demanded an auxiliary compaction model unconditionally, while
its verifier already records retirement of that key by 2026.12.21. Vendor
compaction documentation states the session model/account is used. The spec
now distinguishes legacy supported overrides from current built-in behavior,
requires reporting the unavailable override, and does not implicitly install
a context engine. The historical thinking/summary-failure rationale remains.
Source: https://docs.openclaw.ai/concepts/compaction

This changes the written build requirement for versions rejecting the key;
owner review must approve accepting documented session-model compaction rather
than selecting a new context engine. No verifier assertion is changed.

## Still unresolved

Hermes warning labels and model-specific main/aux windows require its own
supported-version documentation, not OpenClaw assumptions. Fallback inheritance,
argv-safe token validation, fresh-build token-skip and automated-test scope
remain open. No result here constitutes runtime acceptance.
