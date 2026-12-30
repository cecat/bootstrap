# Credential and identity contract reconciliation

Baseline: PR #17 merge `ff436e2`. Source consistency only; no credential,
identity, config or runtime file has been read or changed on a deployment.

The base spec already requires central 0600 env, OpenClaw SecretRefs and
immediate migration/audit, while Hermes explicitly requires its0600 vendor
.env. The rule now names those required exceptions instead of contradicting
them or allowing arbitrary copies. Sender restriction/enable-last remains.

The seed contract already says written-once/agent-owned; docs/personality
says it is never re-applied. The guard now preserves adopted or modified
content even after a name change and permits replacing only an identified
untouched vendor placeholder. Ambiguity stops that write, not the whole build.
No managed identity sync or new filesystem-isolation guarantee is introduced.

These are staged instruction changes for review, not implementation or
runtime tests. Fresh-build token-skip scope, model/window/warning semantics,
fallback inheritance and executable diagnostic sanitization remain open.

The independent source review passed the seed guard and named exceptions;
the secret rule was tightened to an explicit plaintext-writing prohibition
with only the specifically required stores/migrated onboarding output.
No undefined ordinary-config exception remains. Runtime validity is untested.
