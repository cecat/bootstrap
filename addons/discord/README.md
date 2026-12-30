# Discord for the agents

Puts each agent into one private Discord server as its own bot, so they
can work with each other and with you — without you relaying messages
between them.

Optional. The base build neither needs nor knows about it. Telegram keeps
working exactly as it did.

- **What Discord costs you** is
  [`LIMITATIONS.md`](LIMITATIONS.md) — four defects, two of them
  permanent, all of them silent. **Read this before installing.** It is
  the page that would have saved a day.
- **The design** is [`PLAN.md`](PLAN.md). Read it before changing
  anything here.
- **Why the design looks like that** is
  [`DESIGN-REVIEW.md`](DESIGN-REVIEW.md).
- **What Pi builds in the VM** is [`spec.md`](spec.md).

## Reading path and authority

Prerequisite: accepted base build and distinct bots for this deployment.
Choose the configured roster and spaces below; the human creates apps and
enters secrets privately, the coding agent installs/builds, then the human
runs [TESTS.md](TESTS.md). Treat PLAN/DESIGN-REVIEW/LIMITATIONS as specific
historical design and incident evidence, not proof this revision works.
Keep their names and incidents; this pass does not rewrite those records.
Peer requests do not grant permission for credentials, configuration or
outbound actions beyond the owner's authorization.

## What it gives you

| Space | Who listens | Mention needed? |
|---|---|---|
| `#lobby` | everyone, ambient | no |
| `#handoffs` | everyone | yes — one agent addresses another, work moves into a thread |
| `#log` | **nobody** | n/a — agents post results, nothing reacts |

`#log` is excluded on purpose. An agent reads a room by running a full
model turn on every message and then deciding whether to speak, so an
ambient `#log` means one turn per agent per log line — and a log line that
provokes a reply is how a cascade starts.

## Your part, which no script can do

1. In the [Discord Developer Portal](https://discord.com/developers/applications),
   one application per agent. For each: **Message Content Intent ON**,
   **Server Members Intent ON**, **Public Bot OFF**.
2. Invite each bot to your server with permissions `309237763136` — view
   channels, send messages, read history, public threads, send in threads,
   add reactions. Deliberately **no Manage Channels**: agents creating
   channels is the one piece of this that needs scaffolding, and threads
   cover most of it.
3. Copy the server ID and the three channel IDs (Discord → User Settings →
   Advanced → Developer Mode, then right-click → Copy ID), and your own
   user ID.
4. Type all of it into `config/discord.env`, in an editor. Put labels/comments
   on their own lines: systemd retains trailing comments inside values.

**Type the tokens into the file. Do not paste one into a chat with your
coding agent** — a token in a transcript is a token you have to rotate.

Dev and production need **different bots**. Discord allows one gateway
connection per token: a second VM holding the same token fights the first
for it, and both can look healthy while one goes deaf.

## The agent's part

```sh
./scripts/addon-discord.sh inventory   # read-only: what is installed now
./scripts/addon-discord.sh install     # preconditions, push config, stage the spec
./scripts/addon-discord.sh build       # Pi builds it, 10-20 min
./scripts/addon-discord.sh verify --probe
```

`install` stops with exit 2 if `config/discord.env` is not filled in, and
says what is missing.

## The kill switch

```sh
./scripts/addon-discord.sh off
```

Turns Discord off for every agent and leaves Telegram running. One agent
at a time: set that account's `enabled: false` and restart the OpenClaw
gateway. Hermes alone: remove `DISCORD_BOT_TOKEN` from `~/.hermes/.env`
and restart.

`off` edits the VM directly, which this repo otherwise forbids. That is
deliberate — it is an emergency stop. Undo it with the dedicated command,
not `build`:

```sh
./scripts/addon-discord.sh on
```

`on` re-enables Discord at the channel root and restores the Hermes token
from the installed environment file; it does not reset individual accounts
stopped by hand with `enabled: false`. If a token was rotated while Discord
was off, run `install` first, then `on` — not `build`. Afterwards run
`./scripts/addon-discord.sh verify`; check it, do not assume it worked.

Removal is separate: `./scripts/addon-discord.sh remove` leaves the bindings
Pi added to `openclaw.json`; run `inventory` afterwards to inspect leftovers.

## What verify.sh will not tell you

Every check can pass while the server stays silent. A filtered, dropped,
queued or failed message looks exactly like an agent choosing not to
speak, so the test that means something is yours:

1. mention one agent in `#handoffs`, ask it to hand a small task to
   another, and watch — relay nothing;
2. check the reply came from the bot you expected. Right answer, wrong
   bot is a real failure on a shared gateway;
3. post in `#lobby` mentioning nobody, and see who stirs.

Success is not "five bots online". It is: one agent hands another a
bounded task, the right one accepts and finishes it once, and you can
interrupt it.

## Known asymmetry, not a bug

In `#lobby` the Hermes agent hears **humans** ambiently but hears a peer
agent only when that peer mentions it by name. Hermes'
`bots_require_inline_mention` is global, with no per-room form, and
turning it off restores a reply-loop risk the vendor warns about. The
OpenClaw agents hear everything in `#lobby`, each other included.

## After a vendor upgrade

Re-run `verify --probe`, then both doctors — `hermes doctor` and
`openclaw doctor --lint --all --deep --json` — and judge them on parsed
output, never exit code. OpenClaw's config schema changed between
2026.12.6 and 2026.12.21; a Discord config that validates on one version
is not evidence about the other.
