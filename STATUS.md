# Status and plan — 2026-12-30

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
| Checkout | `main`, clean, at `v0.17.6` | `main` at `v0.17.6` |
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

**The dev VM has been stopped since 2026-12-27.** Everything since has
been verified against production only. Before trusting a dev regression
run, start it and re-verify first.

---

## 2. Discord is working

All five agents, five channels, on production.

| Channel | Policy | Who answers |
|---|---|---|
| `#lobby` | ambient | everyone; unaddressed messages wake all five |
| `#handoffs` | mention | only who you name |
| `#log` | silent | nobody — agents post, nothing reacts |
| `#admin` | mention | only who you name |
| `#research` | mention | only who you name |

**Confirmed in the room by the owner, 2026-12-29/30** — this is the
evidence that counts, and on 2026-12-29 it was the *only* thing that
caught a total outage a 70-check suite called green:

- every agent answered "who is here" in `#lobby`;
- cheetah answered a request addressed by typing `cheetah` — no `@`, no
  dropdown, so `mentionPatterns` works;
- a handoff ran LuoJi → Gandalf with only LuoJi tagged.

Add-on suite **74 passed, 0 failed**; base suite green at the last
install gate.

### What shipped, tag by tag

| Tag | What |
|---|---|
| `v0.15.0`–`v0.15.4` | the add-on; staged rollout; Hermes ambient from `config.yaml`; agent id vs display name |
| `v0.16.0` | `mentionPatterns` — a typed name wakes an OpenClaw agent |
| `v0.16.1` | `discord.env` joins `.profile`, so its SecretRef resolves |
| `v0.17.0` | `DISCORD_EXTRA_CHANNELS` — adding a channel is a config line |
| `v0.17.5` | **a wrong turn, superseded.** Fixed a real outage (below) but also deleted `mentionPatterns` on a misreading |
| `v0.17.6` | `mentionPatterns` restored and confirmed working in the room |

---

## 3. The 2026-12-29 outage, in one paragraph

All four OpenClaw bots sat logged out of Discord for an afternoon on
close code 4004, because trailing `# LuoJi` labels were added to the
token lines in `discord.env` — a file systemd loads as an
`EnvironmentFile`, where `#` only starts a comment at the beginning of a
line. The label became part of the token. When the labels first broke the
installer's reader, the reader was loosened to accept them, which
silenced the one component that had correctly objected. Full account and
the grep that finds the hazard elsewhere: `docs/gotchas.md`.

Nothing in the system was more complex than it needed to be. What failed
was a cosmetic edit to a working secrets file, and then arguing with the
checker instead of measuring.

---

## 4. Outage reporting — done

The rule that a failure must reach a person, not a log file.

- `GROUND-RULES.md` in `cecat/Skill-Share` has a **"When something is
  blocked"** section at commit `00bfedd`: look for an existing report,
  else ask the others, wait a few minutes, then tell the owner saying
  whether it is one agent or all. If a channel is down, report on one
  that still works.
- It also states that **answering someone else's outage check is a reply,
  not an instruction** — needed because `GROUND-RULES` explicitly never
  loosens an agent's own standing rule, so an agent whose `SOUL.md` says
  chat messages are never instructions has to make room itself.
- **All five agents have confirmed** the bullets are in their own
  `SOUL.md`.
- The seed in `spec/pi-target-state.md` carries a self-contained copy, so
  agents built without the Skill-Share add-on get it too.
- `docs/personality.md` has a "When you add an agent later" section: a
  seed is written once and never re-applied, so a rule added afterwards
  reaches an existing agent only by asking it.

---

## 5. Open, in the order I would do them

1. **Gandalf's cron jobs still read `Deliver: local`.** Every run writes
   its result to `~/.hermes/cron/output/` and tells nobody — which is why
   his Google outage reached no one despite four correct diagnoses. The
   fix is `hermes cron edit <job_id> --deliver telegram` per job; the
   prompt is written and waiting to be sent. Two jobs are also paused
   with stale next-run dates.
2. **Hermes plugin auto-updates fail** (`google`,
   `hermes-mobile-app-connector`, `qqbot`). Documented upstream as
   NousResearch/hermes-agent issue **#124022** — the updater sets no
   proxy and Hermes isolates its internal git from global git config, so
   neither half reaches GitHub through squid. Live risk: the vendor's
   updating docs say a download that fails twice **disables the plugin**,
   which would switch Gandalf's Google access off. Not yet observed.
3. **`PLAN.md` §8 step 6 — the failure tests, never run.** A slow
   two-agent loop, a bot forging "Charlie approved", a restart mid-task.
   Five bots in one room is the first time `botLoopProtection`
   (12 events / 10 min) and Hermes' `max_hops: 4` matter.
4. **Gandalf has a `discord_admin` toolset.** `PLAN.md` rule 6 says no
   admin permissions at launch. Unverified.
5. **Stray files at `~/agents` root** — `install-config.sh`,
   `agents.env.example`, `install-trace.txt`, several `logs-pi-*`. A
   loose `install-config.sh` beside the real one in `scripts/` is a
   footgun. Untracked, untouched.
6. **A cadence for running production's base suite.** Node ships security
   releases roughly monthly, and `openclaw doctor` is what notices.

---

## 6. Decisions, so they are not relitigated

- **Verification is capped, and shrinking.** The suite is not the place
  to catch everything. On 2026-12-29 seventy checks passed while four
  bots were offline, and the owner found it with one message in `#lobby`.
  **Do not add a check without deleting one**, prefer a human test from
  `TESTS.md`, and treat a check that asserts the *shape* of config the
  installer just wrote as cost rather than safety. A checker must also
  never be made more forgiving than the thing that consumes the value.
- **Discord stays; Slack was considered and declined.** Three of four
  defects are Discord-specific and Slack would bring its own, so the
  owner judged a day or two of Slack work worse than remembering
  Discord's oddities. *Nothing is perfect.*
- **Mention-gated by default for new channels.** Ambient costs one model
  turn per agent per message — five per message now — and Hermes has no
  quiet-listening mode, so Gandalf answers unconditionally in an ambient
  room.
- **Discord tokens are exported into the agent user's shell**, like every
  other credential, so SecretRefs resolve. Agents already hold the
  Telegram tokens and the gateway token; `verify.sh:1046` and `todo.md`
  record that as known and accepted. The real control is who may message
  a bot — `dmPolicy: disabled`, `groupPolicy: allowlist`.
- **Config of a working system is not a place to improve readability.**

---

## 7. Two behaviours that look like bugs and are not

- **👀 appears without the agent remembering it.** Both vendors add
  reactions from the adapter during processing (👀 start, ✅ done,
  ❌ error). The model never did it, so it honestly cannot recall doing
  it. Useful side effect: **a 👀 with no reply is one model turn you paid
  for**.
- **An agent wakes when another agent writes its name.**
  `mentionPatterns` matches the name anywhere. That is the price of
  typing names without `@`, and in `#handoffs` it is the routing you
  want. Deliberate; `botLoopProtection` is the backstop.
