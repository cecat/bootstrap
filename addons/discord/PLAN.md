# Discord add-on — the plan

> **SUPERSEDED, 2026-12-26.** This file documents a restrictive,
> mention-gated design that would have made Charlie a comms router
> between his own agents — the opposite of the stated goal. Read
> `DESIGN-REVIEW.md` first. The vendor findings below are still accurate
> and worth keeping; the design they serve is not.

Written 2026-12-26. Status: **planned, not built.** Nothing in the VM has
been touched and no config has been written.

This is Part E of the user's own `~/discord-setup-plan.md`: put Gandalf
(Hermes) and LuoJi, Puma, Cheetah and Tiger (OpenClaw) into a private
Discord server as five separate bots. Parts A–D of that plan host a
Discord MCP server on another machine so Claude Duet can join the same
server; **none of that is in scope here** and this add-on neither needs
nor touches it.

## If you read only this box

- This is an **add-on**, not part of the base build, for the same reason
  Signal is: it is a second chat channel, and Telegram is the only one
  the base build needs. The base neither knows nor is modified by it.
- **No Discord ID is committed.** The server ID, the user ID, the channel
  IDs and the six bot IDs all live in `config/discord.env`, which is
  gitignored. The spec and the installer read them as variables. This
  repo is cloned by other people; hardcoding one person's server into it
  would be wrong twice over.
- **Gandalf goes live alone first.** Four OpenClaw bots only after the
  user confirms Gandalf answers in `#lobby`.
- The two questions Part E asked have been answered from vendor
  documentation — see below. One of them had the polarity backwards.

## The two Part E questions, answered

**1. Does OpenClaw accept `"mentions"` for `allowBots` on Discord?**

Yes. `channels.discord.allowBots` takes `true`, `false` or `"mentions"`.

But the plan assumed this *enables* bot-to-bot traffic. On Discord it
does the opposite: OpenClaw's default is `true` — bot messages are
already admitted under the normal mention and access rules. `"mentions"`
is a **tightening**. Hermes is the reverse: `DISCORD_ALLOW_BOTS`
defaults to `"none"`, so there the setting is what turns it on at all.

Both vendors agree that a reply ping alone does not count as a mention.

**2. Do the allowed-user lists block mentions from the other bots?**

Different answers per vendor, and only one is certain.

- **OpenClaw: yes, expect them to block.** The guild `users: [...]` list
  is a *sender* allowlist, and a bot is a sender. With only the user's ID
  in it, agent-to-agent mentions in `#handoffs` should be denied. The fix
  is per-channel overrides, which the docs support directly: channel
  entries override guild values. `#lobby` keeps `users: [<user>]`;
  `#handoffs` gets the user plus the six bot IDs.
- **Hermes: probably not.** Its docs say a bot sender "is admitted only
  through that platform's `*_ALLOW_BOTS` setting", which reads as bot
  admission being governed by `DISCORD_ALLOW_BOTS` rather than by
  `DISCORD_ALLOWED_USERS`.

Neither has been observed. Both are cheap to test once Gandalf is live,
and `#handoffs` traffic is the thing that proves it. Treat the OpenClaw
case as the default assumption and verify rather than trust it.

## What the vendor docs changed about Part E

Read 2026-12-26 from `hermes-agent.nousresearch.com/docs/llms-full.txt`
and `docs.openclaw.ai/llms-full.txt`. Both domains Hermes publishes serve
an identical file.

**Hermes auto-threads by default.** `DISCORD_AUTO_THREAD=true` creates a
new thread for every mention in a text channel. In a six-bot lobby that
is unusable. Part E never mentions it. Set `DISCORD_NO_THREAD_CHANNELS`
to the lobby and handoffs IDs, or `auto_thread: false`.

**Most of Part E's Hermes settings are already the defaults.**
`DISCORD_REQUIRE_MENTION` is `true`, `DISCORD_ALLOW_BOTS` is `"none"`,
`bots_require_inline_mention` is `true`, `DISCORD_IGNORE_NO_MENTION` is
`true`. The real changes are the token, the allowed users, the allowed
channels, `ALLOW_BOTS=mentions`, `thread_require_mention: true` and the
no-thread channels.

**OpenClaw has `ignoreOtherMentions`**, which drops messages addressed to
another bot, including replies to another bot. That is precisely the
"each answers, and the others stay quiet" criterion in the user's done
list. Part E does not mention it. Set it on the guild.

**OpenClaw binds an account to an agent through `agents.bindings`**, not
through the channel block:

```json5
agents: {
  entries: { luoji: {}, puma: {}, cheetah: {}, tiger: {} },
  bindings: [
    { agentId: "luoji", match: { channel: "discord", accountId: "luoji" } },
    // …one per agent
  ],
}
```

This confirms the four-bots-one-gateway shape works. Without the
bindings, all four Discord accounts would feed the default agent.

**Adding one channel entry turns the guild's channel map into an
allowlist.** Any channel without an entry is denied. That is the
behaviour we want — lobby and handoffs only, `#log` excluded — but it
means the map must be complete, with no `"*"` wildcard.

**Both vendors support an explicit proxy**: `DISCORD_PROXY` for Hermes,
`channels.discord.proxy` for OpenClaw. This matters because the agents
sit behind the VM's squid, and an ignored proxy is exactly how the Signal
add-on was expected to break. Having a documented setting on both sides
is the good case.

**OpenClaw may need a longer READY timeout with four accounts.** The docs
warn that multi-account setups with startup staggering can exceed the
15-second startup wait; `OPENCLAW_DISCORD_READY_TIMEOUT_MS` raises it.
Do not pre-emptively set it — note it as the first thing to try if the
four accounts do not all come online.

## Egress

The runtime allowlist is no longer the boundary: `allowlist-runtime.conf`
says in its own header that everything on 80/443 is already reachable and
the file now names only non-standard ports. Discord's REST API and its
gateway WebSocket are both 443, so **no allowlist change is expected**.

Unverified: that squid passes `CONNECT` for the gateway WebSocket, and
that each agent's process actually has the proxy configured. The
installer's preflight should prove reachability from inside the VM rather
than assume it. If a change does turn out to be needed, it goes in the
committed allowlist, not by hand.

## What gets built

Modelled on `addons/signal/`.

| File | Purpose |
|---|---|
| `README.md` | What it does and how to run it. |
| `PLAN.md` | This file. |
| `spec.md` | What Pi builds. Short — it is a prompt. |
| `discord.env.example` | Every ID and token slot, documented, committed. |
| `install.sh` | Preflight, push config, stage for Pi. |
| `verify.sh` | Evidence, per vendor. |
| `../../scripts/addon-discord.sh` | Wrapper, so the existing permission allowlist covers it. |

Plus a row in the top-level `README.md` add-on table.

## Division of labour

**The user, because only a human can:** create the server, the bots and
the invites (done); paste the six tokens into `config/discord.env`; send
the test messages in `#lobby` and `#handoffs` and say what happened.

**The coding agent, because nothing stops it:** everything else —
writing the config, running the installer, driving Pi, reading the
doctors, diagnosing failures.

The six tokens are already in a file the user owns outside this repo.
Moving them into `config/discord.env` is not work that needs a human, so
offer to do it with a script that never prints a value; the user decides.

## Execution order

1. Write `config/discord.env` with every ID filled in and the token slots
   blank. Show the user the diff.
2. User supplies the tokens.
3. `install.sh` preflight: base build verifies, Discord reachable from
   the VM, no token in any committed file.
4. **Gandalf only.** Pi applies the Hermes half. Restart the gateway
   after the user says OK.
5. User messages Gandalf in `#lobby`. Stop here until that works.
6. The four OpenClaw accounts and their bindings, in one pass.
7. User mentions each of the five in turn in `#lobby`; the other four
   must stay silent. Then one agent-to-agent exchange in `#handoffs`.
8. `hermes doctor` and `openclaw doctor --lint --all --deep --json`.
   Judge on parsed output, never exit code.

## Risks, honestly

- **Five bots in one room is a loop risk**, and the loop guards differ:
  Hermes drops bot messages for 10 minutes after 20 in 5 minutes;
  OpenClaw suppresses a *pair* for 60 seconds after 20 in 60 seconds.
  Neither has been exercised here. `#log` being unreadable to every agent
  is the structural protection and matters more than either guard.
- **The `users` allowlist question above** could make `#handoffs` silently
  do nothing. Silence with no error is the failure mode this repo warns
  about; if handoffs are mute, that is the first place to look.
- **Restarting a gateway disturbs live Telegram conversations.** Both
  agents are reachable on Telegram today. Restart once, deliberately,
  after the user says OK.
- **Six tokens in one env file** is six credentials behind one
  `verify.sh` assertion. `plaintext=0, unresolved=0` must hold.

## Open questions

1. Does `#log` need any config at all, or is "no agent is configured to
   read it" sufficient? Current answer: sufficient, because the channel
   map is an allowlist and `#log` simply has no entry. No ID needed.
2. Should ClaudeDuet's bot ID go in the `#handoffs` sender allowlist now,
   even though Part D is deferred? Cheap to include, and the user's done
   list has Claude asking Gandalf something there. Recommend yes.
3. Do the OpenClaw agents already exist as four `agents.entries`, or does
   this add-on create them? Needs checking against the current VM before
   the spec is written.
