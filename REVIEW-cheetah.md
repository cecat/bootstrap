# Bootstrap cleanup review — Cheetah

**Model:** `argo:gpt-6-astra` (runtime: `argo-gateway/argo:gpt-6-astra`)
**Review date:** 2026-12-30
**Reviewed commit:** `730f43349a716140f892f0c3d8d36bd3b4b86ea7`

## Conclusion

The repository has a coherent underlying design. The main bloat is **the accumulation of deployment history in documents that also give current instructions**. A newcomer—and their coding agent—must distinguish rules, obsolete diagnoses, corrections, personal operating notes, and future plans before doing a straightforward build.

Keep the existing architecture and safety properties. First simplify the reading path and reconcile contradictory instructions; do not replace this with another framework or remove checks merely to reduce line count.

The intended experience should be explicit: clone; ask a coding agent to build; choose agent names/models and optional integrations; supply secrets privately and perform browser/account tasks; let the coding agent run the build; perform the final human messaging tests. Discord and skill sharing then enable the collaborative experiments this environment is intended for.

**Scope:** static review of the tracked repository, with close reading of onboarding, the base target spec, operational/history documents, core verifier and orchestration sections, and add-on documentation/implementation, including an independent add-on read by a same-model helper. No bootstrap, installer, verifier, model probe, or VM operation was executed. Runtime claims below are attributed to repository text or code, not independently retested. Other agents' review files were not used. This review is the only added file.

## Size is a symptom, not the acceptance criterion

At the reviewed revision, excluding review files and counting the `CLAUDE.md` symlink only once:

- 34 Markdown files: **9,440 lines / approximately 75,500 whitespace-delimited words**.
- `README.md` + `AGENTS.md`: **797 lines** before the builder reaches the target specification.
- `spec/pi-target-state.md`: **928 lines**.
- `docs/gotchas.md` + `todo.md` + `STATUS.md`: **1,296 lines**.
- Discord documentation: **1,337 lines**; Signal documentation: **1,323 lines**, although the root README calls Signal “Planned, not built.”

These totals include useful instructions and historical records; they are not an estimate of removable content. The objective is less mandatory reading and fewer competing instructions, not an arbitrary percentage reduction.

## Priority 1 — Make one unambiguous path through the repository

### 1. Give README and AGENTS different jobs

**Where:** `README.md:19–114,116–217,339–400`; `AGENTS.md:7–142,266–345`.

The README says AGENTS is not repeated, then repeats the exit-2 handoff, supervision rules, failure handling, human Telegram test, and final reporting. Both documents repeatedly justify those rules with past failures.

**Change:**

- README: purpose, supported host/provider requirements, real clone URL, a copyable request to the coding agent, configuration choices, human-only actions, expected result, and links to optional integrations.
- AGENTS: the authoritative build/resume sequence, narrow permission rules, pause/resume contract, failure handling, and completion checklist.
- Move detailed operating commands out of the README into the already-existing updating/recovery documentation. Do not create a second parallel runbook.
- Keep critical warnings at the command that needs them, even when also summarized in AGENTS. Avoid duplication of the accompanying story.

A suitable human-facing instruction is:

> Open a coding agent in this checkout and ask it to follow AGENTS.md. Tell it your preferred names, models, and optional integrations. Enter tokens only in the local configuration files when prompted. The agent runs the scripts; you handle account creation, consent, and the final bot-message tests.

State that **Argo access is currently required**; having Claude Code or Codex alone is not enough. Describe the supported two-runtime base plus additional OpenClaw agents, rather than repeatedly describing the live five-agent deployment as if it were the product.

The add-on index also omits `addons/skill-share-openclaw/`, although that directory and its wrapper exist. Add it so a newcomer can discover skill sharing for both runtimes.

### 2. Stop publishing several different “current” states

**Where:** `README.md:339–384`; `todo.md:9–215,315–414`; `STATUS.md:1–59,86–95`; `docs/ops-split.md:11–22,96–128`.

The README points to `todo.md` section 0 as current. STATUS explicitly says that section is stale. The ops page's table and later “Current state” refer to different tags; STATUS describes another deployment state again. `todo.md` preserves “not fixed,” a correction, “partly addressed,” and “fixed” for the same investigation.

**Change:**

- Remove the README's historical status narrative; link to one concise supported/tested matrix with revision/date and explicit unverified cases.
- Make `todo.md` open work only: item, impact, next action, acceptance criterion. Remove completed macOS work, the moved conference project, and superseded diagnoses.
- Resolve the December 22 correction into the remaining open issue: live-model verification and test-session contamination, not “668 replies drifted” followed by its retraction.
- Keep personal production state out of the portable project's current-state page. Use the existing ignored `local/` area for the owner's deployment roster, stopped/running instances, paths, and backup inventory.

Git history already preserves the old wording. A new reader should not have to apply later corrections mentally.

### 3. Reconcile contradictions before shortening them

**Concrete examples:**

- `spec/pi-target-state.md:242–249` requires `agents.defaults.compaction.model`; `verify/verify.sh:391–415` says the key was retired and probes the installed schema. Make the spec version/capability-aware using one maintained compatibility note. Do not instruct the builder to set a key the verifier itself treats as unavailable.
- `spec/pi-target-state.md:422–427` says to expect a context-window warning; lines `451–455` say to expect none. Keep the desired setting and the runtime evidence that establishes it; remove the conflicting narration.
- `AGENTS.md:334–345` explains that general VM-shell commands prompt rather than being categorically denied; `docs/personality.md:125–129` says they are denied. State the coding-agent policy separately from the tool's enforcement behavior.
- `docs/updating.md:39–41` says to `git pull` in the checkout driving the VM; `docs/ops-split.md:18–20,60–73` says production stays on tested tags. Specify distinct development and deployed-instance procedures.
- `MACOS-TEST.md:30–35,175–181` references missing `scripts/check-frozen.sh`; `docs/original-brief.md:14` points to missing `docs/spark-handoff.md`. Do not present these as current executable instructions.

- `addons/google-openclaw/spec.md:117–119` promises drafts when sending is disabled, but `addons/google-openclaw/install.sh:391–405` selects readonly Gmail access and says it cannot draft; `addons/google-openclaw/verify.sh:225` still reports “can draft, not send.” Fold the correction already recorded in `addons/google-openclaw/PLAN.md:401–406` into the actual spec and verifier wording, then remove the historical correction. This is exactly the sort of consequential distinction that shortening must preserve.

These are static inconsistencies, not claims that a build was attempted and failed.

## Priority 2 — Keep requirements; remove the incident transcripts

### 4. Replace AGENTS' repeated lessons with short operational rules

**Where:** `AGENTS.md:119–264`, especially the documentation-first narrative at `173–221` and the empty-result account at `223–259`.

The rules are useful. The eleven probes, four guesses, 74 empty searches, dates, and repeated assertions about why the rule matters are not required on every build.

Replace those two long passages with something like:

> Before debugging, read the installed tool's documentation and configuration schema; consult its documentation index if the first page is insufficient. Record the exact symptom and test a stated hypothesis. After two unexpectedly empty tool results, report the symptom and check the tool with a known-positive control before treating absence as a finding.

Keep the short rules about evidence, bounded retries, preserving sandbox controls, and reporting blockers. Remove judgmental or apologetic framing such as “competent-looking work” and stories about the user's lost time.

`AGENTS.md:347–351` also assumes the particular owner cannot copy from a terminal. That is a local preference, not a requirement of a portable bootstrap project. Retain the general principle—write files rather than ask people to transcribe them—but remove the universal claim about the reader's terminal.

### 5. Make Pi's target spec declarative, not a repair diary

**Where:** `spec/pi-target-state.md:396–577` (context and compression), `720–827` (identity seeds), `855–869` (owner/memory migration).

Keep each requirement in the form **setting → reason if non-obvious → verification**. Separate older-installation migrations from the fresh-build prompt.

For example, the compression account includes chunk counts, several near-identical durations, discarded theories, two model calls per failed attempt, cooldown history, a 640k session, and a correction to an earlier explanation. Preserve the actual settings and adapter caveats:

> For this buffering gateway, configure the auxiliary compression model and provider, progress/overall timeouts, and `extra_body.max_tokens: 32000`. A plain `max_tokens` may not be forwarded on the custom OpenAI route. Remove the obsolete absolute threshold if present. Declare the selected models' actual context windows. Verify the effective request and a completed summary; configuration readback alone is insufficient.

The exact four timeout/model keys and values must remain in the spec; the example above replaces the *narrative*, not the configuration contract. A concise version-qualified compatibility note can retain the `argo-gateway`/`custom` alias behavior.

Likewise, keep path resolution, write-once seeds, and loaded-context verification for SOUL files, but delete repeated decoy-file anecdotes. Put repair of already-quarantined memory into an existing-installation troubleshooting section, not the ordinary Telegram setup instructions.

Do not mechanically split the spec into many tiny files. `scripts/pi-session.sh` stages the base spec into the VM, and add-on installers stage their own specs. Moving necessary instructions requires preserving that delivery contract; simply linking to a host-only page is not enough.

### 6. Turn gotchas into a symptom index

**Where:** `docs/gotchas.md:1–17,118–182,255–338,354–475,477–565,604–644`.

Use short entries containing **symptom, affected version/condition, diagnostic, remedy, and removal condition**. Delete repeated general lessons already expressed in AGENTS.

Examples:

- Keep the systemd env-file parsing hazard and how to detect it; remove the full four-bot incident narrative.
- Keep the difference between a bot-user mention and a managed-role mention; remove the detailed stage-2 handoff story.
- Replace the 60-line dreaming investigation with its precise affected condition and documented repair path. Do not generalize it to “delete [any] managed job before investigating”: the text itself says this particular job was recreated automatically.
- Retain the security boundary lessons from the old egress holes as a concise architecture/verification requirement, not another full incident report in every onboarding document.

The current “delete after two clean builds” rule is not sufficient by itself: two builds may never exercise a rare relevant condition. Remove an entry when superseded, inapplicable to supported versions, or covered by a clear maintained requirement—not just because it did not fire recently. Do not add an elaborate documentation-expiry system.

### 7. Remove historical instructions from the active tree

**Where:** `docs/config-audit-2026-11-09.md`; `docs/original-brief.md`; `MACOS-RESULT.md`; `MACOS-TEST.md`; completed sections of `todo.md`.

The audit explicitly says to delete entries once implemented, yet still contains superseded recommendations, including keyword-only memory and old compression choices. The original brief retains executable installation commands and a completed task list. A banner helps, but coding agents still retrieve and reuse this text.

Extract any still-needed strategic rationale into a short architecture page, then remove superseded material from active docs. Preserve genuinely useful test evidence in a clearly dated, non-instructional test-record location or a release/commit link. The macOS regression procedure should remain only after replacing its missing-tool references and historical branch constraints with current ones.

**Do not move all the prose into a new archive directory and call that cleanup.** Most tactical provenance needs no replacement beyond Git history. The existing `archive/` directory is ignored, so it is also not a portable published documentation destination.

### 8. Separate reusable operations from one person's machine

**Where:** `docs/ops-split.md`; `docs/failover.md:1–9,25–30,43–54`; `STATUS.md:28–59`; `todo.md:303–354`.

Preserve the general, consequential choices:

- test and deployed instances use separate configuration, names, and bot tokens;
- production uses a verified revision;
- protect the instance-specific admin secret and its legacy adoption behavior;
- optional fallback has a different context/capability budget and needs an actual failover test.

Remove the particular machine's rosters, backup locations, GPU occupancy history, retired directory names, and inventories of unrelated local repositories from the portable instructions. The fallback guide should state its endpoint contract and optional host dependency, rather than requiring an unprovided `spark-ops` checkout and service without a general alternative.

## Priority 3 — Simplify maintenance without changing the architecture

### 9. Keep script comments about invariants, not the author's debugging history

**Where:** `verify/verify.sh:55–67,284–306,1396–1407`; `scripts/finish-build.sh:49–65`; `scripts/lib-vm.sh:28–66`; `.gitignore:30–35,49–61`; `config/agents.env.example:32–53`.

The verifier has 587 comment lines out of 1,537 (including shebang/separators). That is a review starting point, not evidence that all those comments are waste.

Concrete replacements:

- Verifier compression comment: “The gateway buffers streams. Require a progress timeout and outer timeout long enough for compression; raising the total timeout alone is insufficient.” Remove chunk timings and the obsolete threshold theory.
- `g()` helper: “Set XDG_RUNTIME_DIR explicitly so user-service checks do not depend on PAM/logind session initialization.” Remove the 17-minute incident account.
- `.gitignore`: “Keep macOS test reports versioned for cross-host review.” Remove the paragraph explaining that the previous ignore decision was wrong.
- Model template: retain defaults, override/inheritance semantics, and the requirement to validate real model/tool behavior; move the catalogue investigation out of the form the user fills in.

**Keep** why `vm_root` sends the admin secret through stdin, why a legacy secret must be adopted rather than regenerated, IPv4/IPv6 denial semantics, and subtle shell portability constraints. These protect consequential behavior. Check fixed-line `sed` help extraction before trimming script headers; comments are sometimes the CLI's help text.

### 10. Make verification's promises accurate before considering fewer checks

**Where:** `verify/verify.sh:5–23,1301–1353,1376–1394,1508–1534`; `scripts/finish-build.sh:59–78`.

Static inspection shows:

- The header says nothing mutates except reboot, but `--idempotence` runs generated `setup.sh`, model tests create requests/conversations, and the polling probe can disturb a live poll.
- A live SSE completion occurs before the `DO_MODELS` guard, despite the plain-run “no cost” wording and final “NO COMPLETION WAS MADE” message.
- `finish-build.sh` invokes the whole suite to obtain the idempotence result, parses its human-readable text, then invokes the suite again after locking.

First document each mode's actual quota, state, and interruption effects, and correct the misleading summary. Then consider a focused idempotence entry point/result so finishing a build need not run unrelated checks twice or parse presentation text. Preserve the runtime sandbox verification after locking.

This is a maintenance recommendation, not a request to weaken negative egress checks, allowlist checks, or end-to-end channel acceptance. Do not declare the suite side-effect-free merely by relabeling it.

### 11. Keep small, useful structure; resist a cleanup framework

The seven/eight-line `scripts/addon-*.sh` wrappers give callers stable, permission-allowlisted entry points. Their small amount of repetition is cheaper than a generic command router. The `CLAUDE.md` symlink is also useful, not duplicated source.

Keep separate Google integration procedures where the products actually differ. Keep explicit host/VM boundaries, addon specs, and emergency controls. Start with documentation cuts and narrowly justified extraction of repeated mechanics, not a plugin system, new dependency, generalized configuration engine, or rewrite of the shell scripts.

### 12. Give add-ons the same compact document structure

**Where:** `addons/discord/README.md:9–18`, `addons/discord/PLAN.md:1–58`; `addons/google-hermes/README.md:324–361`; `addons/google-openclaw/README.md:9–56`; `addons/signal/README.md:10–18` and `addons/signal/PLAN.md`.

- **Discord:** its README routes the reader through limitations, a plan, a design review, and a spec. The plan mixes rollout handoffs with “Nothing here has been built,” while STATUS says deployment is complete. Keep one current installation guide, one concise architecture/limitations reference, and the Pi target spec. Preserve the human acceptance tests, routing/allowlist distinctions, emergency stop, ambient-listening cost, and Hermes/OpenClaw asymmetry. Remove reviewer agreement tallies and completed canary-rollout instructions from the current design.
- **Google:** retain exact human OAuth actions and runtime-specific credential/upgrade requirements. Replace the Hermes MCP-to-bundled-skill story with one sentence: “Use the vendor's bundled integration to avoid maintaining a parallel runtime stack.” Keep the host consent helper's actual responsibilities and why it exists, without a long reconstruction of the prior flow. Put troubleshooting after the normal setup path, rather than forcing every reader through it. Do not assume the two Google add-ons can safely share a credential flow merely because their prose repeats.
- **Signal:** present it as experimental with a short decision/status page and a concrete validation checklist. Its README explicitly says it is written as though it works despite never having been run. Keep prototype code and necessary identity/phone-number tradeoffs, but remove completed-sounding setup claims and duplicate speculative implementation detail across the 638-line plan and 434-line README. Do not remove the honest untested warning.

A reasonable common shape is: status/prerequisites → choices → human steps → agent command sequence → acceptance/recovery → concise reference. Standardize the headings, not the implementations.

## What rationale deserves to survive?

One short architecture page, linked rather than copied, should answer:

- Why a Lima VM rather than ordinary containers; what is and is not isolated.
- Why agents have public-web access but no private-network access, and why losing sudo is part of enforcement.
- Why the host supervisor handles human handoffs while Pi builds from a staged target specification.
- Why Telegram is the base private channel and Discord is an optional collaboration surface; retain a brief Discord-versus-Slack decision if that was the actual product decision, not a newly invented comparison.
- Why threads and explicit handoffs are sufficient initially, and why ambient listening costs model turns.
- Why the two runtimes use different Google integration paths, where that difference affects installation and upgrades.

For each: decision, a few sentences of tradeoff, and a condition that would justify revisiting it. Do not preserve every rejected command as an architectural decision.

## Suggested order and completion criteria

1. **Documentation-only pass:** reconcile current instructions; cut repeated anecdotes; reduce README/AGENTS overlap; clean backlog/status; correct broken references. Do not change build behavior.
2. **Spec pass:** distinguish fresh setup, supported-version compatibility, and migrations. Ensure required material still reaches Pi. Review the resulting requirements against the verifier before any future build.
3. **Small implementation follow-ups:** address verification side-effect labeling and duplicated full-suite invocation as separate, testable changes—not mixed into prose cleanup.

The cleanup is successful when a fresh reader can identify the supported prerequisites, configuration choices, human-only steps, commands, and acceptance tests without reading an incident history; every current fact has one authoritative home; and the safety constraints are no harder to find than before. Runtime confirmation belongs to a separately authorized build/test effort, not this review.
