# Bootstrap repository streamlining review — LuoJi

**Model:** `argo-gateway/argo:gpt-6.1-sol` (current session runtime identity)
**Review date:** 2026-12-30
**Reviewed baseline:** `165c212add6c3124dcf0962a8e8c6a57686710af`

## Summary

The core design is understandable: a supervising coding agent prepares an isolated Lima VM, Pi builds the agent environment from specifications, scripts verify and lock it, and the human supplies accounts, credentials, consent, and end-to-end chat tests. The main bloat is not the choice of these components. It is the interleaving of current contracts with old experiments, deployment-specific handoffs, repeated admonitions, and corrections that leave the superseded assertion in place. Shortening alone would leave contradictory instructions. Reconcile authority first, then remove history from the normal reading path. Sources: https://github.com/cecat/bootstrap/blob/165c212/README.md https://github.com/cecat/bootstrap/blob/165c212/AGENTS.md

This was a static review: tracked-file inventory, detailed reading of onboarding, supervision, target-state configuration, operations, and representative add-on implementation/verification sections. I did not execute bootstrap, installers, authentication, VM commands, or verification scripts; I did not validate live vendor capabilities. Counts exclude other reviewers' files: 35 Markdown files contain 9,843 lines and approximately 78,939 whitespace-delimited words; 35 shell files contain 10,215 lines. Those are scale measurements, not proof that every line is unnecessary. Only this review is my proposed repository addition.

## Priority 1 — make the clone-and-build path unambiguous

### 1. Give README and AGENTS distinct jobs

**Files:** `README.md:116–215`, `AGENTS.md:1–391`, `CLAUDE.md`.

README says the agent brief is not repeated there, then repeats the configuration handoff, supervision, retry policy, sandbox rules, and final report requirements. AGENTS mixes the executable workflow with lengthy narratives about earlier supervisors. Keep README to purpose, prerequisites, the single build request, required human actions, supported configurations, optional add-ons, and links. Keep AGENTS to the supervisor's sequence, state transitions, approval boundaries, and completion criteria. Reduce AGENTS to roughly 120–160 lines as an editorial target, not a quota. Replace its stories with short operative rules. Sources: https://github.com/cecat/bootstrap/blob/165c212/README.md#building-it--for-the-coding-agent https://github.com/cecat/bootstrap/blob/165c212/AGENTS.md

For example, replace the long “An empty result is a broken tool until proven otherwise” account of 74 searches with: “After two unexpectedly empty tool results, check tool health and report the uncertainty before relying on the result.” Replace the failed-theory anecdotes with: “Read the installed version's documentation before diagnosing; report observations separately from hypotheses.” Preserve evidence if useful in a troubleshooting entry, not in every agent's initial prompt. Also correct AGENTS' statement that CLAUDE is a symlink: both are tracked regular files at this baseline, with identical content. Use an actual alias or a short cross-reference with a deliberate cross-tool loading policy; avoid maintaining two full copies. Sources: https://github.com/cecat/bootstrap/blob/165c212/AGENTS.md#an-empty-result-is-a-broken-tool-until-proven-otherwise https://github.com/cecat/bootstrap/blob/165c212/CLAUDE.md

### 2. Replace stale status chains with one current support summary

**Files:** `README.md:339–383`, `STATUS.md`, `todo.md:9–100`, `docs/ops-split.md`.

README redirects current truth to todo section 0; STATUS explicitly says that section is stale and superseded. README retains November counts and models while STATUS describes a December five-agent deployment. Replace README's historical Status with a short support matrix: base build, platforms last tested, add-on maturity, and known unverified paths. Remove todo section 0 and resolved struck-through items; keep actionable open items only. Keep deployment status separate from portable project support. Sources: https://github.com/cecat/bootstrap/blob/165c212/README.md#status https://github.com/cecat/bootstrap/blob/165c212/STATUS.md https://github.com/cecat/bootstrap/blob/165c212/todo.md

STATUS currently includes the owner's checkouts, agent roster, backup locations, tag-by-tag rollout, and “earned the hard way” process notes. Move machine-specific runbooks to local deployment documentation rather than requiring every clone to understand them. Retain a concise public limitation/test summary, not the owner's entire operational handoff. Do not delete or relocate actual credentials or backups as part of this documentation cleanup. Sources: https://github.com/cecat/bootstrap/blob/165c212/STATUS.md https://github.com/cecat/bootstrap/blob/165c212/docs/ops-split.md

### 3. Describe the supported roster instead of assuming “two agents” everywhere

**Files:** README introduction and add-on table; `config/agents.env.example`; `spec/pi-target-state.md` Model access and More OpenClaw agents; `addons/discord/PLAN.md`; `addons/discord/TESTS.md`.

State plainly that the base default is one Hermes agent plus one OpenClaw agent, with additional OpenClaw agents supported through named configuration slots. Add a short intake checklist: roster, per-agent model or default, timezone, VM resources, Telegram identities, optional collaboration/sharing integrations. Discord PLAN addresses Charlie and five named production bots; TESTS assumes three particular dev bots. Replace those names with roster-derived roles and repeat tests for each configured agent. A new user should not have to translate a historical production deployment into the supported configuration model. Sources: https://github.com/cecat/bootstrap/blob/165c212/config/agents.env.example https://github.com/cecat/bootstrap/blob/165c212/spec/pi-target-state.md https://github.com/cecat/bootstrap/blob/165c212/addons/discord/PLAN.md https://github.com/cecat/bootstrap/blob/165c212/addons/discord/TESTS.md

### 4. Resolve contradictory advice before cutting prose

These are specific candidates for reconciliation, not live-tested defects:

- `addons/discord/discord.env.example:67–69` recommends trailing agent-name comments; `:110–115` forbids them because systemd retains the comment. Delete the recommendation and show labels on separate lines. This is a small contradiction with potentially total channel failure, not a reason for another long retrospective.
- Discord README says re-running `build` restores the kill-switch state; install.sh's interface explicitly names `on` as the undo operation, “NOT `build`.” Document `off`/`on` as the supported pair and distinguish rebuild from resume.
- Target-state spec says both “Expect one warning on every start” and “expect no warning” for the Hermes context pin (`:422–450`). State the expected behavior for the supported version, with a short compatibility note if necessary.
- Google-Hermes's capability table lists Drive search/read, but the adjacent scope warning says the agent can delete Drive files. Distinguish exposed CLI commands from authority conferred by the credential.
- AGENTS says “Never commit anything from config/”; the repository intentionally tracks templates and config/README. Say “Never commit local config or credentials; only documented examples and README are tracked.”
- verify.sh's header says nothing mutates except `--reboot`, although `--idempotence` re-runs setup.sh. Identify both mutation-bearing flags explicitly.
- docs/updating recommends `git pull` in the live checkout, while ops-split requires production to remain on tested tags. Provide one promotion/update policy.
- docs/personality says general VM shell access is denied; AGENTS says it is approval-gated. Align the prose with the intended permission policy, without asserting that an untested tool matcher enforces it.

Sources: https://github.com/cecat/bootstrap/blob/165c212/addons/discord/discord.env.example https://github.com/cecat/bootstrap/blob/165c212/addons/discord/README.md https://github.com/cecat/bootstrap/blob/165c212/addons/discord/install.sh https://github.com/cecat/bootstrap/blob/165c212/spec/pi-target-state.md https://github.com/cecat/bootstrap/blob/165c212/addons/google-hermes/README.md https://github.com/cecat/bootstrap/blob/165c212/verify/verify.sh https://github.com/cecat/bootstrap/blob/165c212/docs/updating.md https://github.com/cecat/bootstrap/blob/165c212/docs/personality.md

## Priority 2 — remove historical narration from executable guidance

### 5. Turn the 928-line target-state prompt into requirements plus compatibility notes

**File:** `spec/pi-target-state.md`, especially Model access, Hermes context/compression, memory, identity, and Telegram sections.

Keep the exact settings, guards, secret references, service behavior, and acceptance checks Pi needs. Move request timings, failed theories, raw experiment transcripts, repeated rediscoveries, and statements about what earlier versions of the document wrongly claimed into a version-scoped compatibility reference. The approximately 190-line context/compression discussion around lines 398–587 should become a settings table and concise constraints: declare model-specific context windows; reapply pins when routes/models change; allow compression enough time for a buffering gateway; explicitly set the summary output budget; verify effective runtime behavior. Do not copy a Claude-specific 1M window to arbitrary models. Sources: https://github.com/cecat/bootstrap/blob/165c212/spec/pi-target-state.md

Example replacement for the output-cap history: “Set `auxiliary.compression.extra_body.max_tokens: 32000` for this gateway profile: omitted limits receive a 4096-token proxy default, which may be consumed by reasoning before a summary is returned. Verify one representative compression completes without fallback.” Keep a version/date and evidence link with the compatibility entry. The 522-message trial and former mistaken 8000-token inference belong in evidence, not in every build prompt. Sources: https://github.com/cecat/bootstrap/blob/165c212/spec/pi-target-state.md#hermes

### 6. Collapse each add-on's design history into a short decision record

**Files:** Discord PLAN/DESIGN-REVIEW/LIMITATIONS; Google-OpenClaw PLAN; Signal PLAN.

Discord alone has roughly 1,337 Markdown lines across its README, spec, plan, design review, limitations, and human tests. PLAN still twice says nothing has been built, while STATUS says rollout is complete. Remove the old installation-session instructions and reviewer-by-reviewer debate from the active design. Keep one setup guide, one target spec, one short limitations section, and one acceptance checklist. Preserve a small decision record for consequential choices: Discord over Slack, mention-gated versus ambient costs, threads instead of channel administration, peer requests without authority escalation. Sources: https://github.com/cecat/bootstrap/blob/165c212/addons/discord/PLAN.md https://github.com/cecat/bootstrap/blob/165c212/addons/discord/DESIGN-REVIEW.md https://github.com/cecat/bootstrap/blob/165c212/addons/discord/LIMITATIONS.md

Suggested strategic rationale: “Use Discord for private multi-agent collaboration. Sender allowlists and explicit account bindings permit peer handoffs; threads contain tasks. New channels are mention-gated to control inference cost. Slack was considered, but migration effort did not justify exchanging known limitations for another platform's.” Keep the practical warning about native bot mentions versus same-named roles, but not several pages reconstructing the history of Discord's lookup design. Sources: https://github.com/cecat/bootstrap/blob/165c212/STATUS.md#5-decisions-made-today-so-they-are-not-relitigated https://github.com/cecat/bootstrap/blob/165c212/addons/discord/LIMITATIONS.md

### 7. Separate human setup steps from troubleshooting and design explanation

**Files:** Google-Hermes README (505 lines), Google-OpenClaw README (460), Signal README (434).

Keep precise human-only actions: correct APIs, OAuth client type, credential destination, consent round-trip, token lifetime, required accounts/numbers, and final bot test. Use a consistent heading sequence: prerequisites, human actions, agent commands, verification, removal, limitations. Consolidate genuinely shared Google Cloud Console guidance into one page with a per-add-on API/scope table; keep distinct consent mechanisms separate. The two Google implementations need not be merged just because their documentation overlaps. Move prior MCP migration comparisons and host experiment inventories out of setup steps. Sources: https://github.com/cecat/bootstrap/blob/165c212/addons/google-hermes/README.md https://github.com/cecat/bootstrap/blob/165c212/addons/google-openclaw/README.md

Signal is explicitly unbuilt yet offers a full confident installation narrative and 638-line PLAN. Keep it clearly experimental with known prerequisites and unresolved acceptance criteria, or move it out of the supported add-on path. Do not remove the useful choice between Note to Self and a dedicated identity; compress the packaging investigation to required architecture/JRE/package provenance and its verification status. Sources: https://github.com/cecat/bootstrap/blob/165c212/addons/signal/README.md https://github.com/cecat/bootstrap/blob/165c212/addons/signal/PLAN.md

### 8. Rewrite gotchas as symptom → cause → action → applicability

**File:** `docs/gotchas.md` (644 lines).

The file has a deletion policy but is itself full of stories about the policy's previous failure. Give each retained entry four short fields, plus a tested version/date when relevant. For inline env comments: symptom “Discord gateway 4004”; cause “systemd retains inline comments”; action “put labels on separate lines”; applicability “files consumed as EnvironmentFile.” Remove the account of how the checker was made forgiving, except for a one-sentence invariant where the parser is implemented. Retain the escaped-regex example and behavioral check because they are directly actionable. Sources: https://github.com/cecat/bootstrap/blob/165c212/docs/gotchas.md

### 9. Remove historical reports from the default reading path

**Files:** `MACOS-RESULT.md` (481 lines), `MACOS-TEST.md` (193), `docs/config-audit-2026-11-09.md`, `docs/original-brief.md`, historical todo sections.

Summarize platform support and still-open portability gaps in the support matrix. Keep a current macOS test checklist, but remove references to nonexistent `scripts/check-frozen.sh` and stale fixed line numbers. Move historical evidence under a clearly optional history area if it must travel in Git; otherwise rely on Git history. Original-brief's old Tailscale/fallback/channel assumptions should not look like alternative current requirements. A report that mattered once does not need to be mandatory context for every future build. Sources: https://github.com/cecat/bootstrap/blob/165c212/MACOS-TEST.md https://github.com/cecat/bootstrap/blob/165c212/MACOS-RESULT.md https://github.com/cecat/bootstrap/blob/165c212/docs/original-brief.md

## Priority 3 — simplify maintenance without weakening evidence

### 10. Trim comments to invariants and non-obvious mechanisms

**Files:** `bootstrap.sh`, `scripts/finish-build.sh`, `scripts/lib-vm.sh`, `verify/verify.sh`, add-on install/verify scripts, `.gitignore`.

Keep why root is exempt from uid confinement, why allowlists precede gateway start, why consumer/parser semantics must match, why credentials are not passed in argv, and why the admin secret cannot be casually regenerated. Remove dates, blame, full incident narratives, and repeated “a repaired VM looks like success” explanations from individual helpers. For example, verify.sh's logind/XDG history can become “Set XDG_RUNTIME_DIR explicitly so user-unit probes do not depend on login-session registration.” .gitignore needs descriptions of artifact classes, not a debate about earlier ignore-policy mistakes. Sources: https://github.com/cecat/bootstrap/blob/165c212/scripts/lib-vm.sh https://github.com/cecat/bootstrap/blob/165c212/scripts/finish-build.sh https://github.com/cecat/bootstrap/blob/165c212/verify/verify.sh https://github.com/cecat/bootstrap/blob/165c212/.gitignore

### 11. Consolidate small shared helpers, not the whole add-on architecture

Add-on verifiers repeat result counters, formatting, private-config checks, instance resolution wrappers, doctor handling, and env readers. Extract only stable common pieces into small shell libraries, following the existing lib-vm precedent. Keep parser variants explicit where consumers differ; a single permissive parser would recreate the inline-comment problem. Prefer Bash's existing mechanisms and current vendor tools over a new framework or orchestration service. The seven/eight-line scripts/addon wrappers are useful stable entry points, not a compelling bloat target. Sources: https://github.com/cecat/bootstrap/blob/165c212/addons/google-hermes/verify.sh https://github.com/cecat/bootstrap/blob/165c212/addons/google-openclaw/verify.sh https://github.com/cecat/bootstrap/blob/165c212/addons/signal/verify.sh https://github.com/cecat/bootstrap/blob/165c212/scripts/lib-vm.sh

Do not delete checks simply because they are long or have not recently fired. Negative egress, inbound allowlists, secret-resolution, bot/account routing, and real completion checks protect consequential boundaries. Reduce duplicated mechanics and repetitive commentary first. A later verifier refactor needs equivalence evidence against the same roster and phase; fluctuating aggregate counts alone are not enough. This review does not change any verifier. Sources: https://github.com/cecat/bootstrap/blob/165c212/verify/verify.sh https://github.com/cecat/bootstrap/blob/165c212/addons/discord/verify.sh

### 12. Keep the collaboration goal visible without making every add-on mandatory

README's base gives two Telegram bots; useful peer collaboration and shared skills arrive through optional Discord and Skill-Share. Add a short “collaboration profile” linking those integrations and their human prerequisites. Clarify that loading skills does not automatically load root-level GROUND-RULES.md: the current procedure requires telling each agent to read and adopt the rules. This is a setup obligation relevant to the repository's purpose, not incidental provenance. Keep the distinction between shared uid conventions and actual isolation prominent. Sources: https://github.com/cecat/bootstrap/blob/165c212/README.md#add-ons https://github.com/cecat/bootstrap/blob/165c212/addons/skill-share/README.md https://github.com/cecat/bootstrap/blob/165c212/addons/skill-share-openclaw/README.md https://github.com/cecat/bootstrap/blob/165c212/docs/personality.md

## Proposed cleanup order and acceptance criteria

1. Reconcile the contradictions above; establish one current authority for each subject.
2. Rewrite README and AGENTS around the clone-and-build experience; generalize the roster and human handoffs.
3. Convert target-state configuration into concise requirements; quarantine version-specific evidence.
4. Consolidate add-on setup, limitations, and consequential decision records; trim gotchas and resolved todo items.
5. Only then consider shared helper refactors, with unchanged behavior and independently verified coverage.

A successful documentation cleanup lets a fresh coding agent identify the supported platform/provider, required inputs, human-only steps, build/resume/update distinctions, destructive operations, optional collaboration profile, and exact completion evidence without reading old deployment reports. It retains necessary security warnings and strategic rationale, but no longer requires the reader to reconstruct a sequence of failed experiments to discover the current instruction. No implementation rewrite is required to achieve most of that improvement.
