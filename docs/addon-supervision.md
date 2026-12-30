# Shared add-on supervision and doctor evidence

Root AGENTS owns generic Pi supervision. Each add-on keeps its complete
command sequence, standalone deliverable, credential handoffs and human tests.
This reference does not authorize running any command outside the task scope.

## After an authorized add-on

Run doctors for every gateway touched: `hermes doctor` and, when OpenClaw
is involved, `openclaw doctor --lint --all --deep --json`. Copy existing
checks/exclusions from `verify/verify.sh`; add-on verifiers apply their
gateway-specific checks. A prior clean
result says nothing about changed config, interpreter packages or bundled files.

Judge parsed output, not exit status: Hermes exits 1 for absent optional
integrations; OpenClaw can exit 0 with `ok:false`. Use the base suite's
exclusion list, report how many findings were filtered, and do not widen it
just because an add-on introduced a new finding.

Historical coverage evidence: a bare OpenClaw doctor selected 39 of 69 checks
and reported `ok:true, findings:[]` while the full run found 33. Keep the
full documented flags; this is not evidence the current revision passes.

On 2026-11-09 four configuration defects survived a 41-check suite and
surfaced as odd agent behavior before doctors exposed them. Preserve that
incident as the reason for post-add-on, parsed-output evidence.

Live checks differ: Hermes token refresh is not a Calendar API call;
OpenClaw tool registration is not a reachable authorized tool; Signal's
active daemon is not a connected link or a human round-trip. Preserve each
add-on's actual check and distinguish its side effects. Human acceptance
remains human; no new automated checks are introduced by this reference.
