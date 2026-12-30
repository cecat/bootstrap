# Review — Tiger

- **Reviewed:** 2026-12-30
- **Model:** `argo:gpt-5.6-terra`

## Scope and judgment

I reviewed the root onboarding and build instructions, the current-state and work-list files, the Pi target-state spec, operational docs, macOS records, and the Discord/Google/Signal add-ons. The repository has strong technical judgment, unusually good verification discipline, and valuable hard-won safety boundaries. Its main weakness is **audience and time-horizon mixing**: a fresh cloner, their coding agent, an operator of the author's live deployment, and a future maintainer all encounter the same incident histories and environment-specific detail.

That makes the intended happy path harder to find and encourages a coding agent to treat old debugging narratives as active instructions. The goal should not be “delete explanation.” It should be: **keep current requirements close to the action; keep only durable strategic rationale in the repo; let Git history hold superseded incident prose.**

## Highest-value changes

### 1. Replace the root `README.md` with a true cloner guide

`README.md` is 406 lines and switches among user onboarding, coding-agent operating instructions, security architecture, troubleshooting, old status reports, and add-on catalog. A person who wants the stated experience—clone, open Claude Code/Codex, answer the few human-only setup questions—should be able to understand it in about 100–150 lines.

**Keep in the new README:**

- a 2–3 sentence statement of what gets built;
- prerequisites and supported platforms/models, with a link to detailed platform notes;
- the exact start instruction: clone, open a coding agent, say “Read README.md and build this”; 
- the human handoffs: enter secrets in `config/agents.env`, browser/OAuth steps for optional add-ons, final Telegram test;
- a compact safety model and destructive-action warning;
- the build/verify commands and a one-line success definition;
- a short optional-add-ons list;
- links to `AGENTS.md`, `docs/architecture.md`, `docs/operations.md`, and current status.

**Move out:** “Four places it goes wrong,” detailed retry philosophy, dated incidents, the long sandbox exposition, and the dated Status section. The important rule behind each can remain as one imperative in `AGENTS.md` or as a concise troubleshooting entry.

### 2. Rewrite `AGENTS.md` as an executable contract, not a retrospective

`AGENTS.md` (391 lines) is the most important file for the coding agent, but it contains several long postmortems: tool-search behavior, prior supervision failures, exact historical counts, and repeated explanations of why a rule exists.

Retain the excellent rules, but make each operational:

1. **Goal and roles** — what the user does versus what the coding agent does.
2. **Build state machine** — no VM / bootstrap / runtime, with the next permitted command for each.
3. **Mandatory handoffs** — secrets, browser consent, destructive choices, final live-message test.
4. **Non-negotiable safety invariants** — no direct VM repairs, no secret disclosure, no unallowlisted live bot, fix repo/spec rather than a fixture.
5. **Verification and failure protocol** — read documented behavior first; one retry; report evidence; do not improvise around blockers.
6. **References** — `docs/gotchas.md`, updating instructions, and provider/add-on docs.

Use one short “Why” clause only where it prevents an unsafe shortcut. For example: “Do not fix a live VM by hand; the repository, not the VM, is the deliverable.” The current long records of 74 failed searches and five wrong theories should be removed from the build instruction path and preserved only if they still have diagnostic value.

### 3. Establish explicit documentation classes and stop presenting all files as current

The repo contains at least four fundamentally different document types:

- **current instructions** — README, AGENTS, per-addon README;
- **current normative specifications** — `spec/pi-target-state.md`, addon `spec.md`;
- **operator runbooks/current state** — `STATUS.md`, `todo.md`, `docs/ops-split.md`;
- **historical design/test/incident records** — `MACOS-RESULT.md`, `MACOS-TEST.md`, `docs/original-brief.md`, `docs/config-audit-2026-11-09.md`, design reviews, and much of `docs/gotchas.md`.

Create `docs/README.md` (or a compact “Documentation map” in the root README) that labels each file with **audience, authority, and freshness**. Move historical files under `docs/history/` or `docs/records/`, with a one-line index. Do not delete consequential decision records; remove them from the default reading path.

This is especially important because `docs/original-brief.md` explicitly says it is obsolete, while `todo.md` contains handoffs that `STATUS.md` says are stale. The right answer is not another warning paragraph in each file; it is one unambiguous current-state source and a clearly labeled archive.

### 4. Make `STATUS.md` the only live-state file; drastically prune `todo.md`

`STATUS.md` correctly claims to be “the one place that says what is true right now,” but it is deployment-specific (paths, named agents, production secrets-backup layout, recent Discord rollout) and not useful to a public cloner. `todo.md` is 459 lines despite being labeled “Open items only”; it contains completed work, old rollout detail, accepted risks, and multiple dated corrections.

Recommendation:

- Keep a **small, current** `STATUS.md` only if this repository remains both a reusable bootstrap and an active operations repository. Limit it to current release/support status, known limitations, and genuinely open work.
- Move the owner's live topology and production-agent roster to a private/local operations repo or a gitignored/local status file. It should not be in the reusable bootstrap path.
- Make `todo.md` a short issue index: open item, owner, priority, acceptance criterion, and link to an issue or a dated record. Close/delete resolved items instead of retaining them inline.
- Prefer GitHub Issues for mutable work tracking. They give history, ownership, and closure without expanding the clone-time documentation set.

### 5. Reduce `docs/gotchas.md` from incident archive to a bounded troubleshooting index

The 644-line gotchas file has a good deletion rule but still mixes durable operational traps with extensive forensic narratives, exact logs, hypotheses ruled out, and issues tied to one historical environment.

Split it into:

- `docs/troubleshooting.md`: symptom → likely cause → one or two checks → safe remediation / link. Keep only recurring, user-visible, or safety-relevant failures.
- `docs/history/incidents/`: detailed case studies only when they establish a durable design decision or are useful test fixtures.

For example, retain the short rules “systemd `EnvironmentFile=` is not shell syntax,” “verify behavior rather than config appearance,” “a manual channel round-trip is required,” and “read vendor docs before theorizing.” Archive the exact account of log line counts, rejected hypotheses, dates, and individual agent names unless those details are still needed to reproduce a current defect.

The present rule “delete after two clean builds” is too vague for a repository intended for broad reuse. Define expiration around a release or vendor version instead: e.g., “reassess after two released versions or when the referenced vendor behavior changes.”

## Important structural streamlining

### 6. Split the 928-line Pi specification into stable target requirements and provider/operator notes

`spec/pi-target-state.md` is the largest Markdown file and includes target state, detailed implementation advice, incident-derived measurements, version-specific discoveries, and one deployment’s model/telemetry behavior. Its length directly matters because it is fed to Pi.

Keep the spec only for requirements Pi must satisfy:

- installed components and service behavior;
- isolation and egress invariants;
- configuration inputs and secret handling;
- required validation artifacts;
- explicit stop conditions;
- acceptance tests.

Move explanations, measurements, vendor quirks, and alternatives to `docs/reference/` and reference them only where needed. Turn lengthy prose into acceptance criteria where possible. For example, “set X because a 2026-11-09 measurement showed Y” becomes “ensure completion requests have `max_tokens >= 32000`; verify with [command/output expectation].” The commit history retains the experiment.

Before cutting, add a simple lint/check that enforces: every normative requirement in the short spec has a verification step or a documented manual test. This preserves the repo’s strongest quality—evidence over assertion—while reducing prompt weight.

### 7. Make every add-on follow the same minimum document set

The add-ons currently vary substantially:

- Discord: README, PLAN, DESIGN-REVIEW, LIMITATIONS, TESTS, spec, installer, verifier.
- Google/OpenClaw and Signal: substantial README, PLAN, spec, installer, verifier.
- Other add-ons: only a README plus scripts.

For a cloner, standardize on:

1. `README.md` — purpose, prerequisites, human-only steps, commands, success check, rollback.
2. `spec.md` — current requirements for Pi/build automation.
3. `verify.sh` — executable checks.
4. optionally `docs/decisions.md` — *short* durable decisions, with links to records.

Move long planning and review transcripts (`PLAN.md`, `DESIGN-REVIEW.md`, `LIMITATIONS.md`, `TESTS.md`) to `docs/history/` unless they are directly needed during installation. If a limitation affects an installer, summarize it in the add-on README in 3–6 bullets and link to the record.

### 8. Keep Discord’s one consequential decision; archive the implementation debate

Discord versus Slack (and the deliberate choice to use threads rather than agent-created channels) is exactly the type of strategic fork worth retaining. Preserve a short ADR, perhaps `docs/decisions/001-discord-and-threads.md`, containing:

- decision: Discord, with threads as task spaces; 
- alternatives: Slack, custom channel-creation scaffolding, classifier-based routing;
- decisive tradeoffs: existing deployment, native thread support, lower complexity, model-turn cost of ambient listening;
- reconsideration triggers: measured cost/reliability data or vendor capability changes.

The current 207-line `addons/discord/PLAN.md`, 189-line design review, and 274-line limitations document repeat many findings, names, rollout details, and resolved debates. Keep the current install behavior in README/spec; retain only the ADR and a concise known-limitations list in the normal path.

### 9. Separate reusable product docs from the author’s live operations

`docs/ops-split.md`, portions of `STATUS.md` and `todo.md`, and several add-on files use host paths, production identities, private-environment assumptions, and named agents. Some is consciously redacted, but it still distracts from the reusable product.

Choose one of these models:

- **Recommended:** keep this public/reusable repo generic; put production operating notes in a separate private ops repository.
- **Alternative:** retain both, but place local operations material in `local/` (gitignored) and document its optional template separately.

A fresh cloner should never need to decide whether `~/agents`, `agents-dev`, “Spark,” or a specific agent roster is part of their required installation.

## Tactical editing guidance

### 10. Adopt a concise content rule for future edits

For current instruction files, use this editing test:

- Does this tell the reader what to do, what not to do, or how to verify success **now**? Keep it.
- Is it a durable security/architecture decision with broad downstream effect? Keep a 1–3 sentence rationale and link to an ADR.
- Is it a past failure, exact date/count/log, abandoned alternative, or narrative of attempted fixes? Put it in Git history or an explicitly historical record.
- Is the same rule stated in README, AGENTS, a spec, and a gotcha? Choose one owner; the other files link rather than paraphrase.

This rule would eliminate repeated material about no direct VM edits, bot/channel reachability, “doctor” behavior, Telegram’s manual verification, restarts, and past false-green checks.

### 11. Make dates, versions, and support claims generated or clearly scoped

Many files assert dated versions, pass counts, and current vendor behavior. These decay quickly and create contradictory signals (for example, the README’s dated status, `todo.md`’s older handoff, and the newer `STATUS.md`).

- Put tested version/platform matrix in one small file or release notes.
- Give it a `last verified` field and a clear owner.
- Keep test evidence as a release artifact or in GitHub Actions/release notes, not in onboarding prose.
- Avoid absolute claims (“built and in use,” “current,” “works”) unless the verification date and exact scope are immediately visible.

### 12. Prefer links and commands to repeated explanations

There is good content that appears more than once: manual Telegram validation, doctor commands, “restart once at the end,” and why tokens must not go in chat. Consolidate each into a canonical runbook section, then link to it from add-ons and specifications. A coding agent follows direct command/check lists better than it follows several prose restatements.

## A low-risk execution order

1. Add a document map and label historical/current files; make no technical changes.
2. Create short architecture and operations pages; replace the root README with the cloner path.
3. Rewrite `AGENTS.md` around the state machine and invariants, linking to references.
4. Extract the short Pi target requirements from the existing spec; compare every removed requirement to `verify.sh` and manual checks.
5. Collapse `STATUS.md`/`todo.md` into one current project-status mechanism; move production-specific material out.
6. Normalize one add-on (Discord is the best pilot), then apply the pattern to Google and Signal.
7. Validate the result with a fresh coding agent asked only: “Read README.md and build this.” Record every question it asks that the slim path fails to answer.

## What not to remove

Do **not** streamline away the things that distinguish this repository from a fragile installer:

- the sandbox/egress and no-`sudo` invariants;
- explicit secret-handling rules and human-only secret entry;
- the rule that repository/spec changes, not direct VM repair, are the deliverable;
- behavior-level verification, including the final manual messaging test;
- an emergency/rollback path for add-ons;
- brief ADRs for major platform and architecture choices.

The repository’s evidence-first culture is worth protecting. The cleanup should make that culture easier to execute, not replace it with vague or overly optimistic documentation.
