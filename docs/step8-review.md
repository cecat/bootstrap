# Step 8 — gotchas and script-comment review

Baseline: PR #11 merge `b8fba2bce3dd85934a5f3f3f297e18fcc9af255e`.
This is a static documentation pass; no runtime operation is performed.

- Gotchas preamble is condensed; every dated incident section remains intact.
  No two-clean-build retirement evidence exists from this pass, so no entry
  is deleted and the existing expiry rule is not relaxed.
- `scripts/pi-session.sh` usage extracts fixed lines 3–8 through sed. Those
  lines and the script remain unchanged. Header trims cannot be applied
  without preserving/examining this exact extracted help.
- Script commentary changes require an isolated proposal, owner approval,
  static help comparison and no functional shell change. None applied here.
- `.gitignore`, owner records, templates, scripts and verifier are unchanged.

Remaining work: classify repeated generic lessons inside gotchas without
removing their named/date evidence, review exact script-comment candidates,
then independent static acceptance and explicit unresolved-contract disposition.
