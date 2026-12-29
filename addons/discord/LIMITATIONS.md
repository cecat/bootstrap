# What Discord costs you

**Read this before installing the Discord add-on.** It is not a
troubleshooting page. It is the set of defects you cannot fix, written down
so that you choose Discord knowing what you are choosing.

Every defect here was hit in a real build on 2026-12-27, not imagined. Each
one is classified as **design** or **bug**, and each says whether any
configuration — Discord's, OpenClaw's or Hermes' — can remove it.

**The common shape, and the reason this page exists:** every one of these
failures is *silent*. The message sends. It looks right. Nothing is logged
where a user would see it. An agent that never received your message is
indistinguishable, from the outside, from an agent that received it and
chose not to answer. If you take one thing from this page, take that.

---

## Summary

| # | Defect | Design or bug | Removable? |
|---|---|---|---|
| 1 | A typed `@name` is never a mention | **Design**, Discord | **No.** OpenClaw can sidestep it; Hermes cannot |
| 2 | The mention picker offers a decoy role per bot | **Design**, Discord | **No.** Can be made distinguishable, not removed |
| 3 | Hermes has no wake words on Discord | **Gap**, vendor | Only upstream |
| 4 | Dropped messages are invisible to the sender | **Design consequence** | Partly — after the fact |

---

## 1. A typed `@name` is never a mention

### What happens

You type `@LuoJi`. It looks like a mention. It sends. Nothing happens.

Discord transmits a user mention as `<@USER_ID>`, a role as `<@&ROLE_ID>`.
A typed string is literal text and carries no mention object. The
autocomplete picker is not a gatekeeper — it is the only thing in the
product that performs the name-to-ID lookup.

### Is this a bug?

**No. It is a deliberate design, and a defensible one.** Discord has never
published the rationale, but each leg of it is documented somewhere:

- The stored value is the ID; the *name* is rendered live from current
  profile data. Discord's Help Center states that a mention displays the
  target's current server nickname, "otherwise... their display name" — a
  stored name could not behave that way. So renames never break history.
- The API schema itself warns developers off names: `username` is
  documented as *"not unique across the platform"*, and the 2023 username
  migration guide says *"If your code references usernames instead of IDs,
  we recommend updating this approach."*
- Names are not unique and nicknames are free. If mentions resolved by
  text, setting your nickname to someone else's name would capture their
  mentions. ID-based mentions make that structurally impossible.
  *(This last connection is our reasoning; Discord does not state it.)*
- Discord measured the failure rate of name-matching: *"almost half of all
  friend requests fail to connect the user with the person they wanted."*

### Could it change?

**No signal that it will, and one that it won't.** A 2021 request for a
name-to-ID endpoint was closed by Discord staff with *"We have no plans to
allow querying explicitly via discord tag."* Current work moves the other
way: the Mention Suggestions feature matches **on-device** and Discord
states *"We don't look at your message content to make the match."*

`allowed_mentions` looks like it might help and cannot. It is documented as
validating *"against your permissions and the presence of said mentions in
the message, to avoid 'phantom' pings"*. It filters mentions already
present; it cannot create one from a name.

### What you can actually do

- **OpenClaw agents: `mentionPatterns` looks like the answer. We tried it
  and withdrew it.** On paper it is exact: OpenClaw's Discord page lists
  mention detection as "explicit bot mention, configured mention patterns,
  implicit reply-to-bot", and the match happens in OpenClaw's gateway where
  Discord's design is irrelevant. An earlier draft of this file called it
  *"the single highest-value configuration change available"*.

  It ran from 2026-12-27 to 2026-12-29 and never matched once. The value
  was stored double-escaped — `\\bluoji\\b`, a literal backslash followed
  by `b` rather than a word boundary — and two successive checks passed it,
  because both asked whether the pattern *contained* the agent's id, which
  the broken form does. Nobody noticed the feature was dead, because the
  room looks identical either way.

  It was removed rather than repaired. If you try it, **test it by typing a
  name in the room and watching**, not by reading config back: that is the
  only difference between the working and the broken form that you can see.
- **Hermes agents: nothing.** See defect 3.
- **Agent-to-agent prose works**, via `GET /guilds/{id}/members/search`
  ("returns... guild member objects whose username or nickname starts with
  a provided string"). An agent can accept "ask LuoJi to…" and emit a
  correct `<@id>` itself. Guild-scoped only — there is no global
  user-by-name lookup — which is fine here, since this add-on disables DMs.
- **A human can type `<@USER_ID>` by hand.** Correct, keyboard-only, and no
  answer at all to the usability complaint.

### Worth knowing

Discord's own user-facing formatting guide, *Markdown Text 101*, documents
bold, italics, headers, lists and masked links — **and never mentions the
mention syntax.** The format is written down only in the developer
reference. A normal user has no Discord-authored page that would tell them
a typed name is inert.

---

## 2. The mention picker offers a decoy role for every bot

### What happens

Inviting a bot with permissions creates a Discord-managed role carrying the
bot's name. Typing `@LuoJi` therefore offers **two near-identical rows**.
Pick the role and you send `<@&ROLE_ID>`, which does not address the bot,
and the gateway correctly ignores it.

This cost us a production test. Both handoffs were logged
`reason: no-mention` and read as an agent ignoring its owner. The raw
content settled it:

```
<@&1586461530663428116> ask <@1586441836007006301> to fetch ...
 ^^ role "LuoJi"            ^^ user Gandalf
```

**The diagnostic, which costs one message:** ask an agent in an ambient
channel to show the *raw content* of the message. `<@ID>` is the bot;
`<@&ID>` is the decoy.

### Is this a bug?

**It is a design decision, and an undocumented one.** Discord does not
document managed roles anywhere outside the one-line `managed` field in the
Role object. The OAuth2 bot-authorization page never mentions that a role
is created at all.

### Can the role be removed?

**No.** Deleting it returns error `50028 Invalid Role`. The feature request
to allow it is closed `wontfix`, with Discord staff stating:

> "we have no plans to allow managed roles to be deleted. there will also
> be deeper reliance on bot roles as bot permissions undergo changes down
> the road."

That is a commitment to keep these roles, not to disambiguate them. The
role is deleted only when the bot leaves the server.

### Can the decoy at least be made harmless?

Ranked by confidence. **None of these removes the second row.**

- **Rename the *application* in the Developer Portal** so it differs from
  the bot username — best supported option. A bot has two names and both
  are freely editable while unverified; the role tracks the application
  name, so this should persist where a manual role rename does not.
  *Medium-high confidence. Verified apps are locked.*
- **Give the bot a server nickname.** Makes the two rows read differently.
  *Medium confidence; Discord documents nothing about how the picker ranks
  user rows against role rows.*
- **Turn off "Allow anyone to @mention this role."** *Low confidence for
  the person who needs it.* Discord documents that the "Mention @everyone,
  @here, and All Roles" permission **bypasses** the unmentionable flag, and
  that a server owner "will always have access to everything." It may help
  ordinary members. **Untested here — five minutes settles it.**
- **Renaming the role by hand: do not.** The UI and API accept it, then
  Discord re-syncs the name back on re-authorization and reportedly on
  reconnect. It looks fixed and then silently is not — the exact failure
  class this page exists to eliminate.

### The real fix is on our side of the wire

A role's `tags.bot_id` is documented as *"the id of the bot this role
belongs to"*, so a mention of a bot's own managed role is unambiguously
identifiable with no guild or member lookup. The correct behaviour is to
treat it as a self-mention.

**Hermes has this in flight upstream** — issue #67869 and PR #67876 against
`NousResearch/hermes-agent`, matching only roles whose `tags.bot_id` equals
the current bot. *(Both verified to exist on 2026-12-27; the PR was open,
not merged. Do not build on it yet.)* No equivalent was found for OpenClaw.

---

## 3. Hermes has no wake words on Discord

Hermes supports regex wake words — `mention_patterns` — on Telegram, Slack,
WhatsApp, Photon and BlueBubbles. **Its Discord adapter has none.** This
was established by enumerating the adapter's entire environment table: 16
variables covering mention gating, threads, free-response channels, bot
admission, backfill and reply mode, with no pattern option among them.

**This is a vendor gap, not a Discord limitation**, and it is the reason
defect 1 is unfixable for Hermes agents specifically. The only lever is
`DISCORD_FREE_RESPONSE_CHANNELS`, which makes the agent answer *everything*
in a channel — unworkable in a room with five agents.

**Consequence:** in a mixed room, your OpenClaw agents can be reachable by
typed name and your Hermes agent cannot. Plan around the asymmetry.

### One thing to get right

Hermes documents a multi-bot footgun: by default, once it has joined a
thread it answers every subsequent message, so *"every other bot in the
thread also fires on every message, burning credits and spamming the
channel."* Set `discord.thread_require_mention: true`. **This add-on
already does.**

---

## 4. Dropped messages are invisible to the sender

Defects 1 and 2 would be minor annoyances if they announced themselves.
They do not. The gateway logs `reason: no-mention` where no user will see
it, and the channel shows nothing at all.

This is a design consequence rather than a defect anyone chose: the gateway
cannot distinguish "addressed to me, malformed" from "not addressed to me",
and a bot that replied to the second would be the spam problem mention
gating exists to prevent.

**What we do about it:**

- `./scripts/addon-discord.sh trace` reads both gateways' logs and prints
  dropped messages in full, with their reason. It is the first thing to run
  when an agent seems to be ignoring you. It is *post hoc* — it tells you
  what already failed.
- The raw-content question in defect 2 distinguishes the two causes.
- Nothing makes these failures loud in real time, and we have not found a
  way to. If you add one, it belongs here.

---

## So should you use Discord?

**What Discord genuinely gives you:** real channels, and threads that keep
a multi-agent handoff legible instead of interleaved. Both matter in a room
with five agents, and the alternatives are weaker at both.

**What it costs:** the two unfixable defects above are both in the single
most common user action — addressing an agent — and both fail silently.
They are survivable once known, which is what this page is for, and they
are brutal before that.

**If you are choosing a platform rather than inheriting one, note that
these are Discord-specific.** Telegram has no roles, so no decoy, and a
typed `@username` is parsed into a real mention; both vendors support wake
words there. Slack's mentions are ID-based like Discord's, but OpenClaw
supports more ways in — user-group mentions, reply-to-bot, thread
participation — and Hermes has `mention_patterns` there. Neither is proven
in this repo. **Do not read "Telegram or Slack would be safer" as fact; it
is an untested assumption, and so far the only room we have measured is
Discord's.**

---

## Sources

Discord: message formatting and role tags
(`docs.discord.com/developers/reference`, `.../topics/permissions`);
`allowed_mentions` (`.../resources/message`); member search and role
modification (`.../resources/guild`); OAuth2 bot authorization
(`.../topics/oauth2`); managed-role deletion refused,
`discord/discord-api-docs` issue 2052; name-to-ID lookup refused, issue
1574; username migration (`support-dev.discord.com`, article 13667755828631
and `discord.com/blog/usernames`); mention permissions and suppression
(`support.discord.com`, article 360039176412); owner permissions (article
206029707); Mention Suggestions FAQ (article 35692242798743).

OpenClaw: `docs.openclaw.ai/channels/discord/access-control`,
`/channels/ambient-room-events`, `/gateway/config-channels/mention-gating-and-history`.

Hermes: `hermes-agent.nousresearch.com/docs/llms-full.txt`; upstream issue
67869 and PR 67876.

*Written 2026-12-27 against OpenClaw 2026.12.21 and Hermes Agent v1.1.1.
Claims marked as reasoning or untested are exactly that — check them before
relying on them.*
