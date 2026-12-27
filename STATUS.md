# Status and plan — 2026-12-27

**What this file is.** The one place that says what is true right now and
what happens next. It is permanent. It replaces `HANDOFF.md`, which told
you to delete it when the Discord work was done — a file nobody owns
rots, and deleting it just moves the rot to whatever gets written next.

**How to keep it.** Rewrite it at the end of a session. Do not append to
it. Git history holds every previous version, so nothing is lost by
replacing a paragraph that stopped being true.

**What belongs elsewhere.** This file carries state and plan, nothing
else. If you are looking for:

| | |
|---|---|
| how a bug was found, and what it taught | `docs/gotchas.md` — dated entries that expire |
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
| Branch | `main` | tag `v0.15.1` |
| `config/instance` | `agents-dev` | `agents` |
| VM | `agents-dev`, 8 GiB | `agents`, 32 GiB |
| Agents | `claw1`, `claw2`, `hermes1` | LuoJi, puma, cheetah, tiger, Gandalf |
| Admin secret | `config/admin-secret-agents-dev` | `config/admin-secret` |

`config/prod-secrets-backup/admin-secret` in the DEV checkout is
byte-identical to production's. It is the backup. Do not delete it, and
never let it land at `config/admin-secret` in the dev checkout —
`lib-vm.sh` would adopt it.

Both vendors match across dev and prod: Hermes **v1.1.1**, OpenClaw
**2026.12.21**, and now Node **24.24.0** on both.

An earlier version of this table said production sat at tag `v0.13.1`.
It did not: on 2026-12-27 it was on commit `12606be`, ahead of that
tag. Promotion is supposed to move it tag to tag, so something moved
it by commit and nobody wrote that down.

`main` is level with `origin/main` at `21dc78e`, which is the Discord
add-on. Everything is pushed. **Not yet tagged** — `v0.14.0` is still
the newest tag and predates this work.

Commits from this checkout now use `cecat@users.noreply.github.com`
(repo-local `user.email`, set 2026-12-27). History was deliberately not
rewritten: the earlier address is already on 235 public commits and in
GitHub's API, and a rewrite would break clones and invalidate the tags
for nothing.

---

## 2. What happened today: the Discord add-on, on dev only

**Production was not touched.** Nothing below has run against the
`agents` VM.

New files, all uncommitted:

```
scripts/addon-discord.sh          wrapper, so the add-on is on the existing allowlist
addons/discord/install.sh         inventory | install | build | verify | off | remove
addons/discord/spec.md            what Pi builds inside the VM
addons/discord/verify.sh          the checks
addons/discord/README.md          the human's part, and the kill switch
README.md                         one row added to the add-on table
```

`PLAN.md` and `DESIGN-REVIEW.md` in that directory predate today and were
not changed.

`./scripts/addon-discord.sh off` is the kill switch: Discord off for every
agent, Telegram untouched. It edits the VM directly, which this repo
otherwise forbids, because an emergency stop you have to compose under
pressure is not one. Re-running `build` restores config from the spec.

**Dev has three bots** — `hermes1`, `claw1`, `claw2`. Slots 3 and 4 in
`config/discord.env` are blank. Production's five agents and six Discord
applications are **not wired**.

Pi built it in about nine minutes. Its deliverable is
`~/agent-bootstrap/setup-discord.sh`, and it is idempotent: two runs,
zero changes, same gateway PIDs.

**Verify: 52 passed, 0 failed, 0 skipped** (`verify --probe`).

It first read 49/2, and **both failures were bugs in the add-on's own
`verify.sh`, not in the build** — worth recording, because both broke the
rule the same file quotes: assert behaviour, not appearance.

- One used jq's `//`, which is an *alternative* operator, not a
  null-coalesce: `false // "unset"` is `"unset"`. So `requireMention:
  false` — which **is** the ambient setting — reported as missing, and the
  suite failed a correct build. `#handoffs` passed only because its value
  is `true`. All ten call sites now go through a null-safe helper.
- The other matched "disabled" inside `Opus codec not found — voice
  channel playback disabled`, an unrelated warning. Worse, it asked
  `hermes gateway status`, which prints the systemd unit and a journal
  tail and reports **no per-adapter state at all**. It now reads the
  `discord connected` line from Hermes' own gateway log and checks for
  circuit-breaker lines separately.

---

## 3. Five corrections to `PLAN.md`, found against the installed versions

These matter most to whoever wrote that plan. In each case the plan was
reasonable and the installed software disagrees.

1. **`channels.discord.proxy` is mandatory, not optional.** The vendor is
   explicit: *"The WebSocket ignores proxy environment variables; set this
   key explicitly."* Without it the gateway never reaches Discord from
   inside the sandbox — and it fails by never becoming ready, not by
   raising an error.

2. **`allowBots` must be `true`, not `"mentions"`.** The installed schema
   has no `allowBots` on a guild or a channel entry; it exists only
   channel-wide. With `"mentions"` an agent cannot hear a peer that did
   not mention it, which is the whole purpose of an ambient `#lobby`.
   Mention gating does the narrowing in `#handoffs` instead.

3. **`unmentionedInbound` can be set per agent**
   (`agents.entries.<id>.groupChat`), so the plan's gateway-wide Telegram
   worry is avoidable for that key. `visibleReplies` genuinely is global —
   but this deployment's Telegram is DM-only, so no group-chat setting can
   reach it. Check that is still true before relying on it.

4. **Hermes ambient is `DISCORD_FREE_RESPONSE_CHANNELS`**, which is per
   channel — not the global `require_mention: false` the plan assumed.
   Two of the plan's open questions are now answered:
   `bots_require_inline_mention` has **no per-room form**, and
   `group_sessions_per_user` is gateway-wide across every platform.
   Neither can be scoped to Discord alone.

5. **Hermes' hop guard, not its rate guard, is the real limit on
   agent-to-agent work.** Installed: `gateway.bot_loop_guard` with
   `enabled: true`, `max_hops: 4`, `bot_replies_expect_reply: false`. A
   peer gets four bot messages through to the Hermes agent after Charlie's
   last message, and Hermes will not answer a bot that is answering its own
   reply. Left at the default deliberately — loosening it is Charlie's
   call, not an agent's. It bears directly on the goal that **Charlie is
   never the comms router**, because his message is what resets the count.

---

## 4. How it behaves, which is not always how you would expect

- **Known asymmetry, by design.** In `#lobby` the Hermes agent hears
  humans ambiently but hears a peer agent only when that peer mentions it
  by name. The OpenClaw agents hear everything there, each other included.
  This follows from item 4 above and is accepted, not an oversight.

- **Hermes posts into `#lobby` on every gateway restart.** Startup and
  shutdown notices, which come with `DISCORD_HOME_CHANNEL`. Each OpenClaw
  agent spends one model turn on each of them. Seen twice today. No
  setting to suppress it was found in the vendor docs; it has not been
  chased.

---

## 5. Pi's deviations from the spec

All four are reasonable and Pi disclosed every one of them itself.

- **It installed OpenClaw's Discord plugin** (`npm:@openclaw/discord@2026.12.21 --pin`).
  Only Telegram shipped with the build; the spec did not mention needing
  this.
- **It kept the Hermes token out of `argv`** by calling the vendor's own
  `set_config_value` from Python rather than `hermes config set <value>`.
- **It added a `~/.profile` block** that sources `discord.env` and exports
  only the token *names*, so a login shell can resolve the SecretRefs. The
  audit showed `unresolved=2` without it. No value is copied.
- **It put the Discord bindings before the Telegram ones**, because
  `setup.sh` rebuilds the array non-Telegram-first; appending would have
  made the two scripts reorder each other on every run.

---

## 6. Undiagnosed, and deliberately not guessed at

- ~~**`intents:content=limited`**~~ **Answered, by OpenClaw itself.** It
  says so in its own log at account startup:

  > `[claw1] Discord Message Content Intent is limited; bots under 100
  > servers can use it without verification.`

  It is informational, not a defect: an unverified bot under 100 servers
  gets Message Content without Discord's verification process, and
  OpenClaw prints the state whenever it is anything other than
  `enabled`. The value comes from Discord's data about the application,
  so no change to `openclaw.json` affects it. Pi could not find this
  because it reached for the docs; the answer was in the log it had
  already collected.

- **`REF_UNRESOLVED` for both Discord tokens appears in the OpenClaw log
  at 08:15:25**, seconds after the gateway started, saying the
  `*_DISCORD_BOT_TOKEN` environment variables were missing or empty.
  Both accounts are connected now and `verify --probe` reads `works,
  audit ok`, so whatever it was, it is not the current state. The likely
  reading is that it came from a CLI invocation in a login shell without
  the variables — which is the same thing that made Pi add the
  `~/.profile` block — and not from the gateway, which has them through
  its `EnvironmentFile` drop-in.

  **That is a reading, not a finding.** The thing it could also mean is a
  startup race in which the gateway comes up before its environment, and
  that distinction matters because it decides whether Discord survives a
  reboot. **Settle it with `./verify/verify.sh --reboot`** — which stops
  and restarts the VM, so it needs a human to agree first.
- **`openclaw doctor` reports "Plugin discord uses older OpenClaw APIs"**
  (`core/doctor/workspace-status`). Chased on 2026-12-27, and it is
  **real and persistent**, not a boot-time artefact — it reproduced on a
  second full run after the reboot. What is known:

  - the plugin is `discord` **2026.12.21**, `enabled`, trust
    `trusted-official` — the vendor's own, the same version string as
    the core;
  - the plugin's npm `latest` is **2026.12.22**, one day newer, but the
    vendor refuses to install a plugin onto an older host, so taking it
    means moving core too — and that breaks the dev/prod version parity
    established on 2026-12-26 on purpose;
  - it is a *warning*, not an error. Discord works: every message test
    passed with this finding present.

  **It makes the base suite read red on any VM with this add-on**, which
  is the thing that teaches people to stop reading red. `verify.sh`
  tolerates findings by checkId, and `workspace-status` is also the
  checkId for errored plugins and broken skills, so it cannot simply be
  added to `OC_DOCTOR_OK` without hiding real breakage later. **Open
  decision — see §8.**

- **`core/doctor/gateway-health: Gateway ended unexpectedly 1 time(s)`**
  is the reboot test of 2026-12-27, not a crash. It should age out. If
  it is still being reported days later, that assumption was wrong.

---

## 7. Still open, and needs a human

- **Node.js on production.** 24.22.2 lacks the 2026-12-09 security fixes
  and wants 24.24.0+. It is the only genuine vulnerability known on the
  box, and the only real failure in production's 68/1.

  **How it got there, traced 2026-12-27** (`./scripts/diag-node.sh`):
  `lima/agents.yaml` installs Node **22.x** as root, which is all Pi
  needs; then `setup.sh:67` runs **OpenClaw's installer**, which needs
  Node 24+, switches the apt source to `node_24.x` and upgrades. Both
  VMs show the same two events about eleven minutes apart. **This is not
  drift — it is a build-date snapshot that never ages.** Production
  froze at 24.22.2 on 2026-11-09; dev froze at 24.24.0 on 2026-12-26.
  Same code, seven weeks apart.

  **So the fix needs no repo change and no vendor reinstall.**
  Production's configured repo already offers 24.24.0 as the candidate:
  `apt-get install -y nodejs` inside a reopen window lands it exactly
  where dev already is, with both vendors and a full suite proving that
  version works.

  The window is the risk, not the upgrade. `install-config.sh --reopen`
  returns `sudo` to the agent user, and the egress lockdown is
  uid-scoped with root exempt, so a reopened VM does not confine an
  agent that becomes root. **Stop both gateways first**, so no one can
  prompt an agent while the door is open:

  1. stop the gateways (the bots go dark — tell anyone mid-conversation)
  2. `./scripts/install-config.sh --reopen`
  3. `apt-get install -y nodejs`
  4. `./scripts/finish-build.sh` — **it will report failures, and that is
     expected.** It always runs `verify.sh --models` (no skip flag), and
     the gateways are deliberately stopped, so every gateway check fails:
     `active=inactive`, `nothing on 127.0.0.1:18789`, both completions,
     the embedding probe, and `openclaw doctor`. Read its *egress phase*
     line instead — `runtime` means the sandbox is shut, which is this
     step's actual job. Starting the gateways first would fix the noise
     and reopen the exposure, which is the wrong trade.
  5. restart the gateways, then `./verify/verify.sh --models`. **This is
     the authoritative result**, not step 4's.

  **Done 2026-12-27.** Production is on **v24.24.0** and reads **73
  passed, 0 failed**. Dev and prod match again. On the first run step 4
  was mislabelled as a stop signal, which cost a confused pause with the
  sandbox open; hence the wording above.

  **What the exposure actually is** (looked up 2026-12-27, not assumed).
  The 2026-12-09 release fixed 17 CVEs, 4 High. None of the four match
  how this box uses Node: they need an HTTP/2 server using
  `respondWithFD()`, mTLS with `rejectUnauthorized: false`, TLS to
  bracketed IPv6 literals, or parsing user-supplied PEM keys. The
  gateway is loopback HTTP inside the VM and IPv6 is locked.

  The one that *would* have mattered here is **CVE-2026-111497**
  (critical, 9.2): an out-of-bounds heap write in the bundled Brotli
  decoder, reachable through compressed `fetch()` streams — which is
  exactly what agents do all day. It was fixed in **24.22.1**, and
  production runs 24.22.2, so it already has it.

  So this is worth doing and is not an emergency. An earlier version of
  this entry called it "the only genuine vulnerability on the box"
  without checking what it was; that was overstated.

  **And it was never undetected.** `openclaw doctor` reports it and
  `verify.sh` surfaces it. It went unread because production's suite
  was not run between the build and 2026-12-26. See §8 item 5.
- **`contacts.readonly` scope** is missing from the Google token. Fix is
  `./scripts/addon-google-hermes.sh auth --force`, which prints a consent
  URL only a browser can open. The agent runs it; the human clicks.
- **The base `setup.sh` creates the gateway drop-in directory
  group-writable** (plain `mkdir -p`), and OpenClaw's updater refuses to
  run against it (`SERVICE_DEFINITION_UNKNOWN: [unsafe-permissions]`).
  Today's add-on creates *its own* drop-in correctly (755/644), so the
  symptom is hidden on dev — the base bug is still there and every fresh
  VM will hit it.
- **Telegram regression test: PASSED, 2026-12-27.** All three dev agents
  (`claw1`, `claw2`, `hermes1`) were asked by hand to fetch `tpc.dev` and
  quote a sentence, and all three complied. Today's Discord work did not
  disturb Telegram.
- **Discord ambient test: PASSED, 2026-12-27.** An **unmentioned**
  `#lobby` message ("who is listening here? tell me your name") was
  answered by all three agents. That proves, behaviourally and not just
  in config: ambient works on both vendors; the OpenClaw agents can
  reach the room through the `message` tool, which a wrong tool profile
  would have silently prevented; and message content really is being
  delivered, which closes the `intents:content=limited` question. It
  also measures the cost dial: one `#lobby` message costs three model
  turns.

  **Each bot's self-reported name matched its Discord display name**, so
  every account routes to the agent it should. That is the per-account
  binding proven from the room rather than from config — and it is the
  failure that would otherwise read as success forever, since several
  bots feeding one agent gives a plausible answer every time. Worth
  having settled on three agents before production runs five.
- **Agent-to-agent handoff: PASSED, 2026-12-27.** In `#handoffs`, Charlie
  mentioned Claw1 and asked it to get a haiku from Claw2. Claw1 accepted,
  addressed Claw2 itself, Claw2 posted the haiku — and then a second one
  it had missed earlier — and Hermes1 correctly stayed out of it, which
  is `ignoreOtherMentions` doing its job. **Charlie relayed nothing.**
  That is the success criterion in `PLAN.md` §8, met on dev.

  It also settles a worry raised during the build: **agents do emit real
  Discord mentions.** Claw1's `@Claw2` resolved and woke Claw2, so the
  handoff path does not need `mentionPatterns` and no agent needs to
  know a peer's numeric ID. Claw1 described the gating accurately on its
  own: *"I'm only woken up when someone mentions me."*

- **The `@name` trap, for humans.** Two earlier attempts were dropped with
  `reason: no-mention` and no acknowledgement. The messages were
  structurally identical to the one that worked; the difference was that
  the working one picked the bot from Discord's autocomplete. A typed
  `@claw1` carries no mention object however it renders — and Charlie
  reports it renders *identically* to a real one, same colour, same
  characters. So in `#handoffs`, where a mention is required, a typed
  name fails silently and looks exactly like an agent ignoring you.
  **Why the client colours both the same is not established** and is not
  something this build can see.

  **Decided 2026-12-27: leave it.** Per-agent
  `agents.entries.<id>.groupChat.mentionPatterns` would make a typed
  `claw1` count, but it is not needed for the agents and it would cost
  something in `#lobby`, where an agent named in passing would start
  replying out loud instead of listening quietly. The autocomplete habit
  is the answer. Do not re-open this without a reason.

- **`#log` silence test: PASSED, 2026-12-27.** A message posted in `#log`
  drew no reply, and — the stronger evidence — **neither gateway log
  contains a single reference to that channel**. The message did not
  reach an agent and get declined; it never entered the pipeline. That
  is structural, not a model's discretion, so nothing posted there can
  provoke a reply or start a cascade.

  The contrast with `#handoffs` makes the mechanism visible: an
  unaddressed message there *does* arrive and is logged as skipped
  (`reason: no-mention`). `#log` produces no entry at all. Excluding a
  channel from the guild map is therefore cheaper than mention-gating
  it, not merely quieter.

- ~~The Discord message-level tests~~ **all passed.** Nothing automates
  it, and nothing should: mention an agent in `#lobby` and watch it
  answer; hand a task from one agent to another in `#handoffs` and relay
  nothing; check the reply came from the bot you expected. Right answer
  from the wrong bot is a real failure on a shared gateway, and every
  check in `verify.sh` can pass while the room stays silent.

**On `--accept-base-failures`.** `addon-discord.sh install` refuses to run
onto a failing base build. The dev VM has a standing failure — `hermes
doctor` reporting a wedged `loginctl` and an uninitialised Skills Hub,
the 64/1 that is dev's documented normal — so the flag exists to get past
exactly that. It names the failing checks before it proceeds. It must not
be used to make a red suite go away: that is how a real regression gets
inherited by the next add-on and blamed on it.

---

## 8. Next, in order

1. ~~Fix the two `verify.sh` bugs and re-run.~~ Done: 52/0.
2. ~~The human message tests on dev.~~ **Done, all passed** — Telegram
   regression on three agents, ambient `#lobby`, per-account bindings,
   the agent-to-agent handoff with nobody relaying, and `#log` silence.
   `addons/discord/TESTS.md` is the script, and it is the one to re-run
   against production.
3. **Settle the `REF_UNRESOLVED` question with a reboot test** (§6).
4. ~~Commit and push the add-on.~~ Done: `21dc78e`. **Still to tag.**
5. **Give production's suite a cadence.** The Node finding was never
   undetected: `openclaw doctor` reports it and `verify.sh` surfaces it
   as the 68/1. It went unread because nobody ran production's suite
   between the 2026-11-09 build and 2026-12-26. An earlier draft of
   this file proposed adding a Node-floor check; that was withdrawn on
   2026-12-27 as duplicating the vendor's own doctor, which is the
   habit AGENTS.md warns about. The gap is when the suite runs, not
   what it checks. Node's current pace is roughly one security release
   a month, so monthly is the floor worth considering.
6. **Then production, and only then.** Six Discord applications, five
   agents, and `PLAN.md` §8's staged order — Gandalf alone, then one
   OpenClaw canary, then the other three. Dev skipped that and did all
   three in one pass, deliberately: dev agents are throwaway and its
   Telegram bots are dev-only. Production has neither excuse.
