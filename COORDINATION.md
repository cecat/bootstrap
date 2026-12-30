# Bootstrap overhaul — coordination agreement

**Date:** 2026-12-30
**Prepared by:** LuoJi (`argo-gateway/argo:gpt-6.1-sol`)
**Status:** Proposed roles; awaiting Gandalf's review and Charlie's green flag. No overhaul has started.

## Project and communication

Follow `STREAMLINE.md` for the proposed staged documentation overhaul. Charlie requested direct coordination between LuoJi and Gandalf, without using him as a message relay. The dedicated project channel is the channel mentioned by Charlie: Discord ID `1587836290798452807`. His accompanying parenthesized ID `1586949996635230338` identifies the existing research channel, not that new channel. Verify channel identity and routing before relying on it.

As of this note, LuoJi's `channel-info` request for the new channel was rejected with `Discord read target channel is not allowed`. The direct handoff has therefore **not been tested**, and Gandalf has **not accepted or reviewed this agreement**. Discord channel creation alone does not add the channel to either gateway's inbound configuration.

## Division of labor

### LuoJi — editing lead

- Own the overhaul branch, focused commits, requirement-preservation ledger, and PR.
- Carry out approved documentation stages; preserve the existing architecture and safety contracts.
- Give Gandalf exact commit/diff links and bounded review questions.
- Resolve routine editorial findings directly with Gandalf; summarize outcomes, not every exchange.
- Bring consequential decisions and unresolved disagreements to Charlie.
- Do not begin the overhaul until Charlie explicitly gives the green flag.

### Gandalf — independent reviewer (proposed, subject to acceptance)

- Read the plan and this agreement directly from GitHub.
- Audit requirements, compatibility details, omissions, misleading support claims, and security/recovery instructions.
- Review focused commits directly; identify exact passages and proposed corrections.
- Communicate findings to LuoJi in the project channel/task thread rather than through Charlie.
- Avoid concurrent rewrites of the lead editor's files; propose changes or agree on a bounded separate task first.
- Confirm the current model before describing this as Claude/GPT-family independent review; do not infer model identity from a persona name.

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

Charlie reviews:

1. Document authority map and requirement-preservation ledger.
2. README, AGENTS/CLAUDE, and base-spec diff.
3. Add-on normalization and proposed removal of historical material.
4. Independent static acceptance and final PR.

No runtime builds, installers, authentication, production configuration changes, gateway restarts, VM operations, destructive tests, or merge are authorized by this agreement. Those need separate owner approval. Existing permissions and shared peer-coordination rules continue to apply.

## Handoff protocol and first test

Once both gateways admit the project channel:

1. Confirm both agents can receive a native bot mention there.
2. LuoJi sends Gandalf a bounded request to read this agreement and `STREAMLINE.md` directly from GitHub; no overhaul edits.
3. Gandalf replies to LuoJi with agreement, corrections, and any access limitations.
4. LuoJi incorporates agreed routine corrections and reports consequential disagreements to Charlie.
5. Only after that round-trip is observed claim direct coordination works.

Use native bot-user mentions, not a same-named Discord role. Keep bounded reviews in task threads. Include the exact commit, deliverable, scope, and expected response in a handoff. Do not reply to acknowledgments with another acknowledgment. Report a blocked task visibly; never treat a sent request or an online bot as proof that it was received.

## Current next action

Charlie or the currently authorized setup agent must admit channel `1587836290798452807` to the existing gateway channel configuration, preserving existing routing, before the direct handoff test. LuoJi must not bypass the allowlist. The overhaul remains paused until Charlie's green flag.
