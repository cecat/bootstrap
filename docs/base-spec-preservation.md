# Base-spec preservation mapping — step 5

Baseline: merged PR #8 `aa9d0c7`. This maps prose edits, not runtime acceptance.
The spec remains staged in place; scripts/verifier and owner records unchanged.

## Rules pass

- Rule 1: public/private boundary, block reporting, unlock/iptables/allowlist
  prohibition preserved; root exemption and build/runtime sudo paragraphs unchanged.
- Rule 2: sender restriction preserved; enable-last and Hermes pre-start order
  unchanged, including adapter differences.
- Rule 3: all forbidden unbounded commands retained; timeout/log method retained.
- Rules 4–5: saved installers/SHA256 and exact secret paths/modes unchanged.
- Rules 6–7: exit/output evidence, negative-claim proof, explicit unverified
  status and stop-on-unresolved behavior retained.

Remaining sections require their own old-to-new comparison before completion.
No version/schema question is settled by prose shortening.
