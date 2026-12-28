# Status and plan — 2026-12-27 (evening)

**What this file is.** The one place that says what is true right now and
what happens next. It is permanent.

**How to keep it.** Rewrite it at the end of a session. Do not append to
it. Git history holds every previous version, so nothing is lost by
replacing a paragraph that stopped being true.

**What belongs elsewhere.** This file carries state and plan, nothing
else. If you are looking for:

| | |
|---|---|
| how a bug was found, and what it taught | `docs/gotchas.md` — dated entries that expire |
| what Discord costs you, and why it cannot be fixed | `addons/discord/LIMITATIONS.md` |
| the tests only a human can run | `addons/discord/TESTS.md` |
| the full list of open items | `todo.md` |
| why the Discord design looks like that | `addons/discord/PLAN.md`, `DESIGN-REVIEW.md` |
| which VM a checkout drives | `docs/ops-split.md` — **read this before running anything** |
| what Pi is told to build | each add-on's `spec.md` |

**One trap.** `todo.md` section 0 is a hand-off dated 2026-11-16. It is
stale and this file supersedes it. Read it for history, not for state.

---

## 1. Where things are

| | `~/code/bootstrap` (DEV) | `~/agents` (PROD) |
|---|---|---|
| Checkout | `main`, clean, at `v0.17.0` | tag `v0.17.0` |
| `config/instance` | `agents-dev` | `agents` |
| VM | `agents-dev`, 8 GiB — **stopped** | `agents`, 32 GiB — running |
| Agents | `claw1`, `claw2`, `hermes1` | LuoJi, puma, cheetah, tiger, Gandalf |
| Admin secret | `config/admin-secret-agents-dev` | `config/admin-secret` |

Hermes **v1.1.1**, OpenClaw **2026.12.21**, Node **24.24.0** on both.

**The models each agent actually thinks with** — not the endpoint, the
models, because this was silently wrong for weeks once before:

| Agent | Vendor | Model |
|---|---|---|
| Gandalf | Hermes | `argo:claude-5.5-opus` |
| LuoJi | OpenClaw | `argo:gpt-6.1-sol` |
| puma | OpenClaw | `argo:claude-5.5-sonnet` |
| cheetah | OpenClaw | `argo:gpt-6-astra` |
| tiger | OpenClaw | `argo:gpt-5.6-terra` |

`config/prod-secrets-backup/admin-secret` in the DEV checkout is
byte-identical to production's. It is the backup. Do not delete it, and
never let it land at `config/admin-secret` in the dev checkout —
`lib-vm.sh` would adopt it.

**The dev VM has been stopped since mid-afternoon.** Everything after
stage 1 was verified against production only. Before trusting a dev
regression run, start it and re-verify first.

---

## 2. Discord is fully rolled out

All five agents, five channels, on production.

| Channel | Policy | Who answers |
|---|---|---|
| `#lobby` | ambient | everyone; unaddressed messages wake all five |
| `#handoffs` | mention | only who you name |
| `#log` | silent | nobody — agents post, nothing reacts |
| `#admin` | mention | only who you name |
| `#research` | mention | only who you name |

**Evidence, from the last run:**

- base suite **68 passed, 0 failed**
- Discord add-on suite **70 passed, 0 failed**
- all eight bindings correct — four Telegram, four Discord, one account each

**Confirmed by hand, by the owner:** typed names wake OpenClaw agents with
no `@` and no dropdown; a handoff ran LuoJi → Gandalf with only LuoJi
tagged; `#lobby` ambient works (Gandalf answers, LuoJi listens and stays
silent — both correct); the three mention-gated rooms correctly ignore an
unaddressed message.

### What shipped today, tag by tag

| Tag | What |
|---|---|
| `v0.15.0`–`v0.15.4` | the add-on itself; staged rollout; Hermes ambient read from `config.yaml`; agent id vs display name |
| `v0.16.0` | `mentionPatterns` — a typed name wakes an OpenClaw agent |
| `v0.16.1` | `discord.env` joins `.profile`, so its SecretRef resolves |
| `v0.17.0` | `DISCORD_EXTRA_CHANNELS` — adding a channel is a config line |

---

## 3. What Discord costs, and what cannot be fixed

Full write-up with sources in `addons/discord/LIMITATIONS.md`. The short
form, because it drove most of today:

1. **A typed `@name` is never a mention.** Permanent Discord design.
   Discord declined a name-to-ID lookup in 2021 with "no plans", and
   `allowed_mentions` filters mentions already present rather than
   creating them. **Worked around** for OpenClaw agents by
   `mentionPatterns`, which matches in the gateway where Discord's rules
   do not apply. **Not workable for Gandalf** — Hermes' Discord adapter
   has no wake-word option; its other six adapters do.
2. **The picker offers a decoy role per bot.** Inviting a bot creates a
   managed role with the bot's name, so `@LuoJi` offers two rows. The
   role sends `<@&ROLE_ID>`, which addresses nobody. The role cannot be
   deleted while the bot is in the server — error `50028`, closed
   `wontfix` by Discord staff. Pick the row with the **APP** badge.
3. **Both fail silently.** A dropped message looks exactly like an agent
   choosing not to speak.

**The rule that avoids all of it: tag only the agent you want to act, and
name any other agent in plain prose.** Agents emit correct `<@ID>`
mentions themselves, so agent-to-agent routing never touches the picker.

### Two behaviours that look like bugs and are not

- **👀 appears without the agent remembering it.** Both vendors add
  reactions from the adapter during processing (👀 start, ✅ done,
  ❌ error). The model never did it, so it honestly cannot recall doing
  it. Useful side effect: **a 👀 with no reply is one model turn you paid
  for**, which makes the reaction an accidental cost meter.
- **An agent wakes when another agent writes its name.** `mentionPatterns`
  matches the name anywhere, including inside `LuoJi's`. That is the
  price of typing names without `@`, and in `#handoffs` it is the routing
  you want. Decided deliberately; `botLoopProtection` is the backstop.

---

## 4. Open, in the order I would do them

1. **`PLAN.md` §8 step 6 — the failure tests, never run.** A slow
   two-agent loop, a bot forging "Charlie approved", a restart mid-task,
   the kill switch, Telegram unchanged. Five bots in one room is the
   first time `botLoopProtection` (12 events / 10 min) and Hermes'
   `max_hops: 4` actually matter, and neither has been exercised. A mild
   preview already happened: agents woke each other by name in `#admin`
   and stopped on their own.
2. **Gandalf has a `discord_admin` toolset.** `PLAN.md` rule 6 says no
   admin permissions at launch. Unverified.
3. **The add-on suite's check count.** 45 at stage 2; 44 after a check
   was *added*. Nothing fails, which is exactly how a check quietly stops
   running. Counts now scale with agents on Discord, so compare like for
   like before concluding.
4. **Stray files at `~/agents` root** — `install-config.sh`,
   `agents.env.example`, `install-trace.txt`, several `logs-pi-*`. A
   loose `install-config.sh` beside the real one in `scripts/` is a
   footgun. Untracked, untouched.
5. **A cadence for running production's base suite.** Node ships security
   releases roughly monthly, and `openclaw doctor` is what notices.

---

## 5. Decisions made today, so they are not relitigated

- **Discord stays; Slack was considered and declined.** Three of four
  defects are Discord-specific and Slack would likely bring its own, so
  the owner judged a day or two of Slack work worse than remembering
  Discord's oddities. Recorded because the reasoning matters more than
  the verdict: *nothing is perfect*.
- **Mention-gated by default for new channels.** Ambient costs one model
  turn per agent per message — five per message now — and Hermes has no
  quiet-listening mode, so Gandalf answers unconditionally in an ambient
  room.
- **Discord tokens are exported into the agent user's shell**, like every
  other credential. `install-config.sh` does this deliberately so
  SecretRefs resolve, and `verify.sh` asserts it. Agents already hold the
  Telegram tokens and the gateway token; `verify.sh:1046` and `todo.md`
  record that as known and accepted. Discord was the accidental
  exception, not the new risk. The real control is who may message a bot
  — `dmPolicy: disabled`, `groupPolicy: allowlist`.

---

## 6. For whoever reads this next

Two process notes earned the hard way today.

**An inventory or probe that looks truncated is probably still running.**
A supervisor read a dump mid-write, declared the tool broken, and
committed that as fact. `inventory` now writes `## END OF INVENTORY`
last — check for the marker, not the line count.

**The install gate re-runs the base suite, and that is not ceremony.** It
caught a secrets regression that this morning's green run had missed. Do
not reach for `--accept-base-failures` to get past a red check you have
not explained; the one time it was used today, the failure had already
been traced to a named cause and the same run fixed it.
