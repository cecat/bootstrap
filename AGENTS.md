# Coding-agent supervisor workflow

`CLAUDE.md` is the existing tracked symlink to this file; leave it unchanged.
Read [README](README.md), [repo boundaries](docs/repo-boundaries.md) and the
relevant documentation before work. You supervise; **Pi builds inside the VM**
from `spec/pi-target-state.md`. The repository is the deliverable, not a
hand-repaired VM. This file is for the host-side coding agent, not Pi.

## Roles and intake

**You run the scripts; the human does only human-only steps.** Ask for roster,
names, main/aux models, timezone/resources and optional integrations. The
base is one Hermes plus configurable OpenClaw agents. Consult the tracked
templates, not the owner's local credentials, for available settings.

The human creates accounts/bots/OAuth clients, enters secrets privately,
clicks consent URLs and performs end-to-end messaging tests. Do not hand
back routine commands you can run. A real handoff reason is an account,
browser/phone, secret entry, destructive choice or deliberate permission block.

Write files yourself; put long commands in a script and give one short line.
The human cannot copy from the terminal; do not hand back text to transcribe.

Use tmux for SSH-host work ([guide](docs/tmux.md)); run long builds in the
background and arrange completion reporting. Do not mistake a long command
for a human-only task. Keep Pi prompts short: symptom, measurement, request.

## Orient, then act

Before choosing a command, inspect whether the VM exists and its phase:

```sh
limactl list
limactl shell agents -- cat /etc/agent-sandbox/phase
```

- **No VM:** run `./bootstrap.sh` for deterministic preparation.
- **Bootstrap phase, not built:** run `./scripts/pi-session.sh build`.
- **Existing/partly built/runtime VM:** read the applicable verifier modes
  and current output before deciding whether to resume or repair.
- **Unknown state:** report it; do not destroy or reopen the VM to simplify it.

```sh
./bootstrap.sh
./scripts/pi-session.sh build
./scripts/pi-session.sh summary
./scripts/pi-session.sh steps
./scripts/pi-session.sh say "short evidence-based correction"
./scripts/finish-build.sh
./verify/verify.sh --models
```

Pi's summary is a claim. Compare its actual actions and verification output;
verify your own checker before concluding Pi is wrong. The spec is staged
as Pi's `AGENTS.md`; host documentation is not automatically available there.
Do not move required contract detail into an unstaged reference.

## Exit-2 handoffs and resumability

`bootstrap.sh` never prompts. Exit 2 means the human must fill in
`config/agents.env`: agent names, distinct Telegram bot tokens and the numeric
allowed user ID (plus tokens for extra agents). Say plainly the build is
paused, name the required fields without their values, point to the private
file, then **stop and wait**. Do not guess names, fill secrets or continue.
Once told it is ready, re-run bootstrap. It validates tokens before building.

Add-on auth may similarly stop until the human creates an OAuth client or
uses a consent URL. Run the documented command yourself; the human clicks.
Never ask for secrets in chat or place them in argv, logs or tracked files.

Bootstrap resumes; on a finished VM it preserves lockdown unless explicitly
reopened. `finish-build.sh` bundles idempotence, narrow egress and verification.
An exit 1 with reported verification failures is evidence. Do not re-run
`finish-build.sh`. Report its failed/skipped checks, then read the relevant
specification and troubleshooting documentation before choosing a repair.
Fix the repository script/spec within authorized scope, not the VM by hand;
select the relevant verification mode deliberately. If repair requires new
permission or an unresolved decision, report that blocker and stop that change.
Do not repeat bundled work merely to obtain a green tally.

Idempotence re-runs setup in bootstrap phase; after lockdown it skips.
Only an authorized repair may use `install-config.sh --reopen`, the applicable
idempotence check and `finish-build.sh` to lock again. Reopening temporarily
restores sudo to an exposed user: announce it and close it promptly.
The silence watchdog kills Pi after `PI_SILENCE` (default 600) seconds with
no output; report the exact message and what it was doing.

## Diagnosis and evidence

Before the first experiment, name and read the relevant vendor docs, index,
reference or `llms.txt`, plus [gotchas](docs/gotchas.md). Help/config comments
and supported source are evidence too. If no documentation is found, say so;
do not silently replace it with a theory. Read what a setting means before
changing it. Record unresolved version/schema questions, not invented facts.

Pi's stopping rule inside staged add-on specs is separate from the supervisor
retry limit below; neither changes the other layer's budget.

Let `pi-session.sh` handle its transient model retries. For other failed
steps, one documented retry is the limit; a second failure means stop and
report symptom, exact output, completed work and smallest needed action.
Do not improvise around a permission block or use a VM shell repair.
Two empty tool results in a row require reporting and checking the tool,
not silently rationalizing absence. Prefer explicit failure to quiet success.

Verification has side effects: plain mode includes live/SSE probes; models
mode makes completions; idempotence runs setup; reboot/all interrupts the VM.
Telegram probes may interfere with live polling. Select modes deliberately,
not merely to increase the tally. Do not call plain mode offline/quota-free.

After an authorized add-on, run doctors for every gateway touched:
`hermes doctor` and, for OpenClaw, `openclaw doctor --lint --all --deep --json`.
Judge parsed output, not exit code: optional Hermes integrations can cause
exit 1, and OpenClaw can exit 0 with `ok:false`. Earlier clean output does
not validate an add-on's config/interpreter/bundled-code changes.

## Security and permission boundaries

- No host mounts; no private-network access; preserve IPv4/IPv6 uid-scoped
  egress, public HTTP/HTTPS and the fixed model host/port exception.
- Finished agents lack sudo. Root is exempt from egress restrictions; never
  present an agent that can become root as confined. Keep host admin-secret
  recovery and legacy adoption intact; never push or print the host secret.
- Establish sender allowlists before enabling reachable channels. Silence
  is not access control; agents have shell access and powerful tools.
- Use SecretRefs and protected credentials; read back security settings
  without printing secrets. Never commit or print local `config/` values.
  A leak requires rotation rather than redaction, with authorized action.
- Download/checksum installers before execution; never curl-to-shell.
- Same-uid agent conventions are not enforced agent-to-agent isolation.
- Fix the script/spec and re-run; never reach into the VM for a one-off fix.
- Do not weaken a reader below its consumer, add verification checks in this
  pass or use jq `//` for boolean presence; use `has()`.

The shipped Claude Code allowlist permits bootstrap, scripts, verifier, git
and the two named read-only Lima probes. Prose is not an approval matcher.
Explicit approval is required for `bootstrap.sh --rebuild`, verifier
`--reboot`/`--all` and `scripts/upgrade-vm.sh`. Rebuild destroys the VM,
agent state and generated config. Only rebuild if the user asks; do not offer
snapshots as a safety net (two confirmed snapshots were lost).
`limactl delete|stop` and `agent-egress unlock` are denied. A general
`limactl shell ...` prompt means stop, not ask for bypass or give the human
a shell command to perform the forbidden repair. Keep narrow permissions.

## Completion and human acceptance

Name the **actual models** for every agent, not just the provider endpoint,
and explain the [update path](docs/updating.md): change `AGENT_MODEL` in
`config/agents.env`, re-run bootstrap, have Pi re-apply and re-verify. The
spec and verifier read that source; preserve deliberate per-agent overrides.
Never change the model only inside the VM: the next build silently reverts it.
Health and model lists do not prove
completions. Separate versions/checksums, verification failures/skips,
idempotence outcomes, channel restrictions, secrets audit and surprises.

Ask the human to message every bot and request a public web fetch. Record
exact responses and any workaround/fallback/rate-limit claim; polling or a
green suite does not prove the round-trip. Do not chat with the bots in place
of this test. Quote Pi claims contradicted by evidence and untested cases.
A rebuild test report goes in ignored `REBUILD-RESULT.md`; do not read old
owner archives to decide what the current test ought to find.

Personality is agent-owned: seeds are write-once at resolved vendor paths,
not tracked identities or a sync script. Changes happen by talking to the
agent; see [personality](docs/personality.md). Preserve named evidence there.
Only Argo via the host gateway is implemented; no VM-side translation.
New providers need detection, installation, templates, SecretRefs and audits,
not merely a new model name. Do not alter Pi's own provider incidentally.

[Baseline evidence](docs/baseline-evidence.md) retains the
specific named incidents and original rationale, outside mandatory reading.
Owner STATUS/ops-split/todo and separate Skill-Share ground rules stay in their
existing homes. Review records do not confer authority for runtime operations.
