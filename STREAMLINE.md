# Bootstrap streamlining plan

**Author/model:** LuoJi — `argo-gateway/argo:gpt-6.1-sol`
**Date:** 2026-12-30
**Execution baseline:** `ffdeb9858356d0d988f3f87d5a1cff8afc418cd3`
**Status:** PRs #1–22 merged; latest verified merge `f5dd961` (2026-12-31). See [current ten-step status](docs/streamlining-status.md). Documentation delivery is not full semantic or runtime acceptance.
**Authority:** Deployment-specific planning record, not instructions for a cloner. LuoJi is the sole repository editor until further notice; Gandalf is consultative. Tiger, Cheetah and Puma observe and may offer insights, but do not perform repository work.

## Boundary correction before execution

Read [repo-boundaries](docs/repo-boundaries.md) before applying the older review recommendations. Keep bootstrap's generic machinery, the separate deployment-specific Skill-Share repo, and ignored owner files in three distinct homes. Do not import the owner's jobs or ground rules into the base build.

Classification and labelling precede any relocation or deletion of deployment records. Preserve STATUS, ops-split, mixed todo and the root planning/review records in place until Charlie decides their treatment. Specific names in dated evidence and explanatory code comments are not functional dependencies and must not be anonymized. Gotchas retire under their own rule, not a blanket history-removal target.

Scheduled-work references need the same distinction: reusable scheduler/integration requirements may remain product guidance; the owner's job definitions, schedules, delivery destinations and run history are deployment state. Do not inspect or modify live schedulers to do this documentation pass. The tracked references do not establish where every real job lives.

The first checkpoint is [the authority map](docs/README.md) and [the preservation ledger](docs/streamline-ledger.md). Both classify existing material; neither authorizes moving owner files.

## Objective and scope

Make the supported experience obvious: clone the repository, open a coding agent, ask it to build the environment, choose a roster/models/integrations, supply secrets privately and complete human-only account/consent steps, then verify working agents and collaboration. Remove repeated generic explanations and clearly superseded instructions while preserving current requirements, security boundaries, operational recovery, specific dated evidence, and the owner's operational records.

This plan synthesizes all three independent reviews. They agree that the underlying architecture should stay; the main problem is mixing current instructions, incident history, and one owner's deployment. This is not a proposal for a new installer framework or a replacement agent platform. Sources: https://github.com/cecat/bootstrap/blob/fe282b3/REVIEW-LuoJi.md https://github.com/cecat/bootstrap/blob/fe282b3/REVIEW-cheetah.md https://github.com/cecat/bootstrap/blob/fe282b3/REVIEW-Tiger.md

**Authorization boundary:** Approval to execute the documentation overhaul does not authorize builds, installs, authentication, live model probes, gateway restarts, VM deletion, or production configuration changes. Runtime validation is a separate, explicitly approved stage with the human present. Work on a branch and submit a PR; do not force-push or land the overhaul without the owner's approval. Creating this plan is not execution approval.

## Decisions resolving differences between the reviews

- Use existing operation pages rather than create parallel `operations.md` and `updating.md` runbooks. Add only a compact document map and architecture/decision reference where they remove duplication.
- Git history can retain superseded generic instructions, but it is not a substitute for the owner's live operational records or specific diagnostic evidence. Classify before proposing retirement; do not create an archive merely to claim reduced size.
- Keep current human acceptance tests in the active tree. Generalize Discord TESTS to the configured roster; do not archive it merely because it is long.
- Keep `spec/pi-target-state.md` as the staged, usable build contract. Initially shorten in place. A host-only link is not a substitute for requirements Pi needs inside the VM.
- Use a small requirement-to-evidence ledger and manual review first, not a new semantic-lint framework. Some requirements appropriately have manual or explicitly unverified evidence.
- Check repository facts rather than pick a reviewer by confidence: at the execution baseline AGENTS is a regular tracked file (100644), and CLAUDE is a tracked symlink (120000) to AGENTS.md. Preserve that existing alias; the earlier plan's regular-file claim is stale.
- Retire gotchas under the existing header's rule, retaining specific names and dated support evidence. Propose any change to that rule for owner review rather than silently substituting a new deletion policy.
- Add no verification checks in this pass. Do not weaken a reader below the consuming component's semantics or use jq `//` for boolean presence; use `has()`.

## Invariants: carry these through every pass

1. No host filesystem mounts; preserve public-web access and IPv4/IPv6 private-network denial, with only documented model routes.
2. Finished agents have no sudo; preserve the host admin-secret recovery path and legacy adoption semantics.
3. Restrict senders before exposing a gateway/channel. Preserve explicit account/agent bindings and outbound identity checks.
4. No secrets in transcripts, argv, tracked config, or logs. Preserve SecretRefs, credential permissions, and human-only secret entry.
5. The repository/specification is the reusable deliverable, not a hand-repaired VM. Distinguish fresh setup, resume, update, and emergency recovery.
6. Preserve model selection/inheritance, model-specific context windows, required timeout/output-budget settings, service environment, write-once identity seeds, and loaded-context checks.
7. Preserve negative boundary tests, real completion evidence, add-on recovery, and human message round-trips. Config/readiness is not end-to-end success.
8. Do not imply same-uid agents are isolated from one another. Preserve the difference between conventions, credential identity, and enforced containment.

## Owner approval workflow

Each checkpoint uses a separate PR against main. Its description contains a 100–150-word approval summary and at most 3–4 key changes of 30–50 words each. Gandalf reviews; Charlie reads and merges. Start the next checkpoint from verified updated main after owner authorization. Never infer merge authorization from a peer review.

## Execution sequence

For each step: inspect current state, make the smallest coherent change, compare it to the invariant/requirement ledger, run the applicable static checks, and create a focused commit. If authoritative behavior is uncertain, record the exact open question and stop that change rather than inventing a current fact.

### 1. Establish the baseline and preservation ledger

**Actions:** Fetch current remote state; check for local work; create an overhaul branch from the current main without overwriting another agent's files. Record the starting revision. Inventory tracked documents, script entry points, spec-staging paths, and tests. Read the three reviews against the current files; cited line numbers may have moved.

Create a compact PR companion ledger: old requirement/location → new authoritative location → automatic/manual evidence → status. Cover all eight invariants, configuration keys/values, supported roster, human handoffs, and each add-on's setup/removal contract. Use this as working review material, not a second permanent specification. Do not read local credentials or operate a VM.

**Gate:** Every safety-critical and fresh-build requirement has a proposed home; no files modified except planning/review material. **Commit:** planning ledger if it needs to travel with the PR.

### 2. Reconcile contradictory contracts before rewriting

Inspect and resolve the following; use installed-version documentation/schema or source when needed, not stale deployment reports:

- Discord env template: trailing-label recommendation versus systemd prohibition; labels belong on separate lines.
- Discord `off` recovery: document the actual `on` operation separately from `build`.
- Hermes context pin: contradictory expected-warning assertions; retain effective-runtime evidence.
- OpenClaw compaction-model key: spec requirement versus verifier's retired-key/schema treatment.
- Google/OpenClaw sending disabled: spec/verifier draft promises versus readonly Gmail authorization in the installer.
- Google/Hermes Drive table: distinguish exposed commands from deletion authority held by the credential.
- Config tracking: allow documented templates/README, never local config/secrets.
- Permission prose: distinguish intended policy from approval matcher enforcement; resolve personality guidance versus AGENTS.
- Production updates: tested revision/tag promotion versus unqualified `git pull`.
- Verification promises: `--idempotence` runs setup; plain mode includes an SSE request outside `DO_MODELS`; polling may interfere with a live poll; summaries must describe actual side effects.
- Missing referenced files: macOS `check-frozen.sh` and original-brief `spark-handoff.md`.

**Gate:** Correct the documentation now where behavior is established. Any edit to `scripts/` or `verify/`, including comments, wording or help, requires Charlie's explicit checkpoint approval and its own commit; do not change assertions, gates, or expected results to make prose agree. Unresolved runtime/schema questions remain visibly unresolved. **Commit:** contract/documentation corrections.

### 3. Define a small document authority map

Use a short `docs/README.md` index (or equivalently compact README section): audience, authoritative subject, and whether content is current requirements, compatibility, operations, support status, or evidence.

Target homes:

- README: human cloner path, prerequisites, supported configuration, optional profiles.
- AGENTS: supervisor workflow/state machine, approvals, handoffs, evidence/failure protocol.
- Base/add-on specs: requirements delivered to Pi.
- `docs/architecture.md`: brief consequential choices and actual isolation limits.
- Existing updating, platform/personality/snapshot pages: reusable operations, distinguishing deployment examples from product instructions.
- `docs/ops-split.md`, STATUS and mixed todo: preserve existing owner records in place and label their authority. Propose reusable extracts separately; do not overwrite the owner's live runbooks.
- gotchas: concise applicable troubleshooting.

**Gate:** One owner per subject. Necessary warnings stay at dangerous commands; repeated incident explanations do not. **Commit:** authority map and short architecture reference.

### 4. Rewrite README and AGENTS together

README should show the real clone URL; the exact build request; Argo/host gateway requirements (Claude Code or Codex access alone is insufficient); supported platforms with honest last-tested scope; one Hermes plus configurable OpenClaw agents; names/models/timezone/resources; private token entry; human account/consent/messaging tasks; expected completion evidence; optional Discord and Skill-Share collaboration profile. Include both Skill-Share add-ons.

AGENTS should show roles, no-VM/bootstrap/runtime transitions, next command per state, exit-2 handoff, resumability, destructive-operation approval, bounded diagnosis/retry, and final report criteria. Move applicable specific incident evidence out of the mandatory build reading path only with a clear retained home; do not anonymize it or overwrite owner records. Retain short operative lessons and distinguish local terminal limitations from clone requirements. Aim for roughly 100–150 README lines and 120–160 AGENTS lines, as guides rather than pass/fail quotas.

AGENTS.md is the canonical source. CLAUDE.md is already a tracked symlink to AGENTS.md; leave it unchanged in this pass.

**Gate:** A reader can identify prerequisites, human tasks, next commands, and success without opening historical reports. **Commit:** entry-point rewrite.

### 5. Shorten the base Pi specification without dropping its delivery contract

Edit `spec/pi-target-state.md` in place. Convert each section to requirement → short non-obvious reason → verification. Preserve exact necessary settings and values. Condense repeated explanation, retaining exact settings and applicable named/dated evidence. If detailed experiments need a separate home, propose it without destroying the evidence or leaving Pi without the required contract.

Separate fresh-build requirements from older-installation migrations; use existing updating/troubleshooting pages for host-supervisor repairs. Put only relevant version-specific compatibility in a compact reference. If Pi must consume that reference, verify staging in `scripts/install-config.sh`/`scripts/pi-session.sh` and include it deliberately; do not assume it can fetch a host page. Do not change staging behavior during the initial prose pass.

**Gate:** Compare every old imperative/configuration requirement to the ledger. Verify model-specific window selection, compression settings, service environments, secret resolution, identity paths, and channel ownership survive. **Commit:** base spec cleanup.

### 6. Classify deployment records and propose their treatment

Preserve STATUS, ops-split, mixed todo, root coordination/review/streamlining records and their specific evidence in place. Use the authority map to distinguish the owner's operational state from clone instructions. Prepare a proposal for headers, naming or directory conventions, with each proposed reusable extract and each owner record identified.

A compact generic support/test summary may be proposed separately; historical results must identify their date/revision and must not imply validation of the cleaned revision. Do not rewrite the owner's STATUS into that summary or delete completed operational history by default.

Inventory historical instruction conflicts and their current replacement before proposing retirement. Preserve named incident evidence; apply gotchas' existing expiry rule. Do not move, anonymize or delete live runbooks without Charlie deciding their destination/treatment. No local backup, credential or scheduler inspection is part of this work.

**Gate:** Charlie reviews the classification and any proposed record treatment before relocation or deletion. **Commit:** approved labels/extracts only; preserve owner records.

### 7. Normalize Discord first, then the other add-ons

Pilot a consistent structure on Discord: maturity/prerequisites → choices → human tasks → agent command sequence → acceptance/recovery → concise limitations. Retain spec and current human TESTS. Generalize names/counts in current human TESTS to configured agents, preserve bot-user versus role-mention warning, typed-name wake differences, sender allowlists, binding identity, loop guards, `off`/`on`, and Telegram regression tests.

LIMITATIONS.md keeps its specific names and incidents; restructure only by proposal for Charlie's review. Distinguish PLAN/DESIGN-REVIEW's dated rollout and reviewer evidence from current instructions. Preserve specific historical names and evidence; propose any replacement or retirement rather than overwrite them wholesale. Keep Discord versus Slack, threads versus channel-admin scaffolding, ambient-turn cost, and peer requests without authority escalation. Do not decide previously unapproved policy changes under cover of editing.

Then apply the heading pattern to Google-Hermes/OpenClaw and Signal. Share only truly common Cloud Console guidance, with distinct APIs/scopes and consent paths. Preserve credential placement, seven-day testing-token warning, runtime environment, upgrade/remove limitations. Signal remains explicitly experimental/unverified; keep its identity/number choices and validation checklist, not confident claims of completed setup. Keep both Skill-Share guides discoverable and explain that skill loading does not automatically adopt root-level ground rules.

**Gate:** Each supported add-on has complete human and agent paths, acceptance, undo, and honest maturity. No new generic router or merged credential flow. **Commits:** Discord, Google, Signal/Skill-Share separately.

### 8. Trim gotchas and script commentary

Gotchas retain symptom, applicable version/condition, diagnostic, safe remedy and specific dated evidence under the existing retirement rule. Condense duplicated generic lessons; do not blanket-delete forensic timelines or anonymize named incidents.

Leave `.gitignore` unchanged: it enforces the three-homes boundary. Any proposed change needs separate owner review. Propose trims only for genuinely duplicated or obsolete generic script commentary; do not apply any `scripts/` or `verify/` edit, including comment- or help-only edits, without Charlie's explicit checkpoint approval and a separate commit. Preserve specific dated incidents and named examples that explain mechanisms; they are evidence, not deployment bleed. Preserve stdin secret transport, legacy secret adoption, environment parsing, root exemption, and portability caveats. Check fixed-line `sed` help extraction before changing headers; compare resulting help text statically, without executing installers or VM scripts. Keep the tiny add-on wrappers.

**Gate:** No functional shell changes in a comment-only commit; help text remains accurate. **Commit:** troubleshooting/comment cleanup, with help corrections isolated where necessary.

### 9. Perform independent static acceptance and open the PR

Run diff/whitespace checks; check links and file existence, relative links, Git alias representation, stale status statements and broken references (agent names in dated evidence and code comments are not stale under repo-boundaries), source references, and spec delivery. For shell edits use syntax checking, not execution. Compare the old and new requirement ledger with an independent reviewer. Do not add tests that merely certify the new wording.

Ask a fresh reviewing agent: “Using only README and its current links, identify prerequisites, intake questions, human tasks, build/resume/update commands, dangerous operations, optional collaboration setup, and completion evidence. Do not build.” Record unresolved ambiguity, not hypothetical build success.

Report mandatory-reading reduction separately from overall repository size; preserve requirements even if a page exceeds an editorial target. PR summary lists proposed and Charlie-approved retirements, moved authority, substantive contract corrections, untouched runtime logic, open questions, and what was not tested. **Gate:** independent coverage review passes and owner reviews the diff before merge.

### 10. Optional implementation follow-ups and runtime acceptance

Do not mix these into the documentation pass: focused idempotence result extraction instead of two full-suite invocations; correcting mode side effects; narrowly shared verifier helpers; test-session isolation. Propose each with a behavioral-equivalence plan. Do not weaken checks or manufacture green results.

Only with separate owner approval, validate on an isolated non-production fixture with unique bots/config. The human creates accounts/consents and performs message tests; the executing agent runs authorized commands. Exercise build, locking, model completion, applicable add-ons, human collaboration, and recovery. Reboot/idempotence and any destructive action require explicit scope. Do not treat production as a convenient test fixture. A separately approved macOS test is needed for current macOS confirmation.

**Final gate:** report tested revision, platforms, actual checks/failures/skips, manual outcomes, and untested cases. Promotion/merge follows the owner's release decision—not an inference from smaller documentation.

## Execution strategy recommendation

Use a **fresh-eyes model as lead editor**, with Charlie reviewing checkpoints and another model independently auditing requirement preservation. LuoJi can lead the authorized documentation overhaul because this review already identified the authority conflicts and has no reason to preserve the original prose. Keep one editing lead; multiple simultaneous rewrites of the same docs would create another layer of reconciliation.

Claude Code is an execution interface, not synonymous with Claude Opus. Charlie can use an interactive coding-agent interface while selecting a different model where supported. There is no evidence here that Opus is intrinsically incapable of concise work: iterative incident-driven instructions, accumulating handoffs, and absence of a deletion/authority pass likely contributed. A fresh model alone does not solve that process problem.

The original builder is useful as a **bounded consultant**: ask why an exact setting, compatibility exception, or admin-secret branch is necessary; demand source/version/evidence; let the lead decide its concise home. Do not make the original builder sole author and sole verifier. Conversely, do not let a fresh editor remove unfamiliar details merely because it did not discover them.

Recommended checkpoints with Charlie: (1) authority map and ledger; (2) README/AGENTS/base-spec diff; (3) normalized add-ons and proposed record treatment; (4) independent static acceptance and PR. Runtime tests come afterward under separate approval. The best strategy is fresh editorial ownership plus evidence-preserving review, not a contest between model brands.
