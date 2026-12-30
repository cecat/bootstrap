# Unfinished

Open items only. Things that went wrong once and were fixed live in
`docs/gotchas.md`; resolved items live in git history
(`git show 95bba16:todo.md` for the 572-line version this replaced).

---

## 0. Hand-off — where this stands on 2026-11-16, and what is left

Written at the end of a three-day hardening pass, for whoever picks
this up next. The detail of how each thing was found is in
`docs/gotchas.md` and in git history (`git log e59cb32..`); this is
only what is true now and what is still owed.

### What is true now

- **The repo builds a working system from nothing** on Linux arm64
  (DGX Spark, Lima 2.2.1, QEMU+KVM). On 2026-11-16 a fresh VM built by
  Pi reached `verify.sh --models` 63 passed, 0 failed and came back from
  a reboot still locked; the Hermes Google add-on on top of it read 31
  passed, 0 failed with a fresh consent. Both test VMs are gone.
- **The owner's VM (`agents`) was upgraded in place** with
  `scripts/upgrade-vm.sh` and reads `verify.sh --models` 64 passed, 0
  failed. Both agents and Pi run `argo:claude-5.5-opus`; mechanical jobs
  run `argo:claude-5.5-haiku`. Both bots answer.
- **The sandbox is what the README says it is**, which it was not
  before: one host, one port; IPv6 locked; port 53 to the resolvers
  only; no `sudo` for the agents once a build is locked. The host's way
  to root is `config/admin-secret` — back it up; losing it means a
  rebuild.
- `main` is on GitHub, this Mac and the Spark at the same commit.

### Owed before this can be called finished — in order

1. ~~**One more from-scratch build.**~~ Done 2026-12-07 on `agents-dev`
   (the dev checkout's own VM, own bots): 65 passed, 1 failed, and the
   owner confirmed both test bots answer and fetch web pages (2026-12-09).
   The one failure is deliberate -- a *critical* advisory in Hermes' own
   bundled npm tree, on the latest stable v0.23.6, fixable only upstream.
   The build found four things, all fixed in the spec or scripts:
   Pi assumed a 128k context and cut itself to one token per reply at
   ~125k (`install-config.sh` now writes 1M); OpenClaw 2026.12.4's
   legacy browser-relay auth and an unauthorised disabled "Proactive
   check" job; and Active Memory, defaulted "on" but with its plugin
   disabled, now enabled on the aux model (owner's choice) and proved
   across two sessions. **Not exercised:** a full `setup.sh` re-run with
   the last three blocks in it -- Pi ran only the new blocks.
   **Promoted 2026-12-09:** `v0.10` checked out in `~/agents` and applied
   in place (no rebuild). LuoJi's OpenClaw updated 2026.11.2 -> 2026.12.6,
   Active Memory recall proven (`status=ok`), `commands.ownerAllowFrom` set,
   heartbeat reauthorized, USER.md released from quarantine. Live suite:
   64 passed, 1 failed (the upstream Hermes npm advisory), 3 skipped.
   Gandalf untouched (Hermes v0.23.0).
2. **`~/agent-bootstrap/setup.sh` inside `agents` is not trusted.** It
   was written on 2026-11-09 and patched section by section since. Re-
   running it on 2026-11-16 undid two fixes. Pi says the current copy
   would change nothing; nobody has run it to find out. Either prove it
   (`install-config.sh --reopen`, `verify.sh --idempotence`,
   `finish-build.sh`, and treat any change as a revert) or accept that
   this VM's script is a record, not a tool. `docs/updating.md` says how
   to work in the meantime.
3. ~~**Two add-on installers break on a locked VM.**~~ Fixed
   2026-11-17: both now source `scripts/lib-vm.sh` and go through
   `vm_root`. In `google-openclaw` the download deliberately stays as
   the agent user — root is exempt from the uid rule, so fetching as
   root would bypass squid — and only the `install` into
   `/usr/local/bin` is privileged. `addons/signal/spec.md` also told Pi
   to `apt-get install`, which Pi cannot do on a locked VM; that step
   is now a guard, because the host installer puts signal-cli in
   before linking. **Neither is exercised** — google-openclaw's path
   only runs when gog is absent, and Signal has never been built.
4. ~~**`addons/google-openclaw` still said "NOT YET BUILT".**~~ Fixed
   2026-11-17, against a live `verify.sh --live` run on `agents`: 23
   passed, with a real Google read returning. Its flow now matches the
   Hermes one, and PLAN.md's three open questions are closed with what
   building it taught. `remove` is still unexercised and says so.
   That run also caught a drift: its `DOCTOR_OK` had never received
   `Chromium not installed`, added to the other two suites on
   2026-11-16. All three lists are now identical and say to copy
   rather than extend.
5. **`README.md`'s Status section is a week stale** — check counts,
   dates, models. Rewrite it from item 1's result rather than patching.
   The add-on table row is already current.

### Never exercised — say so rather than assume

- `bootstrap.sh` re-running itself under `sg kvm` (the Spark user is
  already in the group)
- changing a value in `config/agents.env` on a finished VM
  (`docs/updating.md` describes it; nobody has done it)
- the Hermes Google add-on's `remove`
- any of this on **macOS** since the hardening: `ip6tables`, the sudoers
  lock and `upgrade-vm.sh` have only run on Linux. `MACOS-TEST.md` still
  names two files that no longer exist
- an **x86_64** host, ever

### Watch, do not fix yet

- **Does Gandalf now save memories unasked?** The review runs cleanly
  on the main model (one clean run, which chose to save nothing). Run
  `./scripts/diag-memory.sh` after a few days of ordinary use: reviews
  should track Telegram turns at about one in two, and `USER.md` /
  `MEMORY.md` should have moved. A message sent while a review is
  running cancels it — Hermes' design, and no setting changes it.
  `/refine` in the chat forces one.
- **LuoJi has no `MEMORY.md`, and that is expected**: OpenClaw's deep
  phase promotes only at score 0.75, 3 recalls and 3 distinct queries,
  and nothing has got there (118 short-term entries, 0 promoted). Look
  again only if it is still empty in a few weeks. Its newest memory
  file is from 2026-11-11; the hook that writes them fires on a session
  reset. Its embedding probe and vector search both work.

### Known, accepted, or somebody else's to fix

- **`argo:gemini-3.8-flash` cannot hold a tool conversation through
  this gateway** — one tool call, then `400 Invalid thought signature`
  — and its Anthropic-shaped stream fails too. Reproducible from the
  host in ten lines. Worth reporting to whoever runs the Argo gateway;
  nothing here uses it any more. *Listed in `/v1/models` is not
  working*: test a candidate model with a two-step tool call before
  giving it a job.
- **`hermes doctor` warns about Hermes' own npm dependencies.** Two so
  far, found 2026-11-17: "Root npm package deps (0 critical, 4 high, 8
  moderate)" and "web workspace deps (0 critical, 7 high, 3 moderate)".
  The second appeared only once the first was excluded — it is a family,
  so the exclusion matches their shared remediation phrase rather than
  the workspace names. They are about Hermes' bundled npm trees, not
  anything this repo installs, and each says its fix is an upstream
  lockfile bump that a local change would not survive. Nous' own
  threshold agrees: `hermes security audit` defaults to `--fail-on
  critical` and these are 0 critical.
  **The exclusion keeps `0 critical` in the pattern**, so a genuinely
  critical advisory still turns the suite red rather than being
  swallowed. That does mean it matches on the vendor's wording and will
  break if Nous rewords the line — deliberately, since breaking fails
  loud rather than silently open. Worth reporting to Nous.
- **Hermes v0.23 looks a named provider's timeout up under `custom`.**
  The spec sets both keys. Worth reporting to Nous; when it is fixed,
  `providers.custom` can go.
- **Both wire formats stop at 4,096 output tokens when the client sends
  no limit** (measured 2026-11-16 on 5.5 Opus). Hermes sent none, and
  thinking tokens come out of that 4,096 — so Hermes could never
  compress, on any build this repo has ever produced. Fixed 2026-12-22
  in the spec (`auxiliary.compression.extra_body.max_tokens: 32000`)
  with a `verify.sh --models` check behind it.
  **Still open: does OpenClaw have the same hole?** Nobody has checked
  whether it sends a limit on its own summarisation calls, and it is
  the same gateway and the same thinking models. The symptom to look
  for is a summary that stops at exactly 4,096 output tokens.
- **Hermes writes a snapshot of its shell environment** under
  `~/.hermes/cache/scratch/`, and that environment holds both agents'
  bot tokens. So Hermes can read OpenClaw's. Same exposure as item 4
  below; closing it belongs with the second-user work.
- **`verify.sh`'s Telegram polling probe takes the poll it measures**
  and has read "no bot is being polled" over two answering bots. It is
  informational and should probably go, by this repo's own rule.
- Two context windows are guesses: OpenClaw's model row says 128,000
  and Hermes logs "defaulting to 256,000 tokens". Nobody has confirmed
  either for 5.5 Opus through this gateway.

### Only the owner can do

- delete the two test bots in @BotFather, and revoke the test Google
  account's consent at myaccount.google.com/permissions
- `git fetch` in `~/code/bootstrap` on the Spark from a shell with a
  GitHub key — its files are current, its `origin/main` ref is not
- back up `config/admin-secret`

## 1. macOS: built from scratch and merged

**A from-scratch macOS build works.** On 2026-11-04/05 a Mac (Darwin
25.6.0, arm64, Lima 2.2.1 from Homebrew) ran `./bootstrap.sh --rebuild`
and reached **39 passed, 1 failed, 2 skipped** on
`verify.sh --models --reboot` — parity with the Linux reference of 39/0/3.
The one failure is a check defect, not a build defect. Both agents answer
on Telegram and both fetch the public web. Full account in
`MACOS-RESULT.md`, here on `main`. The old "25 checks" figure in
this item was obsolete and is gone.

**What is proven.** `vz` and aarch64 both follow the host with
`lima/agents.yaml` pinning neither; the `/dev/kvm` preflight correctly
does not fire; the `192.168.5.2` gateway address holds under `vz` exactly
as under QEMU slirp; `brew install lima` gives a version above the floor;
guest-side GNU-isms are safe because the guest is Ubuntu either way;
egress survives a reboot with the runtime phase and lockdown intact.

**The merge gate passed.** On 2026-11-05 the branch was run on the Spark
before merging: **37 passed, 1 failed, 3 skipped**, identical to `main`'s
baseline the same day, same single failure (the Hermes adapter check),
both completions passing. Each change was also checked on its own — the
`uname` branch leaves the Linux `tail -f --pid=` line verbatim, and the
`bootstrap.sh` change produces zero stderr on a valid `agents.env` while
naming the offending line on a broken one. Merged in `abf09e7`.

`MACOS-RESULT.md` is now on `main`; it is the fullest account of how the
port went and what it cost.

**What a clean build still needed.** Two host-side fixes, both BSD-vs-GNU:
a `tail`/`wait` interaction that hung the whole build *after* Pi had
finished (the silence watchdog cannot catch this — its loop has already
exited), and `bootstrap.sh` discarding bash's diagnosis of a syntax error
in `agents.env`. Pi also needed three push-backs: Hermes running as a
standalone `--idle-exit` process that would not survive reboot, a
non-idempotent `setup.sh`, and an OpenClaw Telegram adapter that never
started because `--use-env` wants `TELEGRAM_BOT_TOKEN` and the unit only
had `OPENCLAW_TELEGRAM_BOT_TOKEN`.

**Two gaps worth their own items if they are not fixed soon.**
`verify.sh --idempotence` cannot run once `finish-build.sh` has narrowed
egress, and nothing documents a way back to the bootstrap phase — so any
idempotence fix made after that point is unverifiable. And `verify.sh`
read 37 passed, 0 failed while one agent was completely mute on Telegram,
which is why the manual check in `README.md` is load-bearing.

## 2. No browser in the VM, by decision

Both agents ship a browser tool and neither can use it: OpenClaw drives a
system Chrome that is not installed, Hermes bundles a Chromium that exits
127 on `libatk-1.0.so.0` with at least twelve runtime libraries missing.
Found on macOS 2026-11-04, but the guest is the same Ubuntu either way, so
Linux behaves identically.

**Deliberately not fixed.** Installing Chromium means a dozen apt packages,
probably `--no-sandbox` inside a VM whose whole point is confinement, and
the largest single addition anyone has proposed to a spec that is a prompt
and pays for length. `web_fetch` is what the spec requires, it works, and
both agents answered real web questions with it.

The SOUL seed now tells agents to use `web_fetch` and that no browser is
installed, so they stop reaching for a tool that always fails. Revisit only
if something genuinely needs JavaScript-rendered pages.

## 3. vLLM failover is unverified

`docs/failover.md` describes a fallback to a local model over Tailscale. The
config syntax was never confirmed for any of the three agents and the
tailnet was down when it was written. Spec section 4 tells Pi to skip it
unless `VLLM_BASE_URL` is set, and to write nothing it cannot source from
current documentation. A guessed failover config is worse than none.

## 4. The two agents are not isolated from each other

Both run as the **same Unix user** in one VM. `~/.hermes/` and
`~/.openclaw/` are directories, not homes, so `0600` protects nothing
between them: either agent can read the other's Telegram token, Google
credentials, or keyring password, and a stolen token works because a
token is all the far end ever checks. OpenClaw's own documentation says
the same of its skill allowlists — *"not a shell-time authorization
boundary… that shell can still run external clients or read host files
that are visible to the execution user."*

**Decided 2026-11-11: `SOUL.md` is the mitigation, and that is where this
rests.** Each agent's seed now names the other's tree and says to stay out
of it (`spec/pi-target-state.md`, `docs/personality.md`). The stakes do not
justify more: the realistic failure is an agent tidying up and finding a
credential, which an instruction fixes. A *manipulated* agent ignores it,
and that gap is accepted knowingly rather than overlooked.

Both alternatives were costed before deciding. Recorded so nobody
re-derives them, and so the "it's only one line" version of the second-user
idea does not come back untested.

**A second VM** needs no code changes — every script already honours
`AGENTS_VM` and nothing hardcodes the instance name. It costs **memory**:
121 GiB total on this host with ~10 GiB available against an 8 GiB VM, and
vLLM holds most of the rest. Also two base builds drifting apart, two
`verify.sh` runs, and the loss of being able to compare both gateways under
identical conditions.

**A second Unix user** inside the one VM needs no memory, and four things
assume there is exactly one agent user:

- `/etc/agent-sandbox/agent-user` holds **one** name, and the lockdown is a
  single `iptables -m owner --uid-owner` rule. A second user would have **no
  egress restriction at all** and `verify.sh` would still pass, because it
  checks the uid it knows about. That is the dangerous shape: less
  containment than today while appearing to add some.
- **Pi builds as the Lima user.** Provisioning step 4 is `mode: user` and
  `pi-session.sh` always lands as that user, so every `systemctl --user` in
  the build would target the wrong home unless the spec learns `sudo -u`.
- All four verify suites reach in with `limactl shell … bash -lc`, so each
  OpenClaw check would need re-pointing or it reads the wrong home.
- `limactl shell agents` lands you as the Lima user, so talking to the
  second agent by hand becomes `sudo -u <agent> …`.

If it is ever done, the order is: make `agent-user` a list, switch the rule
to match a group, **prove `verify.sh` catches a bypass from both users**,
and only then add the account. The check before the feature — otherwise
there is no way to tell whether it worked.

Revisit alongside the agentic-collaboration work, which wants a
third-party agent anyway. There the isolation is a feature of the
experiment rather than a tax on it, and `lima/agents.yaml` is being
touched regardless.

## 5. Other providers

Only the Argo path is implemented. The structure generalises — one
translation proxy serving `/v1/messages` and `/v1/chat/completions` — and
`AGENTS.md` sketches what adding one involves. Nobody has tried.

## 6. Conference-ops lives in its own repo now

A specification for using LuoJi to run a conference briefly lived at
`addons/conference-ops/`. It was moved out on 2026-11-12 to
`~/code/conference-assist` (public, standalone): this repo builds agents
and is meant to be cloned by anyone, while that one is a project that
*uses* them. The tell was having to redact the subject matter to make it
fit here.

Nothing in this repo depends on it. `addons/google-openclaw/` is the
plumbing it needs and stands alone.

## 7. Stale docs that still describe the NemoClaw era

*(Found 2026-12-21.)* Gandalf, LuoJi and CeCat no longer run on
NemoClaw/OpenShell. Gandalf is the Hermes agent in the `agents` Lima
VM, built from `~/agents` (`docs/ops-split.md`). Several docs still
describe the old stack, and on 2026-12-21 a supervisor read them as
current and gave wrong advice about Gandalf's GitHub egress.

Outside this repo. Each is wholly about the old stack, so a banner
saying "superseded, see bootstrap/docs/ops-split.md" plus archiving
probably beats rewriting:

- **`~/code/Spark-Hermes`**: **public** (its constraints call it that),
  last commit 2026-09-21. `README.md` lines 3–5 and 22 describe Gandalf
  as Hermes in an OpenShell sandbox managed by NemoClaw, on vLLM, with
  Slack. About 129 files mention NemoClaw or OpenShell, including
  `bringup/50-openshell-policies/` (README and every preset). It
  misleads anyone who clones it, not just us.
- **`~/code/Claude-Code-Supervisor`**: last commit 2026-09-16.
  `CLAUDE.md` lines 9–11 ("All three run on NemoClaw/OpenShell"),
  `runbook/constraints.md`, `runbook/RESET-BRIEF.md`, and most of
  `tasks/` and `runbook/`. About 143 files.
- **`~/code/SparkClaw/PLAN-NemoClaw-Hermes-Gandalf.md`**: the original
  plan, 2026-06-16.

Probably stale too, though nobody has looked: `~/gandalf-bringup/`
(NemoClaw sources v0.0.108–v0.0.110) and `~/.openclaw-secrets/` (CeCat
and LuoJi Slack/Telegram env files from 2026-09). The live tokens are
in `~/agents/config/`. Confirm nothing reads these before removing them.

Inside this repo:

- **`docs/ops-split.md`** says "The Spark cannot reach GitHub itself",
  so tags go through the Mac. On 2026-12-21 `git ls-remote https://github.com/...`
  from the Spark worked. SSH (`origin` is `git@github.com`) was not
  tested. Find out which is true and fix the line. Section 0's "Only
  the owner can do" item about `git fetch` assumes the same thing.
- **`README.md` Status** still says "As of 2026-11-16". It describes two
  agents, and the live system has five, at `v0.11.5`. This is item 5 of
  section 0, still open.

## 8. Found 2026-12-22 while fixing compression — not fixed

Both turned up in Pi's logs while answering a different question, and
both are the same shape as the compression bug: something silently
running on a value nobody chose.

- **668 of LuoJi's stored replies ran on `argo:claude-5-opus`, not the
  configured `argo:claude-5.5-opus`** — including one at 16:21Z on
  2026-12-22. Nobody knows why. This is the failure `AGENTS.md` opens
  with ("both agents were silently built on `argo:gpt-4o`… the suite
  was green the whole time"), and `verify.sh` cannot catch it: it
  prints the *configured* model, never the one that answered. A check
  would have to read what the agent actually ran — its stored replies
  carry the model name.
- **LuoJi's context window is set to 128,000; the real window is
  1,000,000.** Not hypothetical: on 2026-12-04 a compaction failed with
  *"estimated input 128562 leaves only 0 output tokens within the
  128000-token context"*. Hermes' equivalents are now declared (see the
  aux-window note in the spec); OpenClaw's is not.

Also seen, lower priority: 117 compaction failures on 17–18 December
(`outcome=failed reason=guard_blocked`, ~0.4s each) alongside fetch
`TypeError`s in 3–5ms against both models — an outage reaching the
gateway rather than anything in this repo. Compactions resumed 12-19
and the cause was not found.

### Correction to section 8 (2026-12-22)

The 668 replies on `argo:claude-5-opus` were **not** the agents drifting.
They were `verify.sh` itself: it picked the OpenClaw test model with
`jq -r ".[0].id"` on the provider's model list instead of using
`WANT_MODEL`, which it already reads from `AGENT_MODEL`. On a build
serving more than one model, `[0]` is simply a different model. Fixed in
`verify/verify.sh`.

Two things that outlive the fix:

- **The suite writes into the agent's real conversation.** Those probes
  go to `agent:luoji:main`, so "Reply with exactly: OC_OK" is in her
  history and her dreaming pass picked it up as a memory candidate
  (`memory/dreaming/light/2026-11-17.md`). Every `--models` run adds
  three more. A throwaway session or a scratch agent would avoid it;
  nobody has checked whether `openclaw agent` can target one.
- **Nothing proves an agent's *default* is the chosen model.** The fix
  passes `--model` explicitly, so it proves that model works, not that
  a Telegram turn uses it. The stronger check is to run with no
  `--model` and then read back which model answered — OpenClaw stores
  it on every reply. Needs the config path for the resolved default,
  which nobody has looked up.

Partly addressed on 2026-12-24: `verify.sh` now reads each agent's
configured model out of `agents.entries.<id>.model`, which *is* the
default rather than an override. What remains unproven is that a real
Telegram turn uses it.

Section 8's "LuoJi's context window is 128,000" is **fixed**
(2026-12-24): every OpenClaw model row in use now declares 1,000,000,
including `argo:claude-5.5-opus`, which is what an agent added without
its own variable inherits.

## 9. Found 2026-12-24 while giving each agent its own model

**The gateway answers an unknown model name instead of refusing it.**
`argo:__no_such_model__`, `argo:claude-0.0-opus` and
`argo:nonexistent-0` all come back HTTP 200, served by
`argo:gpt-5.4-nano`, with nothing in the reply saying so. Only a name
the gateway knows from upstream but has not configured errors
(`Unknown model: ... Configured models: ...`).

So a typo in a model name does not break a build. It quietly gives an
agent a much smaller model — this repo's opening failure, both agents
silently on `argo:gpt-4o`, reproducible in one curl. `install-config.sh`
now sends each configured model a 16-token completion and requires the
reply to come back *as that model*. Nothing else catches it.

**`/v1/models` and the routed list disagree in both directions.** The
catalogue advertised 68 models; 14 were rejected at completion time
(every GPT-6.2, three of the four Gemini 4s, Fable 5.2), and several
routed models were never listed. Re-tested with a valid credential, so
not an auth artefact.

**Gemini still cannot do multi-step tool use here.** `gemini-4-argon`
fails the turn after a tool result with `Invalid thought signature` —
the identical error `gemini-3.8-flash` gave on 2026-11-16. Two
generations, same fault. `o4-mini` is listed, routed, and answers
`410 deprecated`.

Open, none urgent:

- **`setup.sh` has 83 changed lines that have never executed.** Pi
  tested them with a stubbed `openclaw config set` only. The real check
  is `./verify/verify.sh --idempotence`, which re-runs Pi's script
  against the VM; whether that needs the bootstrap allowlist depends on
  what a re-run fetches.
- **Two model rows nobody can account for.** `argo:claude-5-opus` at
  128,000 is stale but inert, left deliberately. A
  `llama-cpp/gemma-4-e4b-it-q4_k_m` row at 65,536 appeared from
  somewhere Pi did not put it. Neither is any agent's primary or
  fallback, so neither can be landed on silently — but that was true of
  the `argo:gpt-4o` row too, right up until it wasn't.
- **The context windows are declared, not measured.** 1,000,000 for all
  five in-use models. Vendor docs say 1.05M for the three GPT ones;
  under-declared on purpose, since nothing has measured them through
  this gateway.

---

## A user guide for adding things, for a future session

**Noted 2026-12-30, deliberately not started.** There is no document that
tells the owner — or anyone who clones this — how to *add* to a working
system. Each of these is currently a thing you have to reconstruct from
a spec, an add-on README and a Pi turn:

- **Add a Discord channel.** Two steps, and the second is not obvious:
  a `<id>:<policy>` entry in `config/discord.env`, then a Pi turn to
  write it into `openclaw.json`. The env file is input; the gateway's
  channel map is the allowlist, and it fails closed — a channel that is
  not in it returns "channel is not allowed" with nothing else wrong.
- **Add an agent.** `OPENCLAW_AGENT_<n>_*` in `agents.env`, a bot per
  channel, a `SOUL.md` seed, and the ground rules it has to be told to
  read.
- **Change a model**, which `docs/updating.md` covers but the guide
  should point at.
- **Which policy to pick for a channel** — `mention`, `ambient` or
  `silent` — and that `ambient` costs one model turn per agent per
  message, with Hermes answering unconditionally because it has no
  quiet-listening mode.

---

## `setup.sh` cannot currently be re-run cleanly

**Found 2026-12-30 by Pi, with a strict dry run, before running it.** The
base build script is no longer idempotent against OpenClaw 2026.12.21:

- It writes `agents.defaults.compaction.model` and `.thinkingLevel`,
  both of which the current schema rejects — `openclaw config set
  --strict-json --dry-run` fails with `Unrecognized key`. The script
  writes without `--strict-json`, which skips schema checks, so a run
  would either abort under `set -e` or install a config that fails
  validation into a live gateway that also carries Telegram.
- `configure_hermes` deletes and re-appends four `~/.hermes/.env`
  credential lines unguarded, so the file's content changes every run.
- About 30 `hermes config set` calls are unguarded; Hermes stores an
  explicit set even when it equals the inherited value.
- Both systemd drop-ins are rewritten and `daemon-reload` run, though
  their text already matches.

None of this is new breakage and nothing live is wrong — but
`finish-build.sh` checks idempotence by running this script, so the
check cannot mean what it claims until the guards are fixed. Fix the
compaction step first; it is the only one that can damage a config.
