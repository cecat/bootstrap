# Handoff — 2026-12-26 evening

Written at the end of a long session for the next one. **Delete this file
when the Discord add-on is built and verified**; a stale handoff is worse
than none, for the reason `.gitignore` gives about `REBUILD-RESULT*.md`.

The goal underneath all of this is still **Part E: five agents
collaborating in Discord**. Nothing of it has been built. Today was
spent clearing the ground, and the ground genuinely needed clearing.

---

## 1. Read these first, in this order

1. `docs/ops-split.md` — **two checkouts, one VM each.** Read before
   running anything. A session today lost an hour by not reading it.
2. `addons/discord/PLAN.md` — the authoritative Discord design (written
   by Claude Duet after four agent reviews).
3. `addons/discord/DESIGN-REVIEW.md` — why the design looks like that.

## 2. Where things are

| | `~/code/bootstrap` (DEV) | `~/agents` (PROD) |
|---|---|---|
| Branch | `main` | tag `v0.13.1` |
| `config/instance` | `agents-dev` | `agents` |
| VM | `agents-dev`, 8 GiB, built today | `agents`, 32 GiB |
| Agents | `claw1`, `claw2`, `hermes1` | LuoJi, puma, cheetah, tiger, Gandalf |
| Admin secret | `config/admin-secret-agents-dev` | `config/admin-secret` |

`config/prod-secrets-backup/admin-secret` in the DEV checkout is
byte-identical to production's. It is the backup. Do not delete it, and
never let it land at `config/admin-secret` in the dev checkout —
`lib-vm.sh` would adopt it.

Disk backup of production taken today: `~/agents-disk-backup` (12 GB,
17:00). Real restore path; `limactl snapshot` is not trustworthy here.

## 3. State as of tonight

**Both vendors upgraded on production, so dev and prod now match.**
That was the whole point — OpenClaw's config schema changed between the
two versions, so testing Discord on mismatched versions would have
proved nothing.

| | Was | Now |
|---|---|---|
| Hermes | v0.23.0 | **v1.1.1** |
| OpenClaw | 2026.12.6 | **2026.12.21** |

Both checkouts also run repo **v0.14.0** (prod promoted by tag; dev on
`main` at the same commit).

Production verify: **68 passed / 1 failed**. The single failure is
`openclaw doctor` — Node.js 24.22.2 lacks the 2026-12-09 security
fixes; it wants 24.24.0+. **Real, unfixed, needs root.** It is the only
genuine vulnerability known on the box.

Dev verify: 64 passed / 1 failed (`hermes doctor`, Skills Hub notice).

**Proven end to end, not merely configured:** completions on both
vendors (`verify.sh --models`), a live Google API call, and — by the
owner, by hand — every one of the five agents answering
`fetch https://tpc.dev and give me a random sentence` over Telegram
after its upgrade. That last one exercises inbound Telegram, the
allowlist, the model via Argo, the web tool through squid, and the
reply path. Nothing automated covers it.

The vendor **removed** `agents.defaults.compaction.model` in
2026.12.21, so compaction now runs on each agent's own model. Accepted
(Argo ~$2/M, no rate limits). `verify.sh` is version-aware about it.

Add-ons on production, all re-verified after the upgrades:
google-openclaw 24/0, skill-share 11/0, skill-share-openclaw 8/1 (the
Node warning), google-hermes 29/2 (see §5 and §6).

All five production Telegram bots connected; allowlist intact; secrets
audit clean.

## 4. Discord: what exists, what doesn't

**Done:** `addons/discord/` holds `PLAN.md`, `DESIGN-REVIEW.md` and
`discord.env.example`. `config/discord.env` exists in the DEV checkout
with real values for the three dev bots.

**Not done:** `spec.md`, `install.sh`, `verify.sh`,
`scripts/addon-discord.sh`, and the row in the top-level README's add-on
table. No VM has been touched for Discord.

**Dev Discord:** server `CeC-Agents-Dev`, channels `#lobby`,
`#handoffs`, `#log`. Bots Hermes1, Claw1, Claw2 — created, invited,
tokens in `config/discord.env`.

**Prod Discord:** server `CeC-Agents`, same three channels. Six bots
(Gandalf, LuoJi, Tiger, Puma, Cheetah, ClaudeDuet) created and invited;
their IDs and tokens are in `~/code/cec-agents-discord/tokens-secrets.md`
(mode 600, plain directory, not a git repo). **No Discord ID or token is
committed anywhere, deliberately** — this repo is meant to be cloned.

`PLAN.md` §8 gives the build order. Do steps 1–2, then **stop and show
the diff**. Note its step 3 says "Gandalf alone" — on dev that is
`hermes1`. Only two OpenClaw agents exist on dev (`claw1`, `claw2`),
which is deliberate: one account cannot prove that the right Discord
account reaches the right agent.

ClaudeDuet and orin-ts are out of scope.

## 5. Repo fixes — ALL FOUR DONE in v0.14.0

Kept here only so the reasoning survives; nothing below is outstanding.

1. **`verify.sh` refresh-token check** must exclude Hermes' own test
   tree. Hermes v1.1.1 ships `~/.hermes/hermes-agent/tests/`, and
   `test_browser_secret_exfil.py` and `test_redact_leak_shapes.py`
   contain fake tokens matching `1//[A-Za-z0-9_-]{20,}`. The check
   already excludes two earlier false alarms the same way. **Until this
   ships, google-hermes verify will fail on every run.**
2. **Compaction check must be version-aware** — pass when the installed
   OpenClaw has no such key, fail only when it has one and it is unset.
3. **`docs/updating.md`**: say to run every add-on's verify *before* an
   upgrade as well as after. Not doing so today meant the missing
   `contacts.readonly` scope could not be attributed.
4. **`docs/ops-split.md`**: "The Spark cannot reach GitHub itself" is
   false — `git push` from the Spark worked today.

**STILL OPEN — a genuine spec bug:** `setup.sh` creates the gateway drop-in
directory group-writable** (plain `mkdir -p`), and OpenClaw's updater
refuses to run against it (`SERVICE_DEFINITION_UNKNOWN:
[unsafe-permissions]`). Pi fixed it by hand on production
(`chmod go-w` on the directory and `env.conf`). Every fresh VM will hit
this on its first update.

## 6. Needs the human, not the agent

- **Node.js upgrade on production.** Needs root:
  `install-config.sh --reopen`, upgrade, `finish-build.sh`. During that
  window the agents can `sudo` while their bots are live. Deliberate
  decision, deliberately deferred.
- **`contacts.readonly` scope** is missing from the Google token. Fix is
  `./scripts/addon-google-hermes.sh auth --force`, which prints a
  consent URL only a browser can open. Agent runs it, human clicks.
  Unknown whether this predates today's upgrade.
- **Message a bot and watch it fetch a page.** Nothing automates it.
  Gandalf was confirmed working today after the Hermes upgrade.

## 7. Traps this session actually fell into

- **Do not run the dev checkout's `verify.sh` against the production
  VM.** Forcing `AGENTS_VM=agents` from `~/code/bootstrap` produced 12
  failures that were pure artefact (no valid admin secret for that VM →
  `vm_root` returns an error string that gets interpolated into every
  root-requiring check). Production was healthy the whole time. Run
  production's own suite from `~/agents`.
- **`grep` on `config/agents.env` leaked two live bot tokens** into the
  transcript, because an anchor pattern matched the token lines. They
  were production's puma and cheetah bots. Filter by key name, or print
  only the numeric bot-id prefix.
- **A credential is not rotated until the service has picked it up.**
  The rotated tokens sat correctly in `~/agents/config/agents.env` for
  three hours while puma and cheetah were 401-ing on Telegram, because
  nobody ran the apply. OpenClaw holds them as env *references*, so the
  fix was a gateway restart, not a config edit. Pi found this; nobody
  had asked it to look.
- **Pi was right and `verify.sh` was wrong**, twice. Four of six dev
  failures were suite bugs (`loginctl` timing out, `XDG_RUNTIME_DIR`
  never exported). Both now fixed in `main`. Measure before disbelieving
  Pi.
- **Auto mode blocks `pi-session.sh say` instructions that hand-patch
  production.** The user has since allowlisted `Bash(./scripts/pi-session.sh say *)`
  in `.claude/settings.local.json`. That is broad — it permits any
  instruction to Pi in either VM. Worth narrowing once Discord is done.

## 8. User preferences worth honouring

Charlie cannot copy text out of the terminal — write files for him
rather than handing him text to retype. He judges answers partly on
length: lead with the recommendation. He runs the privileged commands
himself (`limactl stop`/`delete` are denied to the agent); everything
else is the agent's job, and handing back a command the agent could have
run is the failure mode.
