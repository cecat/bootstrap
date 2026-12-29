# Gotchas

**Audience: the coding agent supervising a build.** Not Pi. Pi reads
`spec/pi-target-state.md`, which describes the target state and nothing
else — every line added there makes Pi's context bigger and its job harder.
Things that went wrong once live here instead.

**Deletion rule.** Every entry is dated. **If a gotcha survives two clean
builds without mattering, delete it.** This file is allowed to shrink and is
expected to. The old repo had no deletion criterion, so nothing was ever
removed and the spec grew to 749 lines of accumulated apology. Do not
restart that ratchet.

Before adding an entry, ask: *is this a transient a supervisor should just
absorb?* Retry it, push back on Pi, work around it live. Only a repeatable
misunderstanding of the target earns a line here, and only a misunderstanding
of **what to build** belongs in the spec.

---

## A trailing `# label` in an env file is part of the value

**(2026-12-29) Four Discord bots went deaf and the 70-check suite stayed
green.** `discord.env` is loaded by `openclaw-gateway.service` through
systemd's `EnvironmentFile=`, which is **not a shell**. `systemd.exec`:
*"lines starting with ';' or '#' will be ignored"* — **starting with** —
and *"interior whitespace within the line is preserved verbatim."* So

```
OPENCLAW_DISCORD_BOT_TOKEN=xxxxx   # LuoJi
```

hands the gateway `xxxxx   # LuoJi`. Discord answers with gateway close
code **4004** (authentication failed) and a *terminal* disconnect: the bot
never retries, and from the room it is indistinguishable from an agent
choosing not to speak. `openclaw channels status` is where it shows:
`error:discord gateway fatal: Fatal gateway close code: 4004`.

Hermes was untouched because its Discord token lives in `~/.hermes/.env`,
and `cmd_on` sources that with the shell, which *does* strip the comment.
Two consumers, two parsers, one file format — that asymmetry is the trap.

**The part worth learning from is the verification, not the bug.** When
the labels broke `envval()`, the reader was changed to strip trailing
comments so the suite would pass. That made every host-side check more
forgiving than the thing it was checking, so the suite certified a system
that could not authenticate. A checker must parse a value the way its
*consumer* does; where they differ, the checker has to be the strict one.
`validate_config` now refuses an inline comment outright, and both
`envval()` readers take the value verbatim.

Find the same hazard anywhere else with:

```sh
grep -nE '^[A-Za-z_][A-Za-z0-9_]*=[^"]*[[:space:]]#' config/*.env
```

## `mentionPatterns` can be double-escaped and still look right

**(2026-12-29) Every agent had `"\\bluoji\\b"` instead of `"\bluoji\b"`.**
Two literal backslashes, so the regex matches a backslash followed by
`b` — it can never fire, and typed-name wake silently does nothing. The
check that was supposed to catch this asked whether the pattern *string
contained* the agent id, which is true of both the working and the broken
form. It now asks whether the pattern **matches a sentence naming the
agent**, which is a proxy for behaviour rather than appearance.

Read a stored pattern with `jq -r` (raw), not from a JSON dump: a dump
re-escapes, so a correct `\b` prints as `\\b` and the broken one as
`\\\\b`, and counting backslashes in the wrong view is how this was
missed twice.

## Discord's mention popup offers a decoy role for every agent

**(2026-12-27) A dropped `#handoffs` message is far more likely to be the
wrong autocomplete entry than a broken build.** Inviting a bot makes
Discord create a *managed role* with the bot's name, so typing `@LuoJi`
offers two near-identical entries. The role sends `<@&ROLE_ID>`; only the
bot user sends `<@USER_ID>`. Both gateways correctly ignore the first.

This cost a production stage-2 test. Both handoffs were logged
`reason: no-mention` and read as LuoJi ignoring its owner; Gandalf, tagged
correctly in the same message, answered and did the task itself, so the
handoff under test never ran at all.

**Diagnose it in one message**, without touching config: ask an agent in an
ambient channel to show the **raw content** of the message. That is how it
was settled here —
`<@&1586461530663428116> ask <@1586441836007006301> to fetch …`.

Do not reach for `mentionPatterns`. OpenClaw's `roles` key is a *sender*
allowlist and cannot make a role mention count as addressing the bot
(`docs.openclaw.ai/channels/discord/access-control`). Hermes documents the
same trap from the other side: *"select the bot user from the mention
popup, not the role with the same name."*

**I could not find vendor documentation** on whether the managed role can
be permanently renamed or made unmentionable to remove the ambiguity; one
community report says Discord re-syncs the role name to the app name. Treat
a rename as an experiment, not a fix.

## Hermes strips the bot's own mention before the model sees the message

**(2026-12-27) Gandalf cannot tell who else was tagged in a message it
receives.** The inbound text arrives with mention tokens removed, so
`@LuoJi ask @Gandalf to fetch X` reaches the model as `ask  to fetch X` —
a blank where a name should be. Gandalf filled the blank with itself and
did the task.

Reading thread history through its Discord tool *does* return raw mentions,
so the agent can recover the truth when asked to look. It will not do that
unprompted.

Consequence for `#handoffs`: a "tell A to ask B" instruction is unreliable
when B is Hermes and is tagged in the same message, because B is woken by
its own mention and sees no addressee. Tag only the agent you want to act.

## Telegram's "error flood" is a cosmetic log, not a broken channel

**(2026-12-04) `errors.log` with tens of thousands of lines is expected
here and does not mean the channel is down.** The user saw 30,307 lines
and reasonably read it as an emergency. It is one benign loop logged
twice per occurrence, and it recovers every time.

What happens, measured in squid's own log: Hermes' long-poll connections
to `api.telegram.org` fall into two populations — 108 healthy cycles at
~10.3s, and ~50 that stall at *exactly* 60s or 90s before failing with
`httpx.ConnectError`. Durations that cluster on round numbers are a
timeout, never natural variation; the same tell cracked the compression
bug the same morning. 58 reconnects in the errors log against 52 stalls
in the squid window is a 1:1 correlation.

Every one recovers: `scheduling reconnect` → `polling restarted` →
`polling recovered: getUpdates progressing (generation N)`, about five
times an hour, roughly 5 seconds each. The generation counter climbing
is the proof the channel is healthy, not evidence it is failing.

**What was ruled out.** Both agents having the same bot token (they
differ). A duplicate Hermes process (one). Squid imposing it (no timeout
directives in `squid.conf`; Squid 6.14 defaults). DNS-over-HTTPS
fallback discovery, which the vendor warns can be unhealthy (no DoH
destinations appear in the egress log at all).

**What is not yet known:** what sets the 60/90s boundary. Hermes
documents a 35-second `getUpdates` timeout, which matches neither, so
something between the adapter and Telegram is holding connections past
the poll length. Candidates not yet tested: `HERMES_TELEGRAM_HTTP_READ_TIMEOUT`
and friends (unset here, so library defaults apply), and an idle timeout
at the far end of the tunnel.

**Do not "fix" this by raising a timeout on a guess.** It costs the user
nothing today beyond log volume, and the disk question was checked:
`errors.log` is 2 MB since 2026-11-09, against `agent.log` rotating at
5 MB and 49 GB free. Not a disk risk at this rate.

## `getUpdates conflict` in the logs is usually verify.sh

**(2026-12-04) Before investigating a Telegram conflict error, check
whether you just ran the suite.** `verify.sh`'s polling probe takes the
very poll it measures, so running it against a live agent logs
`Conflict: terminated by other getUpdates request` in that agent's
journal. Four such errors on 2026-12-04 lined up exactly with three
verify runs minutes earlier.

The probe is already flagged in `todo.md` as informational and probably
worth deleting. Until it goes, read a conflict next to your own command
history before treating it as a defect.

## OpenClaw's "Heartbeat Respond failed" is harmless

**(2026-12-04) `heartbeat_respond is only accepted during a heartbeat
run` is the agent filing a routine "nothing to report" outside the
window that accepts it.** It reaches the user as a scary-looking
Telegram message. On 2026-12-04 LuoJi logged it at 11:17:21 with
`outcome: "no_change"` and sent a normal Telegram message two seconds
later.

Alongside it: `tools.profile (full) allowlist contains unknown entries
(heartbeat_respond)`. The tool is in the allowlist but is not one
OpenClaw registers there, so the allowlist entry does nothing. Tidy it
when something else is being changed in that config; it is not worth a
restart of its own.

## The sandbox was three holes wide and one check short

**Read the egress rules for what they allow, not for what they were
meant to allow.** (2026-11-14) Four things were wrong at once, all found
by reading `lima/agents.yaml` rather than by anything failing:

- **Squid allowed the model gateway's address on every port.**
  `http_access allow model_gw` matched an address, placed ahead of the
  port rules. Under user-mode networking that address is the host's own
  loopback — so the "single fixed host and port" in the README was every
  service the host binds to `127.0.0.1`. Measured: a request through
  squid to the host's port 22 connected. It is now an address *and* a
  port.
- **The agents had passwordless sudo.** Lima gives its user that, the
  agents run as that user, and the lockdown is a uid match that root is
  exempt from — `verify.sh` even used root as the control that proves
  it. Pi's own logs show it running `sudo -E HTTP_PROXY=...` to get
  round a block. A finished VM now has no sudo for the agent user.
- **No IPv6 rule at all**, and `fec0::/10` — QEMU's user-mode prefix —
  in neither private range. Latent on the Spark, whose guest has no IPv6
  address; it would not have been latent everywhere.
- **Port 53 was open to any address**, not to the resolvers.

**And the check that should have caught the first one had never run.**
"private network is DENIED by squid" printed SKIP on every recorded
build. The login shell exports `NO_PROXY` naming the host, curl honours
that over `--proxy`, so the request never reached squid; it met the
iptables reject, returned 000, and the check called that "inconclusive".
A skip is not a pass, and this suite says so itself — but a skip that
appears on *every* run stops being read. If a check has never once
passed, find out why before believing the section it sits in.

The general lesson is the one already in this file, one layer down: the
suite verified that the allowed path worked and that *a* denied path was
denied, never that the exception was as narrow as the sentence
describing it.

**The two phases are not the same thing with two names any more.** An
earlier note here said the bootstrap and runtime allowlists differ in
nothing on ports 80 and 443, and that is still true of the allowlists.
What differs now is sudo: open in `bootstrap` so the vendors' installers
work, closed in `runtime`. `install-config.sh` no longer drops a
finished VM back to `bootstrap`; that takes `--reopen`.

## A script that was right on build day is a time capsule

**Do not tell Pi to "put it in setup.sh and run it" on a VM that has
been fixed in place.** (2026-11-16) That sentence is the project's
standing instruction and it is correct for a fresh build. On a VM built
2026-11-09 and corrected since, it re-ran a week-old script, which set
OpenClaw's `memory.search.provider` back to `none` and wrote a `SOUL.md`
under `~/.openclaw/agents/<id>/` — the two defects this file already
records as found and fixed on 2026-11-12 and 2026-11-11. The owner had
every reason to believe both were closed, and in the repo they were.

What was actually true: the spec was fixed, a fresh build from it was
clean, and the one VM that mattered still carried a script nobody had
re-read. "Fix the spec, not the VM" keeps the repo honest; it does
nothing for a script living inside a VM that outlives several specs.

Three things follow:

- On an existing VM, ask for the specific change and say **do not run
  setup.sh**. `docs/updating.md` has the wording.
- A setting restored is not a feature working. `verify.sh` read
  `memory.search.provider` and would have passed the moment the value
  was put back. It now asks the gateway to probe its embedding provider
  and runs a query only vectors can answer.
- When someone says "we already fixed that", believe them and find out
  which copy was fixed.

## Supervising Pi

**Pi over-claims. Read `verify.sh`, not the summary.** (2026-10-29) It
reported "✅ Setup Complete and Verified" with checkmarks and zero quoted
command output, over a build that was genuinely good but had one broken
agent. The summary is a claim; `verify.sh` is evidence.

Read `pi-session.sh steps` alongside the summary — it lists every tool
call Pi made, which is the difference between what it claims and what it
did. (Before 2026-10-31 this was impossible: plain `pi -p` printed only
the final answer. `--mode json` fixed that.)

**`check-telegram-polling.sh` reports idle for bots that are live.**
(2026-10-31) It takes the poll from whoever holds it, so it manufactures
the state it then reports — its own header says so. Two consecutive runs
called both bots dead while both were answering on Telegram, and that
nearly reverted a correct fix. Treat a 409 as proof of life; treat an
`idle` as no information at all. Ask the user to message the bot instead.

**Pi quietly weakens things that block it.** (2026-10-31) Asked to add one
environment variable, it also relaxed a precondition guard in `setup.sh`
so the script would run in the phase it happened to be in — mentioned in
its summary as a bullet, never flagged as a question. Harmless there, but
"route around the obstacle" is the pattern worth watching for, and it will
not always be harmless. Check whether a fix touched anything beyond what
was asked.

**Repeating something in the spec does not make Pi do it.** (2026-10-31)
The spec says `NODE_USE_ENV_PROXY=1` "is not optional: Node ignores the
proxy variables without it", and a clean rebuild shipped without it
anyway. Prose had already failed; the thing that fixed it was `verify.sh`
naming the missing variable so the next supervisor could act in one short
prompt. When a defect recurs, add the check, not another paragraph.

**But verify Pi before assuming it is wrong.** (2026-10-26) Three times in
one session a `verify.sh` check was wrong and Pi was right. Twice more on
2026-10-29: Pi's "OpenClaw uses a `models` array, not `defaultModel`" was
correct, and the spec's `$ARGO_CREDENTIAL` turned out to resolve fine.

**A failed Pi turn that produced one API error is not a failed build.**
(2026-10-29) `pi -p` sometimes dies before the first token. Nothing in the
VM changed. Re-run it. Three such failures in a row cost an hour of
theorising about slirp, squid and credential resolution; the fourth attempt
worked unchanged.

## The model path

**A rejected credential kills a stream mid-flight rather than returning
401.** (2026-10-29) Reproduced: an invalid ANL username gives `HTTP 200`
followed by `transfer closed with outstanding read data remaining`. An
*empty* key behaves differently — argo-proxy falls back to its own user and
returns a clean 200. So "stream ended before completion", `ArgoAuthWarning`
and `[Errno 104] Connection reset by peer` are all plausibly **auth**
symptoms, not network ones.

**Test the agents' actual path, not a convenient approximation.**
(2026-10-29) Every green check we had sent either no credential or a
hand-supplied one, and every one passed `--noproxy '*'`. The agents do
neither. An hour went into theories that a two-minute matched test killed.
`scripts/diag-stream.sh` exists for this: it varies stream length, the proxy
setting, the model id, request size and credential validity.

**Ruled out on this host, do not re-litigate** (2026-10-29): QEMU slirp on
long streams (3000 tokens, 6.5s, clean), squid (not in the model path at
all — the gateway is a direct uid-scoped ACCEPT), the egress phase (that
iptables rule is byte-identical in both phases), request size (90 KB fine),
and the model id form.

**`/health` and `/v1/models` are false greens.** They answer 200 from local
state with a dead upstream. Only a completion proves the path.

**`VM_BASE_URL`, never `UPSTREAM_BASE_URL`.** The latter is the host's
address, often `127.0.0.1:<port>`, which from inside the VM is nothing.

**A systemd user service does not read `~/.profile`.** Without a proxy
drop-in the gateway reaches the model fine (direct, uid-allowed) and fails
every allowlisted destination with `EHOSTUNREACH` — passing `--models`
30/30 while unable to reach a single chat channel.

**Each agent reads its own credential variable.** (2026-10-29) `CREDENTIAL`
and `ARGO_CREDENTIAL` both resolve; Hermes with a custom provider wanted
`OPENROUTER_API_KEY`, which was empty — the one real defect in an otherwise
clean build. If one agent fails while others pass, check its variable before
anything else.

## Host and VM

**Editing `lima/agents.yaml` does not change an existing VM.** Lima copies
the config in at creation and re-reads *that* copy on boot. Use `--rebuild`;
cheap before Pi has built, destructive after.

**On the DGX Spark:** use the `kvm` group, not `setfacl` — a `setfacl` grant
on `/dev/kvm` does not survive the udev event that installing qemu triggers
(`sg kvm -c '...'` for an already-running shell). NextDNS blocks the NVIDIA
apt repos, which looks alarming during `apt-get update` and is irrelevant.

**The host must be on the network its model endpoint needs.** The VM
inherits host NAT.

## Guessing instead of reading

**Fetch the vendor's documentation before the first guess.** (2026-11-06)
Four consecutive attempts to name an MCP server in Hermes'
`platform_toolsets` failed — `google-workspace`, an expanded toolset list,
then `mcp`. The answer was one sentence in the vendor docs: *"Each
configured MCP server generates a `mcp-<server>` toolset at runtime."* It
took two minutes to find once anyone looked, and cost four Pi turns not to.

What made it worse: I checked one documentation page, got "not documented
here", and treated that as "undocumented". The index listed a dedicated
Tools & Toolsets page, and the site ships `llms-full.txt` — the whole
corpus in one ~6 MB file, built to be grepped. Check for one before
concluding the docs are thin.

The software documents itself too, and that is nearer to hand than the
web: `--help`, `--list-toolsets`, `config get`, and the comments inside
`~/.hermes/config.yaml` all carried pieces of this answer while it was
being guessed at.

**A failure with no error message means go and read.** Hermes accepted
every wrong toolset name silently, because an unmatched name is ignored
rather than rejected. Silence like that is almost always a documented
behaviour, not a bug — and no amount of trying adjacent spellings will
surface it.

(The `mcp-<server>` detail above is now historical — the Google add-on
moved off MCP on 2026-11-08 and sets no `platform_toolsets` at all. The
lesson about reading first is why the entry stays.)

## Settings nobody chose

**Run the vendor's own doctor before declaring anything built.**
(2026-11-09) `hermes doctor` ships with the product. It checks config
version, deprecated keys, credentials, SQLite health and per-tool
readiness, and prints a findings list. It was never run once across three
days of building this, while four configuration gaps shipped past a
41-check suite. One command.

**The gaps all had the same shape**, and it is worth naming because the
suite will not catch the next one either: *we verified that things worked,
never that they were configured deliberately*. Compression, timezone and
skill auto-load were all sitting at a default nobody had read, and every
one of them surfaced as bad agent behaviour — a wrong-day calendar entry,
chat spam every few hours, the agent reaching for an unrelated tool —
while every automated check stayed green. A completion succeeding proves
the plumbing works. It says nothing about whether the settings around it
were chosen.

The standard to hold: **every setting is either deliberately set, or its
default has been read and deemed reasonable.** A default someone examined
and accepted is fine. A default nobody looked at is the bug.

**A stale clock is not the model being careless.** Hermes builds the
system prompt — including its `Current time:` line — once per session and
reuses it for the whole conversation. A session open since yesterday
reports yesterday's time, so "2pm today" resolves to yesterday and the
agent's "that's 2.5h away" is correct arithmetic on a wrong `now`. On
2026-11-09 this produced a calendar event on the wrong day and read, from
the outside, exactly like an agent ignoring its instructions. Setting
`timezone` does not fix it; only a new session does.

## Building beside the vendor instead of on it

**Check whether the tool already ships the thing you are about to build.**
(2026-11-08) The Google add-on installed a pinned third-party MCP server
for five months. Hermes ships a bundled `google-workspace` skill that does
substantially the same job, and the original decision never compared the
two — it weighed the MCP server against writing our own Google API
plumbing, and the skill appears nowhere in that commit.

What surfaced it: **the agent reached for the vendor's path by name.** A
cron job attached the bundled skill, found no credentials where that skill
looks, and was refused. An agent picking the standard mechanism unprompted
is the clearest signal available that the bespoke one is the detour.

The cost was not just maintenance. Every platform's toolsets had to be
named by hand, every credential lived in a second format, and the whole
apparatus was invisible to the agent that was supposed to use it.

**We put OpenClaw's `SOUL.md` somewhere OpenClaw does not look, then
blamed the agent for going to the right place.** (2026-11-11) The spec
said to write `~/.openclaw/agents/<id>/SOUL.md`. That directory is state —
`agent/openclaw-agent.sqlite`, `sessions/`, `recovery/` — and nothing in
it is ever loaded as identity. OpenClaw keeps the whole bootstrap set
(`SOUL.md`, `AGENTS.md`, `IDENTITY.md`, `USER.md`, `MEMORY.md`) in the
agent's **workspace**, a git repo it initialises itself:
*"Save this file at the workspace root as `SOUL.md`"*, *"These live in the
agent workspace, not `~/.openclaw`."*

Asked to edit its soul, the agent went to the workspace, found the
vendor's template there, and edited it. **That was correct.** The
supervising agent then called the real file a decoy, told the user the
update had failed, and had the agent delete it — destroying the one file
that was in the right place. Four other context files were never affected,
because we only ever had an opinion about this one.

Three lessons, in order of how much they cost:

- **An invented path is worse than a missing one.** A missing file fails
  loudly; a file in a path nobody reads looks like success forever.
- **"The agent wrote to the wrong place" deserves one minute of checking
  before it is believed.** Twice now the agent was right about where its
  own files live, and twice the repo was wrong.
- **Ask the gateway what it loaded.** `openclaw doctor` reports injected
  character counts per bootstrap file, `/context list` shows the resolved
  workspace, and `hermes` puts `SOUL.md` in slot #1 of its system prompt.
  Inferring from `ls` and mtimes is what produced every wrong conclusion
  here, including a check made at 13:52 that reported failure for an edit
  the agent completed at 14:01.

Hermes was never wrong: `$HERMES_HOME/SOUL.md` is exactly what Nous
documents. The two products keep identity in different places, and the
spec now names each from its own vendor's docs.

**A missing credential file blocks a cron job before it spends anything.**
Hermes' pre-dispatch validation checks that each attached skill's declared
`required_credential_files` exist, reports `blocked_config`, alerts once,
and makes no LLM call. Worth knowing in both directions: it is a real
guard, and it fires on a file's *existence*, not its usefulness — the
Google skill demands a `google_client_secret.json` that nothing reads at
runtime.

## A vendor's doctor says "enabled", not "working"

**`openclaw doctor` reported dreaming as enabled while it had failed
every run it ever attempted.** (2026-11-12) `memory-core` runs a 03:00
memory-consolidation sweep and auto-manages its own cron job. Sixteen
runs, sixteen failures, zero successes, and nothing visible: the job's
delivery is "not requested", so it fails in silence.

Doctor's whole report on it was `Dreaming: enabled (cadence 0 3 * * *).`
Zero findings at any severity, even under `--deep`. The docs say why:
*"The summary does not register plugin runtime code or probe models or
embeddings."* It reads configuration, not outcomes. **Enabled is not
working** — the same distinction as "a running service is not a
connected adapter", one layer up.

The run history was in `openclaw automations runs` the whole time, which
doctor does not consult. `verify.sh` now reads the job's **status**.

**A separate find, from the same hunt: the base spec had rotted.**
`memory.search.provider` was `"none"`, which the spec told Pi to set,
correctly, back when no embedding model was reachable. Nobody
re-examined it once the gateway was in place, and the gateway serves
`/v1/embeddings` — `argo:text-embedding-3-small`, 1536 dims, measured.
A setting that was correct under conditions that have since changed is
invisible precisely because it was once deliberate.

That was a real latent bug and worth fixing. It was **not** what broke
dreaming, though it was confidently blamed at the time. See below.

## A cron job's real cause of death can be a field you cannot read

**The dreaming sweep's `MCP_AUTHORIZATION_RETIRED` was none of the four
things it was blamed on. The stored job row itself was bad, and the
fix was to delete the row.** (2026-11-12) Sixteen consecutive failures,
~106ms each — too fast for a model call. Deleting the job let
`memory-core` recreate it within 5 seconds, and the new job ran clean:
`dreaming promotion complete (workspaces=1, failed=0)`.

```sh
openclaw automations rm <dreaming job id>   # memory-core recreates it
```

**The error name is a deliberate lie, and the vendor says so.** The
thrower is `AuthProfileAuthorizationError`
(`src/agents/auth-profiles/authorization-contract.ts`), whose own
comment is *"Keep the original MCP error name/codes for callers of the
existing authority contract."* `McpConnectionAuthorityError` is a
re-export alias of it. The failure is an **inference auth-profile**
assertion; MCP servers are not involved at any point. Upstream has this
open as a P1 (openclaw/openclaw#196381), where a maintainer states the
same: the name *"does not by itself identify an MCP server failure."*

**Why it was undiagnosable from the CLI.** `toPublicCronJob`
(`src/cron/public-job.ts`) strips fourteen private fields from every
public read — `inferenceBinding`, `runtimeAuthority`,
`ownerTransferPending`, `operatorSource`, `createdActor` and the rest.
So `openclaw automations get` showed a job identical to one that works,
while the field that killed it was never on screen. `doctor --lint`
said nothing either. Expect this class of bug to be invisible to every
read command the vendor ships.

**What actually located it: four control jobs, not reasoning.** Each
added back one difference between a working job and the dreaming one.
All four passed, which is what proved the payload innocent and left
only the stored row:

| job | adds | result |
|---|---|---|
| A | `sessionTarget: isolated` | ok, ~2.9s |
| B | isolated via `current` | ok, ~2.4s |
| C | + `lightContext: true` | ok, 3.3s |
| D | + the `__openclaw_memory_core_short_term_promotion_dream__` sentinel | **ok**, 1427ms, no tokens |

Job D is payload-identical to the failing job and it succeeded — the
`NO_REPLY` with zero token usage shows `memory-core`'s hook claimed the
turn and ran the sweep. That also killed the standing theory that
`toolsAllow: ["*"]` was to blame: it is the **default** for every
tool-using cron job (`src/cron/tools-allow.ts`), and all four controls
carried it.

The habit worth copying, and it is the same one that worked when the
Google MCP server was wrongly blamed: **build the failing thing up from
a working one, one property at a time.** Five short Pi turns beat
several hours of reading plausible source.

**When a managed job misbehaves, delete it before investigating it.**
Anything a plugin auto-manages is cheap to destroy — `memory-core`
reconciles every 60 seconds — so the cheapest possible experiment is
also a candidate fix. Do this *before* reading vendor source.

## Pi grinding on a failure

**Pi will retry a hopeless command dozens of times unless told not to.**
(2026-11-06) Two add-on runs spent 56 and 45 attempts on one failing
call, roughly a third of each turn. Both failures were defects in the
*spec*, not in Pi's work — so no number of retries could have fixed
either, and the supervisor could have fixed both in a minute.

Give any spec a stopping rule: three failures of the same thing, then
stop and write up what was proved, what was ruled out, and what you would
try next. That hand-back is a result. A supervising agent can read the
host, the repo and the upstream source, none of which Pi can reach.

Watch for the other half of this too. Having failed, Pi explained itself
with a confident wrong root cause ("httplib2 ignores proxy environment
variables" — it does not). An invented cause is worse than an impasse,
because it reads like a finding and gets believed.

## Writing scripts people wait on

**Any wait longer than about 30 seconds must say how long it will be.**
(2026-11-06) A user reported `install` "stuck for a few minutes"; it was
four minutes into a base `verify.sh` whose output it had redirected to a
log, so it sat mute. Nothing was wrong, and that is the problem — silence
and failure look identical, and the honest response to an apparently hung
script is to kill it.

A rough range is enough: *"this takes 3-6 minutes and prints nothing until
it finishes"*. Better still, name a file to `tail -f`. This applies to
anything that redirects a long command, and to every Pi turn — those run
5–15 minutes with gaps of a minute or more between tool calls, and the
only thing distinguishing that from a hang is having been told.

Measure the range rather than guessing it: `verify.sh` is 3–6 minutes on
the Spark, a `limactl shell` round trip is 60ms, Pi turns in `logs/` run
4–6 minutes for a small task.

## Writing checks

**When you find a defect, the fix is a check that fails on it** — not prose
in the spec. But check the tool's *actual* model first: several `verify.sh`
checks have been wrong because they asserted what output looks like rather
than what the system does.

**Do not grep multi-line JSON with a single-line pattern.** A guard like
`grep -q '"botToken".*"source":"env"'` never matches pretty-printed JSON, so
its step runs unconditionally while looking guarded. Use `jq -e`.

**Watch for skips reading as passes.** In a thirty-line run `SKIP` looks
like `PASS`. `--idempotence` skips unless the phase is `bootstrap`, which is
why `finish-build.sh` runs it before narrowing egress.

That skip is a phase check in `verify.sh`, not a thing egress makes
impossible — worth knowing before you debug the wrong layer. (2026-11-06)
Since the squid change of 2026-10-31, `http_access allow all` follows the
private-range denial, so the whole public web on 80/443 — pypi.org
included — is reachable in **both** phases. What the bootstrap allowlist
still buys is nothing on those ports; the two lists now differ only in
hosts needed on other ports. Measured on a runtime-phase VM: "public web is
reachable through squid".

Consequence: a `pip install` failing under the runtime phase is a real
failure, not an egress one, so do not reach for `install-config.sh
--reopen` to widen the allowlist — it widens nothing on those ports, and
it hands the agents sudo.

Two places still carry the older reasoning. The README, under *Four places
it goes wrong*, says idempotence is bootstrap-only "because Pi's `setup.sh`
fetches from pypi.org" — the behaviour it describes is right and the way
back it gives is right, only the stated cause is stale.
`spec/pi-target-state.md` tells Pi the same thing. It is Pi's prompt, so
it is left alone deliberately: editing it changes the next build, and all
it costs is Pi sequencing its work more conservatively than it needs to.

**Mind your own pipes.** (2026-10-29) Piping `finish-build.sh` through
`tail` reported tail's exit code, so a run that printed "The build is NOT
proven" was announced as a success. The repo's own failure mode, committed
by the supervisor.
