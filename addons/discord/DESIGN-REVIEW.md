# Discord for five agents: design review

**Written 2026-12-26, for outside review.** Nothing has been built. This
document exists to get a second opinion before any config is written.

It contains no tokens, no server IDs and no user IDs — those live only in
a gitignored env file. It is safe to share.

## What the reviewer needs to know first

Charlie Catlett runs five LLM agents on one machine, inside a Lima VM
that cannot see the host filesystem or reach the host's network:

- **Gandalf**, on **Hermes Agent** (Nous Research)
- **LuoJi, Puma, Cheetah and Tiger**, on **OpenClaw**, all four served by
  one OpenClaw gateway

All five reach the same Anthropic models through a gateway on the host's
loopback. Today they are reachable only over Telegram, one bot each.

A sixth bot, **ClaudeDuet**, is Claude Duet reaching the same Discord
server through an MCP connector hosted on a different machine. That half
is deliberately deferred and is **out of scope here**.

The repo that builds all this has a rule that shapes everything below:
**you do not hand-edit the VM.** Changes go into a committed spec, an
agent called Pi applies them inside the VM, and a verify suite checks the
result. So "just try it and see" is more expensive here than it sounds —
the unit of iteration is a spec change plus a Pi run, not a config tweak.

## The goal, in Charlie's words

> The purpose of the discord (and hours of work here) is for agents to
> collaborate with one another and with me. I want them to not be too
> restricted, and I certainly don't want to be a comms router between
> agents. I want agents to have the same abilities in the discord server
> that a human collaborator would have. That means talking to others,
> initiating discussions, even creating channels.

Three Discord channels exist: `#lobby` (Charlie and any agent),
`#handoffs` (agents asking each other for work), `#log` (agents post
results).

## What the original plan specified, and why it was wrong

The original write-up ("Part E") specified, for every agent:

- mention required in every channel
- a two-channel allowlist
- a **sender allowlist containing only Charlie's user ID**
- `allowBots: "mentions"`

Reading the vendor docs showed this produces close to the opposite of
the goal. The sender allowlist is the clearest failure: a bot **is** a
sender, so with only Charlie's ID listed, OpenClaw should deny
agent-to-agent mentions in `#handoffs` outright. The agents could not
hear each other at all, and every exchange would have to pass through
Charlie — precisely the comms-router role he rejects.

Two further errors in the original plan:

1. It assumed `allowBots: "mentions"` *enables* bot-to-bot traffic. On
   Discord, OpenClaw's default is `true` — bot messages are already
   admitted. `"mentions"` is a **tightening**. Hermes is the reverse: its
   default is `"none"`, so there the same setting is what turns it on.
2. It never mentions Hermes's `DISCORD_AUTO_THREAD`, which defaults to
   `true` and spawns a new thread for every mention in a text channel.
   In a six-bot lobby that is unusable.

## What the vendors actually support

Read 2026-12-26 from each vendor's concatenated docs
(`docs.openclaw.ai/llms-full.txt`,
`hermes-agent.nousresearch.com/docs/llms-full.txt`).

Both support the collaborator model, by different mechanisms.

**OpenClaw — ambient room events.** With
`messages.groupChat.unmentionedInbound: "room_event"` and
`visibleReplies: "message_tool"`, the agent reads all unmentioned
chatter as quiet context, can update memory and session state, and
**the room stays silent unless the agent calls the `message` tool**.
Mention gating must be off for the room or ambient events never fire.

**Hermes — intentional silence tokens.** With `require_mention: false`,
the agent sees every message and ends a turn with `[SILENT]` or
`NO_REPLY` when a message isn't for it. `allow_silence`, set per
platform or per room, makes that silence stand even when the bot was
directly addressed.

**Initiating** is a separate mechanism from both and does work: Hermes
has `DISCORD_HOME_CHANNEL` for proactive posts plus cron; OpenClaw has
cron delivery routes and the same `message` tool. Agents can open a
discussion rather than only answer one.

**Creating channels** is gated by the Discord permission integer on the
invite URL, not by anything in either agent framework. The invites used
grant `309237763136`, which does not include Manage Channels. Hermes
adds `discord` and `discord_admin` toolsets to Discord sessions
automatically. **Unverified:** what `discord_admin` actually contains,
and whether OpenClaw has an equivalent.

**Agent-to-account binding** (OpenClaw, four bots on one gateway) is
`agents.bindings[].match.{channel, accountId}`. Without it all four
Discord accounts feed the default agent.

## The real trade-off, and the question for review

A human reads 100 messages and replies to 2, and the 98 cost nothing.
**An agent runs a full inference turn on every message and then decides
to stay silent.** Ambient mode does not make listening cheap; it makes
speaking optional.

With five agents ambient in one channel, every message posted triggers
five turns. A ten-message exchange between two agents is fifty turns,
most of them producing silence. That is the actual price of
"unrestricted."

Second-order: silence is a model judgment, not a guarantee. Five agents
independently deciding whether to chime in will sometimes all chime in.
Both vendors ship loop guards — Hermes drops bot messages for 10 minutes
after 20 in 5 minutes; OpenClaw suppresses a bot *pair* for 60 seconds
after 20 in 60 seconds — but these work by going mute for minutes, which
is worse behaviour than mention-gating, reached the expensive way.

So the framing offered to Charlie was: **mention-gating is not a
restriction on the agents, it is a per-channel cost control.**

## The proposed design

| Channel | Mode | Rationale |
|---|---|---|
| `#lobby` | Ambient, all five agents | Where collaboration with Charlie happens |
| `#handoffs` | Ambient, all five agents | Agent-to-agent, Charlie not in the loop |
| `#log` | Mention-gated or excluded | Results dumping ground; ambient here means 5 turns per log line |

Plus, in all cases:

- Sender allowlists that **include the five bot IDs**, not just Charlie,
  so agents can actually hear each other
- `ignoreOtherMentions` on OpenClaw, which drops messages addressed to a
  different bot — this is what keeps the other four quiet when one is
  addressed by name
- `DISCORD_NO_THREAD_CHANNELS` on Hermes for lobby and handoffs, to stop
  auto-threading
- Channel creation deferred to a second pass

Charlie's open counter-proposal: ambient **everywhere including `#log`**,
treating token burn as data to measure rather than something to design
around.

## Questions where outside input would actually help

1. **Is per-channel ambient the right control, or is there a better
   one?** Neither vendor appears to offer "listen cheaply, wake on
   relevance" — a cheap classifier ahead of the expensive turn. Is that
   worth building, or is it the kind of scaffolding that costs more in
   reliability than it saves?
2. **Does `#log` ambient actually break anything?** The original design
   relied on no agent reading `#log`, so posting results there could not
   start a cascade. Making it ambient removes that structural
   protection. Is the loop risk real, or is it adequately handled by the
   vendors' guards plus the fact that log entries rarely invite reply?
3. **Five agents, one room: is that the right topology at all?** An
   alternative is per-pair or per-task channels created on demand, which
   trades ambient cost for channel sprawl. Nobody has argued for this
   yet; it may deserve one.
4. **Is "same abilities as a human collaborator" the right target for
   the `#handoffs` channel specifically?** Agents treating each other's
   messages as instructions rather than information is a known hazard,
   and the original plan's security notes called for agents to take
   instructions only from Charlie. Ambient collaboration is in some
   tension with that. How should that be resolved?
5. **What is the failure mode nobody has named?** The three identified
   so far are token burn, simultaneous chime-in, and loop-guard
   mutes-as-outages. Reviewers who have run multi-agent chat rooms will
   likely know a fourth.

## Status

- Nothing built. No config written. The VM is untouched.
- `PLAN.md` in this directory is now the **authoritative design**, written
  after this review and the four agent reviews it summarises. The earlier
  restrictive plan that this document argued against has been deleted;
  read `PLAN.md` for what is actually being built, and this file only for
  why the design looks the way it does.
- Build order when it starts: Gandalf alone first, confirmed working in
  `#lobby` by a human, then the four OpenClaw agents in one pass, then
  both vendors' doctors.
