# Streamlining preservation ledger — checkpoint 1

**Deployment-specific review material, not a second build specification.**
Baseline: `ffdeb9858356d0d988f3f87d5a1cff8afc418cd3`; 2026-12-30.
Sole editor: LuoJi. Gandalf consultative; Charlie approves checkpoints.
No runtime checks were run. Entries below identify preservation obligations,
not claims that the running system satisfies them.

## Requirement-to-authority map

| Obligation | Existing authority | Proposed home / treatment | Evidence for this pass |
|---|---|---|---|
| No host mounts; public web permitted; IPv4/IPv6 private-network denial; narrow model route | AGENTS, README sandbox section, base spec Rules, lima/agents.yaml | Brief README summary; detailed requirements remain in spec/VM definition | Compare requirements and existing negative tests; do not run VM tests |
| Finished agents lack sudo; root exemption, admin-secret recovery and legacy adoption preserved | AGENTS rules, base spec Rules, install-config/finish-build scripts, updating | Keep command-adjacent recovery warnings and generic operations | Static source comparison; no reopening runtime |
| Restrict senders before exposure; per-account bindings, outbound identities, no pairing for strangers | Base spec Telegram/More OpenClaw/Hermes; Discord spec and TESTS | Base/add-on contracts plus human messaging acceptance | Preserve ordering and account ownership; human test remains separately authorized |
| Secrets absent from transcripts, argv/logs/tracked local config; SecretRefs, 0600 files | AGENTS, base spec Rules/OpenClaw/Telegram, scripts | Short supervisor rule and exact build contract | Inspect tracked source only; never read local config values |
| Repo/spec is deliverable; distinguish build, resume, update, recovery | AGENTS, bootstrap, pi-session, finish-build, updating | AGENTS workflow; existing updating page | Static entry-point and phase comparison; no installer execution |
| Per-agent model inheritance and deliberate aux model | Base spec Model access/More OpenClaw/Hermes | Retain names of env variables and exact per-agent semantics in spec | Requirement comparison; real completions remain runtime evidence |
| Model-specific context window, route pin, output/time budgets | Base spec OpenClaw/Hermes | Settings contract plus applicable version rationale, not arbitrary-model 1M copying | Preserve exact keys/values; unresolved contradictions listed below |
| Service environment, proxy and loaded identity paths; write-once seeds | Base spec Systemd/Personality; personality doc | Spec retains delivery/guards; personality retains path explanation | Verify staging and alias statically; loaded-context evidence is not retested |
| Negative tests, completion evidence, add-on recovery, human round-trips | Existing verifier, AGENTS, add-on README/spec/TESTS | Keep current evidence distinctions; no new checks or weakened assertions | Static requirements review only, not a green runtime tally |
| Same-uid conventions are not enforced agent isolation | Base spec Personality, README sandbox, personality | Explicit concise isolation limits near architecture/identity guidance | Retain distinction between credentials, conventions and containment |
| Three homes; separate Skill-Share; owner records preserved | repo-boundaries | Authority map and plan; no importing deployment jobs/ground rules into base | File classification, owner approval before moves/deletion |
| Historical names are evidence, real template IDs/dependencies are bleed | repo-boundaries, docs/gotchas.md, addons/discord/LIMITATIONS.md, addons/discord/PLAN.md, addons/discord/DESIGN-REVIEW.md, docs/personality.md | Preserve named evidence; audit templates for functional values | Tracked template/source review, without exposing owner config |
| Do not reach into the VM; fix the spec or script and re-run only when authorized | repo-boundaries, AGENTS | Supervisor workflow; no hand-repaired VM | Static source review only; no runtime authorization in this pass |
| Never commit or print a value from config/; on a leak, rotate rather than redact | repo-boundaries | Secret handling and incident response; rotation needs authorized action, not prose redaction | Read tracked examples only; no local config values inspected |

## Exact contracts to preserve during later prose edits

- `AGENT_MODEL`, per-agent model overrides (blank means inherit), `AGENT_AUX_MODEL`,
  `AGENT_TIMEZONE`, configured roster and distinct Telegram tokens/allowlisted user.
- Provider identities and `/v1` base URL semantics; OpenAI versus Anthropic paths;
  a completion, not health/models output, proves upstream model availability.
- OpenClaw onboarding guard, env SecretRefs, token naming, auth-profile cleanup,
  config permissions, heap recommendation and effective per-agent settings.
- Hermes provider/credential precedence, route-aware context pin; compression
  timeout keys (300/300/600), explicit `extra_body.max_tokens: 32000`, model-specific
  main/aux windows, escaped model IDs and `argo-gateway`/`custom` compatibility.
- Hermes title/approval/vision providers, approval timeout 60, main-model background
  review, nudge interval 2, ended-session pruning 90 days, stale timeouts 90,
  missed-slot policy, unauthorized-DM policy and idle compaction 1800.
- OpenClaw embeddings/Active Memory, model window/output settings, compaction
  aux-model requirement, service proxy and channel-root/account binding semantics.
  Do not resolve schema/version contradictions by removing requirements silently.
- Pi's own `argo` provider remains untouched; installers are downloaded/checksummed,
  not piped into a shell; setup stays an idempotent deliverable subject to known
  current idempotence caveats in todo.
- Write-once personality seeds use resolved vendor paths, content guards and loaded
  context evidence; neither tracked agent identities nor a sync script is introduced.
- Exit-2 private human handoffs; no destructive rebuild/reboot approval implied by
  documentation work; exact model names and failures in final runtime reports.

This is a compact checkpoint inventory. Before each later file rewrite, expand
its old imperatives into an old → new location comparison, including requirements
not enumerated here. No requirement is waived because it is absent from this summary.

## Named template bleed audit — pending

Later static template review covers these tracked files only; listing them is not an audit result:

- `addons/discord/discord.env.example`
- `addons/google-hermes/google.env.example`
- `addons/google-openclaw/openclaw-google.env.example`
- `addons/signal/signal.env.example`
- `addons/skill-share/github.env.example`
- `config/agents.env.example`
- `config/allowlist-bootstrap.conf.example`
- `config/allowlist-runtime.conf.example`

Identify owner-specific functional IDs/values without reading local credentials. Propose any template correction separately; templates remain unchanged at checkpoint 1.

## Delivery and baseline facts checked

- `scripts/pi-session.sh` stages `spec/pi-target-state.md` as Pi's `AGENTS.md`
  on build and when supplying revised instructions. Host docs are not staged
  automatically; preserve in-place spec delivery during the initial prose pass.
- AGENTS Git mode is `100644`; CLAUDE mode is `120000` with target `AGENTS.md`.
- Fresh pull was already current; working tree was clean before the branch.
- Tracked scheduled-work references exist in STATUS, Google/Discord docs and
  `scripts/diag-jobs.sh`. That is not an inventory of installed jobs, and no
  scheduler, other agent tree or local credentials were inspected.

## Open reconciliation questions (not verified defects)

1. Hermes context pin warning expectations conflict within the spec. Resolve from
   supported-version documentation/source before shortening.
2. OpenClaw compaction-model, memory and other version-specific keys require
   reconciliation with the relevant verifier and vendor schema; no live config edits.
3. Verify-mode side effects and idempotence caveats must be described honestly;
   documentation approval does not authorize executing or changing their assertions.
4. Separate Google credential authority from exposed commands and draft/send promises.
5. Distinguish fresh-clone workflow from this owner's tested-tag promotion policy.
6. Classify owner schedules and mixed records before proposing their destination.
   Charlie decides relocation/deletion; no assumed local path or migration.
7. Preserve named Discord design/limitation evidence while correcting current
   instruction conflicts. Current human TESTS are not history to discard.

## Checkpoint acceptance

- Proposed authority map and corrected plan agree with repo-boundaries.
- Owner operational records, runtime logic, templates and verifier assertions unchanged.
- Relative links and Git diff whitespace checked locally.
- Gandalf reviewed `d1a32280` against the baseline, read-only, and returned corrections on 2026-12-30. Corrections incorporated; corrected-head sign-off pending. Reviewer-reported model: `argo:claude-5.5-opus`.
- Charlie's first checkpoint approval: pending.
- Builds, auth, live probes, scheduler operations, production changes, merge: not run.

## Checkpoint 2 — entry-point preservation mapping

Baseline: merged PR #1, `8f67677cd856cb4f81816785b27afc6062b3eda9`.
Charlie authorized continuation; each checkpoint now uses its own PR description
for concise owner review and merge. No runtime tests were run.

| Baseline material | Current authority / retained home | Status |
|---|---|---|
| README clone/intake/prerequisites/roster | README Start here, Prerequisites and choices | Real clone URL; configurable roster; both Skill-Share guides |
| README supervisor sequence/exit-2/resume/diagnosis | AGENTS Orient, Exit-2, Diagnosis; README concise links | Consolidated; human secret entry and stop preserved |
| README sandbox and operational hazards | README Isolation/Recovery; AGENTS Security | No sudo, fixed route, same-uid limits, destructive approvals retained |
| README verifier claims/status and incidents | README Evidence/Support; docs/baseline-evidence.md | Live/SSE/poll side effects stated; dated results not current validation |
| AGENTS named incident narratives and exact earlier rationale | docs/baseline-evidence.md | Selective named/dated evidence retained; selective condensation requires preservation review |
| AGENTS roles/model reporting/doctors/provider/personality rules | AGENTS Roles, Diagnosis, Completion/Security | Exact doctor commands, parsed-output rule and human round-trip retained |
| CLAUDE alias; owner STATUS/ops-split/todo; scripts and verifier | Existing files unchanged | No runtime/config/owner-record edits |

Entry-point drafts await Gandalf's preservation review. The base spec is still
unchanged at this entry-point review commit; its later mapping remains required.

### Initial base-spec prose mapping

- Intro: unspecified details still require vendor documentation; discrepancies
  now explicitly require reporting rather than silently waiving requirements.
- Model access: selected-model rule remains, including inheritance, defaults,
  exact variable table, provider route, base URL, credentials and completion evidence.
- Clock: exact timezone keys and once-per-session stale-clock caution remain;
  redundant explanation shortened without removing named/dated evidence.
- No model/schema setting or runtime check changed in this initial prose pass.

### Additional preservation review findings

Read-only helper completed a whole-spec mapping. Remaining compatibility
questions remain in this supervisor ledger, not Pi's staged contract: Hermes selected-model
overrides, model-specific windows, contradictory warning labels, OpenClaw
compaction schema, strict-model fallback semantics, token-in-argv validation,
Telegram preflight versus Pi's skip behavior, multi-agent seed wording and
shell-versus-service proxy routing. They are not verified defects.

Hermes prose reductions preserve every exact setting, named/dated evidence
and compression/upstream timeout distinction. OpenClaw's stale count header
is corrected without changing any bullet or behavior. The spec remains
self-contained and staging scripts are unchanged.

### Gandalf entry-point review — first corrections

Reviewed `744dfef` against `8f67677`, read-only. Restored no-transcription
handoff, model source/re-application, finish-build no-repeat rule, explicit
rebuild/snapshot prohibition and exact host gateway detection/route mechanics.
Remaining review parts and final-head sign-off pending.

### Gandalf entry-point review — second corrections

Restored explicit gateway/tunnel silence symptom, Lima minimum and Linux
release/QEMU prerequisites, and a short human-operator usage section with
the supervisor stop/VM-repair denial intact. Replaced two full instruction
snapshots with selective `docs/baseline-evidence.md`, retaining dates, named
incidents, historical tallies and immutable baseline source links.
The third review part and final-head sign-off remain pending.

### Final preservation review — 2026-12-30

Gandalf reviewed `a6b6728` and signed off README, AGENTS and selective
evidence; all earlier entry-point findings are fixed. He compared spec
setting names/numbers and reported none dropped. His two required spec
corrections are applied: restore follow-software/report-conflict behavior
and remove supervisor-only questions from Pi's staged file. Further spec
reduction is deferred, as accepted for this checkpoint. No runtime tests run.

## Unresolved compatibility questions

The supervisor must reconcile supported-version evidence before declaring
these contracts validated: Hermes per-agent model override versus the
`AGENT_MODEL` wording below; model-specific windows versus unconditional
1M examples; pin warning / `(config)` / `(pinned)` expectations; OpenClaw
compaction-model schema; strict per-agent models versus default fallbacks;
and token validation without exposing tokens in process arguments.
Preserve the selected-model inheritance contract and actual-runtime evidence.
Do not silently waive a setting, fabricate success or change a checker to agree.

## Checkpoint 3 — add-on pilot

Baseline: PR #2 merge `3d8874d832239c02fc03ddbd111aece69d2297bd`.
Discord recovery checked statically against cmd_on/cmd_off: `on`, not
`build`, reverses the emergency stop; configuration changes still need
the documented installation path. Trailing env comments are prohibited.
Google/Signal guides gain explicit prerequisite, human/agent, acceptance,
recovery and historical-evidence reading paths without changing their
procedures, credentials, APIs or scopes. Both Skill-Share guides distinguish
support installation from adoption of separate deployment ground rules.
No runtime/implementation/verifier/owner-record changes. Review pending.

### Gandalf checkpoint-3 pilot review — first corrections

Reviewed `e58b92c` read-only against `3d8874d`. Recovery wording now
requires install-before-on for rotated tokens, verification afterwards,
explicit per-account stop limits and inventory of removal binding leftovers.
A contradictory env-template comment is isolated in a separate commit for
Charlie's approval; no runtime/template values or implementation change.
The second review part remains pending.

### Gandalf checkpoint-3 pilot review — second corrections

Both Skill-Share introductions now identify the separate repository's root
GROUND-RULES and explicit opt-in. Signal is unbuilt, never-run scaffolding,
not historical runtime evidence. Gandalf found the Google reading paths
accurate. All pilot review parts received; corrected-head and record-proposal
review remain pending. Owner approval still occurs through PR merge.

## Checkpoint 4 — long-guide deduplication

Baseline: verified PR #3 merge `db056269f9a20c8b60a88bafcf255df4bbedb87d`.
Google/Hermes and Signal duplicated Pi-supervision paragraphs are consolidated
with root AGENTS as authority, retaining build duration, quiet-gap semantics,
commands, standalone deliverable paths and precondition refusals. Google/
OpenClaw rationale is shortened while preserving its comparison table and
distinct consent/credential mechanisms. No human consent step, scope, service
environment, credential path, dated incident or removal requirement changed.
Further substantial shortening and independent static acceptance remain.

### Checkpoint-4 guide review

Gandalf signed off `53659f3` against `db05626`, with no must-fix findings.
Two optional reassurances restored: full URL to paste without scp/retyping,
and existing remote sessions unaffected. Independent static acceptance
remains pending; this is not owner merge approval or runtime validation.

### Independent static acceptance — partial reconciliation

Read-only audit reviewed `b76eea1`, not the final head. Reading path is usable
but full reconciliation does not pass. Clear corrections applied: continuous
OpenClaw Google agent handoff, Signal number/roster intake and alongside-
Telegram scope, six-command count, named tunnel diagnostic, and no permanent
refresh-token guarantee. Remaining questions: supervisor/Pi retry limits,
staged doctor flags, snapshot audience/recovery, MCP sending versus credential
authority, domain-fronting diagnosis, Google managed/external paragraph and
OOB rationale, Forms intake, update/personality/Discord TESTS inconsistencies.
These remain open; no runtime or full documentation acceptance claimed.

### Scoped checkpoint-4 sign-off

Gandalf signed off `be0579a`, finding no required change before merge for
this scoped correction pass. Optional Signal hidden-number/UUID caveat added
from the tracked template. Full documentation reconciliation still does not
pass: remaining independent-audit questions above are not waived by this
scoped sign-off. No runtime validation or merge performed.

## Checkpoint 5 — audit reconciliation

Baseline PR #4 merge `e73d7da16e6de0392f08ae8ad7aac63cc5571395`.
Source-backed prose fixes: human-only snapshot/disk-copy reference, no assumed
backup guarantee; Google sending/tool exposure distinguished from shell/
credential containment and unverified draft capability; Forms intake named;
unsubstantiated Google managed/external warning removed; OOB analogy narrowed;
Signal domain-fronting diagnosis conditional on actual policy/evidence; update
pull scoped to approved revision/promotion. Named evidence retained.
Staged retry/doctor conflicts, personality and Discord TESTS treatment remain
for explicit review/proposal; no runtime or implementation change.

### Checkpoint-5 first review corrections

Gandalf reviewed `314385b` against `e73d7da`; recovery, transport-warning
removal, Forms, conditional domain-fronting and promotion wording checked.
Gmail statement now matches install.sh: no is readonly (no draft/send); yes
can draft and send, with human-approval restraint not grant enforcement.
Reviewer-only Google-policy sentence removed. Second review part/proposal
coverage and corrected-head review remain pending.

### Remaining audit clarification

Gandalf distinguishes supervisor/Pi retry layers; AGENTS now states that
separation. Discord TESTS gains example-roster mapping and corrected count,
with all existing rows intact. Installed doctor help supports --deep; isolated
staged-command correction remains proposed, not applied. Protected personality
warning remains an owner-review proposal. Full reconciliation not claimed.

## Checkpoint 6 — isolated contract proposals

Baseline: PR #5 merge `3e59189640d635a59a79915d9d1c121b1046ea9f`.
Separate spec-only commit adds supported --deep to two doctor commands,
without checker changes. Separate protected-personality commit appends only
an owner-decision/destruction warning; named/path evidence untouched.
Updating gains an OpenClaw-specific documented supervisor request, preserving
install method, preview/approval distinction, recovery and version reporting.
No update/doctor/build/runtime operation performed. These narrow edits require
Charlie approving the next PR; full overhaul acceptance remains unclaimed.

### Checkpoint-6 review and evidence limits

Gandalf signed off `885d4cf` against `3e59189` in writing. Optional timeout
safeguard added: check update status rather than start a duplicate update.
The --deep support check used the serving host installation's doctor help,
not the VM; no VM doctor or update was run. Flag availability in the VM
remains runtime evidence to obtain under separate authorization.

## Consolidated contract-review record — 2027-01-02

These replace eight single-topic notes. Source-only reviews and owner merges
establish written contracts, not current runtime acceptance. Original notes
remain individually accessible at the PR #23 merge via the links below.

- **Audit proposals, 2026-12-30:** supervisor retry and Pi stopping budgets are
  distinct; doctor `--deep` was checked with host help only. PRs 6–8 applied
  doctor/personality/update and readonly-versus-draft corrections with isolated
  approved executable wording commits; no assertions changed. Discord TESTS
  roster mapping was settled in PR5.
  [Original audit note](https://github.com/cecat/bootstrap/blob/b13ab2135c2eff0ee5b75bf422d63a6ba1754038/docs/audit-contract-proposals.md).
- **Channel scope, PR20, 2026-12-30:** blank/rejected required tokens stop fresh
  intake; unreachable requests are unchecked, not a pass. Partial/recovery
  scope must be explicit; keep the roster, sender restrictions and human tests.
  [Original channel note](https://github.com/cecat/bootstrap/blob/b13ab2135c2eff0ee5b75bf422d63a6ba1754038/docs/channel-preflight-review.md).
- **Credentials/seeds, PR18, 2026-12-30:** only required central/vendor stores
  and immediately migrated onboarding output are exceptions; adopted/edited
  seeds survive renames. Ambiguity stops that write. No new isolation claim.
  [Original ownership note](https://github.com/cecat/bootstrap/blob/b13ab2135c2eff0ee5b75bf422d63a6ba1754038/docs/ownership-contract-review.md).
- **Fallback/warnings, PR19, 2026-12-30:** explicit agent primaries need their
  own fallback objects; completion is not switch proof. Hermes v0.23.0 warnings
  use local caches/catalog and occur once per model/pin/process; `(pinned)` is
  distinct from dated `(config)` evidence. No general Argo capacity proved.
  [Fallback source](https://docs.openclaw.ai/concepts/model-failover),
  [Hermes source](https://raw.githubusercontent.com/NousResearch/hermes-agent/v0.23.0/agent/context_pin.py),
  [original note](https://github.com/cecat/bootstrap/blob/b13ab2135c2eff0ee5b75bf422d63a6ba1754038/docs/remaining-contracts-review.md).
- **Validation, PR17, 2026-12-30:** builtin printf → curl `-K -` with 20-second
  bound protects argv, not captured diagnostic output. Private Active Memory
  `chat.send` is allowed only for its required test; human channel tests remain
  human. Sanitization remains unapplied, not guaranteed by reporting policy.
  [Original validation note](https://github.com/cecat/bootstrap/blob/b13ab2135c2eff0ee5b75bf422d63a6ba1754038/docs/validation-contract-review.md).
- **Compaction, PR16, 2026-12-30:** legacy supported auxiliary overrides differ
  from current session-model/account behavior. Preserve thinking-exhaustion
  evidence; owner accepted the version split, not a new context engine.
  [Vendor source](https://docs.openclaw.ai/concepts/compaction),
  [original version note](https://github.com/cecat/bootstrap/blob/b13ab2135c2eff0ee5b75bf422d63a6ba1754038/docs/version-contract-review.md).
- **Windows, PRs21–22, 2026-12-31:** dated Opus capacity is not Haiku proof.
  Charlie chose A: block unverified aux-window configuration and report
  history-loss risk; continue unrelated work, no substitution, fallback deferred.
  This does not stop compression or eliminate catalog mismatch. Verifier warming
  and install-config Pi catalog still hardcode 1M; alternate windows are not
  supported end to end. No live probe was run.
  [Original window note](https://github.com/cecat/bootstrap/blob/b13ab2135c2eff0ee5b75bf422d63a6ba1754038/docs/window-applicability-review.md).
- **Step8, PR12, 2026-12-30:** all incident dates/names/examples and three
  restored operative rules remain; no clean-build expiry. Unapplied proposals:
  pi-session lines11–19, finish-build lines10–12, tiny-wrapper commentary.
  Preserve physical help lines3–8, no-VM-shell boundary, allowlist/doc links;
  transcript/capabilities help needs separate scope. PyPI-only rationale and
  generic job-delete advice remain unresolved, not sequencing/deletion authority.
  [Original step8 note](https://github.com/cecat/bootstrap/blob/b13ab2135c2eff0ee5b75bf422d63a6ba1754038/docs/step8-review.md).

Current open work belongs to [final disposition](final-disposition.md).
Written review SHA/outcomes and owner approvals remain in the corresponding PRs;
these condensed entries preserve discoverable decisions, sources and limits.
