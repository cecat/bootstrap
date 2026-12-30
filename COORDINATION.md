# Bootstrap overhaul — coordination agreement

**Date:** 2026-12-30
**Prepared by:** LuoJi (`argo-gateway/argo:gpt-6.1-sol`)
**Status:** Checkpoint 1 merged through PR #1 at `8f67677cd856cb4f81816785b27afc6062b3eda9`; Charlie authorized checkpoint 2. LuoJi edits on `streamline-checkpoint-2-luoji-20261230`, Gandalf reviews.
**Authority:** Deployment-specific coordination record, not a cloner's build contract. Only LuoJi may change the bootstrap repo until Charlie says otherwise.

## Project and communication

Follow `STREAMLINE.md` for the proposed staged documentation overhaul. Charlie requested direct coordination between LuoJi and Gandalf, without using him as a message relay. The dedicated project channel is the channel mentioned by Charlie: Discord ID `1587836290798452807`. His accompanying parenthesized ID `1586949996635230338` identifies the existing research channel, not that new channel. Verify channel identity and routing before relying on it.

The earlier channel-access blocker is obsolete: LuoJi can now read and post here. Gandalf received the native-mentioned task in the start thread and returned a substantive read-only review on 2026-12-30; this establishes the direct review round-trip. Reply within the originating message's thread, without duplicate main-channel acknowledgements; reserve the main channel for high-level announcements.

## Division of labor

### LuoJi — editing lead

- Own the overhaul branch, focused commits, requirement-preservation ledger, and PR.
- Carry out approved documentation stages; preserve the existing architecture and safety contracts.
- Give Gandalf exact commit/diff links and bounded review questions.
- Resolve routine editorial findings directly with Gandalf; summarize outcomes, not every exchange.
- Bring consequential decisions and unresolved disagreements to Charlie.
- Charlie has given the start signal. Proceed through the agreed owner checkpoints, without treating it as approval for runtime operations or merge.

### Gandalf — consultative reviewer (accepted; initial review received)

- Read the plan and this agreement directly from GitHub.
- Audit requirements, compatibility details, omissions, misleading support claims, and security/recovery instructions.
- Review focused commits directly; identify exact passages and proposed corrections.
- Communicate findings to LuoJi in the project channel/task thread rather than through Charlie.
- Do not change the bootstrap repository. Offer exact findings and suggested corrections to LuoJi; only Charlie may change the sole-editor assignment.

- Confirm the current model before describing this as Claude/GPT-family independent review; do not infer model identity from a persona name.
- Reviewer-reported model on 2026-12-30: `argo:claude-5.5-opus`.

### Tiger, Cheetah and Puma — observers

- Observe and offer useful insights in the relevant thread, parsimoniously.
- Do not edit or undertake parallel repository work. Read-only insights do not confer an execution role.

### Charlie — owner and decision maker

- Finish the current Claude Code Hermes-setting work and give the explicit start signal.
- Approve consequential changes, expanded scope, and the final merge/release.
- Review the four checkpoints below.
- Perform genuinely human-only account, consent, secret-entry, and end-to-end messaging actions if a later runtime test is separately authorized.
- Do not carry ordinary review findings between agents.

### Current Claude Code session

Keep its Hermes-setting work separate from this overhaul. Before editing begins, identify any repository commits or relevant configuration changes and establish a clean review baseline. LuoJi and Gandalf should read committed diffs or PR comments themselves. Claude Code may act as a bounded consultant for an exact setting or compatibility question; Charlie should not have to transcribe its findings. No shared-file concurrent editing without an explicit division.

## Authority and checkpoints

Routine wording, deduplication, file organization consistent with the approved plan, and review corrections are handled by LuoJi and Gandalf. Peer requests do not grant additional authority. Escalate changes to behavior, security boundaries, supported features, configuration semantics, preservation of necessary requirements, or the approved scope.

Charlie reviews a separate PR for each checkpoint. Each description has a 100–150-word approval summary and at most 3–4 key changes of 30–50 words each. Charlie reads and merges; LuoJi does not merge unless explicitly asked.

Charlie reviews:

1. Document authority map and requirement-preservation ledger.
2. README, AGENTS/CLAUDE, and base-spec diff.
3. Add-on normalization and proposed record treatment; retirements require Charlie's approval.
4. Independent static acceptance and final PR.

No runtime builds, installers, authentication, production configuration changes, gateway restarts, VM operations, destructive tests, or merge are authorized by this agreement. Those need separate owner approval. Existing permissions and shared peer-coordination rules continue to apply.

Any proposed `scripts/` or `verify/` edit, including comments or help, requires Charlie's explicit checkpoint approval and a separate focused commit. `.gitignore` remains unchanged in this pass.

## Handoff protocol and first test

Once both gateways admit the project channel:

1. Confirm both agents can receive a native bot mention there.
2. LuoJi sends Gandalf a bounded request to read this agreement and `STREAMLINE.md` directly from GitHub; no overhaul edits.
3. Gandalf replies to LuoJi with agreement, corrections, and any access limitations.
4. LuoJi incorporates agreed routine corrections and reports consequential disagreements to Charlie.
5. Only after that round-trip is observed claim direct coordination works.

Use native bot-user mentions, not a same-named Discord role. Keep bounded reviews in task threads. Include the exact commit, deliverable, scope, and expected response in a handoff. Do not reply to acknowledgments with another acknowledgment. Report a blocked task visibly; never treat a sent request or an online bot as proof that it was received.

## Current next action

Prepare checkpoint 2 entry points and base-spec diff, resolve established contradictions without runtime work, retain unresolved schema questions, obtain Gandalf review, then open its own PR for Charlie to read and merge. Owner runbooks, scripts/verifier edits and runtime operations remain outside this checkpoint.
