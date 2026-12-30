# The tests a human has to run

`verify.sh` proves the config is right and the sockets are up. It cannot
prove a message gets from a keyboard to a model and back. These are the
tests that do, and nothing automates them on purpose — an automated
version that passes teaches everyone to stop looking.

## Map examples to your configured roster

`claw1`, `claw2` and `hermes1` below mean your first OpenClaw, second
OpenClaw and Hermes agent. Substitute configured names and their matching
bots; repeat Telegram acceptance for every configured agent. Keep any
model-specific example distinct from a required roster/model choice.
The existing test rows and historical cases below are unchanged.

## Why this is not a script

It is a fair question and the answer is specific, not a preference.

A script can only act as a **bot**, and every test here turns on a
**human** being the sender. On Telegram the Bot API cannot message
another bot and cannot act as a user, so scripting your side means
standing up a Telegram user session (MTProto) — a new credential, living
in the VM, to generate test traffic. On Discord the sender allowlists are
keyed to your user ID; a script with a bot token posts as that bot, and
posting as you would need a user token, which is a self-bot and against
Discord's terms.

So the scriptable version tests a different path from the one that
matters. It would also be the kind of check this repo argues against: the
end-of-build Telegram test is manual on purpose, because "a person
messaging a bot during setup finds the problem while they are paying
attention; an automated check that passes teaches them to stop looking."

Ten enumerated tests for the example roster, about five minutes. In the handoff tests the agents
do the work — you type one line and watch.

---

Run them **in this order**. Telegram first: it is the regression check,
and if Discord broke it you want to know before you spend time reading a
Discord room.

**Before you start**, note the time. Afterwards:

```sh
./scripts/addon-discord.sh trace 20
```

That prints what both gateways did with the last twenty minutes of
Discord traffic. **Use it for every "nobody answered"** — an ambient
agent is allowed to read a message and stay silent, so a quiet room and a
dropped message look identical from a chair. The log tells them apart.

---

## Part 1 — Telegram still works (3 tests)

One DM to each bot. Anything that makes it fetch a page exercises the
whole path at once: inbound, the allowlist, the model through Argo, the
web tool through squid, and the reply.

| # | DM this bot | Type | Expect |
|---|---|---|---|
| T1 | claw1's bot | `fetch tpc.dev and quote one sentence` | a sentence from the page |
| T2 | claw2's bot | `fetch tpc.dev and quote one sentence` | a sentence; this agent is on a **non-Claude** model on purpose |
| T3 | hermes1's bot | `fetch tpc.dev and quote one sentence` | a sentence |

A failure here is a regression from today's work, and the kill switch
(`./scripts/addon-discord.sh off`) puts Telegram back on its own.

---

## Part 2 — Discord, one agent at a time (3 tests)

In **`#lobby`**. Mention one bot per message and wait for each before
sending the next.

| # | In `#lobby`, type | Expect |
|---|---|---|
| D1 | `@Claw1 hello` | a reply **from Claw1** |
| D2 | `@Claw2 hello` | a reply **from Claw2** |
| D3 | `@Hermes1 hello` | a reply **from Hermes1** |

**Check the name on the reply, not just that one arrived.** Right answer
from the wrong bot is a real failure on a shared gateway, and it is the
specific thing per-account bindings exist to prevent. It reads as success
if you are not looking.

No thread should appear in `#lobby`. If one does, Hermes' auto-threading
is reaching a channel it should not.

---

## Part 3 — Ambient (1 test)

In **`#lobby`**, mentioning nobody:

> `no mention here — who can see this?`

**This test cannot fail from silence.** The OpenClaw agents read
unmentioned chatter as quiet context and speak only if they decide to; a
model choosing not to answer is working as designed. What you are looking
for is whether *anyone* stirs, and then `trace` tells you whether the
others received it at all.

Expect: Hermes answers (ambient for humans in `#lobby`). claw1 and claw2
may or may not — either is correct behaviour.

---

## Part 4 — The one that matters: agent to agent (2 tests)

> **Pick the bot from the autocomplete list — and pick the right entry.**
>
> Two different mistakes drop a message here with `reason: no-mention`,
> no acknowledgement, and an agent that looks like it is ignoring you.
> Both were hit on 2026-12-27.
>
> 1. **Typing the name out.** A typed `@claw1` carries no mention object.
>    The owner reports it renders *identically* to a real mention — same
>    colour, same characters.
> 2. **Picking the role instead of the bot.** Inviting a bot makes Discord
>    create a managed role with the same name, so the popup offers *two*
>    entries per agent. The role row has no avatar and no `APP` badge; the
>    bot row has both. Picking the role sends `<@&ROLE_ID>`, which is not a
>    mention of the bot, and both gateways correctly ignore it.
>
> Neither shows up in `#lobby`, where no mention is required. Both fail
> silently in `#handoffs`.
>
> If something here gets no reply, check this first, then `trace`. To see
> which mistake it was, ask an agent in `#lobby` to show the **raw content**
> of the message: `<@ID>` is the bot, `<@&ID>` is the role.

This is the whole point. **Relay nothing.** If you find yourself copying
one agent's words to another, the build has failed at its actual goal.

In **`#handoffs`**:

| # | Type | Expect |
|---|---|---|
| H1 | `@Claw1 ask @Claw2 for a haiku about squid and post it here` | Claw1 accepts, addresses Claw2, Claw2 answers, the haiku lands. **Hermes1 stays silent** — `ignoreOtherMentions` is on here, so a request aimed at one agent should not pull in the others. |
| H2 | `@Claw2 ask @Hermes1 for a haiku about proxies and post it here` | the same, in the other direction, with the Hermes agent as the **recipient** |

H2 is the sharper test. Hermes admits a peer bot only when that peer puts
a literal `@Hermes1` in the message — so this fails if Claw2 paraphrases
instead of mentioning. That is the known asymmetry, not a defect, but it
is the most likely thing to look broken.

Watch for work happening **twice**, and for a thread opening per task.

---

## Part 5 — The negative (1 test)

In **`#log`**, type anything:

> `test`

**Expect complete silence from all three agents.** `#log` is deliberately
absent from every inbound channel map, so that agents can post results
there without anything reacting to them.

If an agent answers in `#log`, stop and say so: a channel map has a
wildcard in it, and ambient `#log` means every agent spends a model turn
on every log line.

---

## What to report back

For each test: did anything answer, **which bot** answered, and how long
it took. Then the `trace` output for anything that stayed quiet.

"It worked" is not enough on its own here — the failure this design is
most exposed to is the right answer arriving from the wrong agent.
