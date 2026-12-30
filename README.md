# Sandboxed persistent agents

Run one Hermes agent and one or more OpenClaw agents in a Lima VM, reached
through dedicated Telegram bots. The VM has no host filesystem mounts or
inbound port forwards; agents can read the public web but not your private
network. Pi builds inside the VM from a specification; your coding agent
supervises it and runs the repository scripts.

**Only Argonne Argo is implemented.** Claude Code or Codex access alone is
not enough: the VM host needs a working Argo gateway and your coding agent
must expose its model-access environment to the build.

## Start here

```sh
git clone https://github.com/cecat/bootstrap.git
cd bootstrap
```

Open your coding agent in this directory and ask:

> Read README.md and AGENTS.md, ask me for the roster, models and optional
> integrations, then build this. Keep secrets out of chat.

The coding agent runs `./bootstrap.sh`, supervises Pi, finishes and verifies.
Expect roughly 30–45 minutes for a fresh build, longer if repairs are needed.
Use [tmux](docs/tmux.md) on an SSH host so a dropped connection does not kill it.

## Prerequisites and choices

- **Host:** Linux with usable `/dev/kvm`, or macOS with Lima. Install Lima ≥ 1.0.0,
  `jq`, `openssl`, `curl`, `diff` and `python3`; bootstrap checks prerequisites.
  Default VM resources are 8 GiB RAM and up to 60 GiB disk. See
  [Linux setup](docs/linux.md) (release binary, QEMU and KVM requirements)
  and the dated macOS evidence below.
- **Coding agent:** Claude Code, Codex, Cursor or similar with repository
  access and script permissions. Claude Code reads `.claude/settings.json`;
  trust project settings if prompted, not a blanket permission bypass.
- **Argo gateway:** keep it and any required tunnel/network connection up.
  It serves `/v1/messages` for Pi, `/v1/chat/completions` for the agents,
  and `/v1/embeddings` for OpenClaw memory. Bootstrap detects model access
  from its launch environment; launch bootstrap through the coding agent. The gateway
  listens on host loopback: `ANTHROPIC_BASE_URL=http://127.0.0.1:<port>`,
  with the ANL username as the credential. Bootstrap also reads
  `~/.claude/settings*.json` for the key helper. The VM reaches the gateway
  through Lima's host address on that single port, not other host services.
  If the gateway or tunnel stops, agents go quiet on Telegram with no error.
- **Roster:** one Hermes, one primary OpenClaw and optional extra OpenClaw
  agents. Choose names, timezone, main model and auxiliary model. Defaults
  and per-agent overrides are in `config/agents.env.example`; blank extra
  model overrides inherit `AGENT_MODEL`. Do not assume installer defaults
  are the selected models; the final report must name every actual model.
- **Telegram:** create a distinct bot for every agent through @BotFather
  (`/newbot`) and obtain your numeric user ID (for example via @userinfobot).
  A shared bot token makes gateways compete. Sender restrictions must be
  established before bots become reachable.
- **Optional integrations:** choose from the add-ons below; each has its own
  credentials, consent, installation and acceptance requirements.

## What only you must do

Bootstrap exits 2 when `config/agents.env` needs values. The coding agent
reports the pause and points you to that file. Enter agent names, distinct
Telegram bot tokens and your allowlisted numeric ID privately in an editor;
never paste secrets into a conversation. Extra agents need their own tokens.
Tell the coding agent when done; it re-runs bootstrap and continues.

For optional integrations, you create accounts/OAuth clients, enter secrets
privately and complete browser consent when the installer requests it.
The coding agent runs everything else within the documented permissions.

At completion, **message every bot and ask it to fetch a public web page**.
Record its actual response, including any fallback or workaround. Automated
configuration and polling checks do not prove a message reaches an agent
and comes back. No script substitutes for this human test.

## Build, resume, update and recovery

[AGENTS.md](AGENTS.md) owns the command sequence, phase transitions,
approvals, diagnosis and final report; [the base spec](spec/pi-target-state.md)
is the contract Pi receives. Do not use dated reviews as build instructions.

```sh
./bootstrap.sh                    # deterministic preparation; stops before Pi
./scripts/pi-session.sh build     # Pi implements the staged specification
./scripts/pi-session.sh summary   # claims to compare against evidence
./scripts/pi-session.sh steps     # actual recorded actions
./scripts/finish-build.sh         # idempotence, lockdown and verification
```

Bootstrap resumes and leaves a finished VM locked unless explicitly reopened.
Use [updating](docs/updating.md) for configuration/model changes and vendor
updates; keep the repository/spec reproducible rather than repairing the VM
by hand. The owner's tested-tag promotion policy is deployment-specific,
not an unconditional instruction to update production with `git pull`.

**Destructive operations need explicit approval:** `bootstrap.sh --rebuild`
destroys the VM, agents' accumulated state and generated `config/agents.env`;
`verify.sh --reboot` / `--all` and `upgrade-vm.sh` interrupt the VM. Snapshots
must not be offered as a safety net: two confirmed snapshots were lost.
Only rebuild if the user asks; read [recovery](docs/snapshots.md).
Reopening restores sudo temporarily: use only the documented recovery path,
then finish and lock again. Never use a one-off VM shell repair.

## Evidence, not a green-looking configuration

```sh
./verify/verify.sh                 # policy/structure/egress; also live probes
./verify/verify.sh --models        # additional model completions and web evidence
./verify/verify.sh --idempotence   # re-runs setup; bootstrap phase only
```

Plain verification is not strictly offline or quota-free: it includes an SSE
request; Telegram probes can interfere with a live poll. Idempotence runs
setup and skips once locked. Read the verifier and AGENTS before selecting
modes; do not run reboot/all merely to get more checks.

The final report separates failures/skips, actual model names, secret-audit
results, versions/checksums, idempotence and each human messaging outcome.
Health/model-list endpoints are not proof of a completion. Do not weaken
checks or add checks that simply certify what an installer just wrote.

## Using the agents — human operator

Message the bots on Telegram. A human operator may also use `limactl shell agents`,
then `openclaw chat` or `hermes -z "what can you do?"`; this is not permission
for the supervising agent to repair the VM by hand. For the human only,
`limactl stop agents` / `limactl start agents` stop/start the VM; gateways and
egress policy return on start. The supervising agent remains denied `limactl stop`.
A laptop sleeping means the agents are not always-on; use a host that stays up.
Personality changes happen by talking to the agent, not editing a managed repo file.

## Isolation limits

The VM has no host mounts, no LAN listeners/forwarding, and uid-scoped
IPv4/IPv6 enforcement of proxy egress. Squid permits public HTTP/HTTPS,
denies private ranges, and permits the deliberate fixed model host/port.
Root is exempt, so finished agents must lack sudo. The host admin secret
stays host-local; credentials use protected files and SecretRefs.

Agents sharing a Unix user are **not isolated from each other**; separate
identities and workspace conventions do not provide filesystem containment.
The threat model is a manipulated agent, not a hostile kernel. Sender
allowlists matter because reachable agents have powerful tools. No browser
is installed in the VM; documented public-web fetching is the supported path.

## Optional add-ons

Install only after base acceptance; use each add-on's README/spec and human tests.

- [Discord](addons/discord/README.md): private multi-agent collaboration;
  retain bot-user versus role mentions and [human tests](addons/discord/TESTS.md).
- [Google for Hermes](addons/google-hermes/README.md) and
  [Google for OpenClaw](addons/google-openclaw/README.md): distinct credentials,
  APIs and consent paths; do not infer sending authority from exposed commands.
- [Signal](addons/signal/README.md): experimental; no fresh runtime acceptance
  is claimed by this documentation pass.
- [Hermes Skill-Share](addons/skill-share/README.md) and
  [OpenClaw Skill-Share](addons/skill-share-openclaw/README.md): support for a
  separate deployment-specific skills repository. Installing support does
  not automatically adopt that repository's root ground rules.
- [vLLM fallback](docs/failover.md): optional, unverified historical scope;
  do not assume a smaller fallback can accept the primary's full context.

## Document authority and support evidence

Use the [authority map](docs/README.md) and [repo boundaries](docs/repo-boundaries.md).
Secrets and owner files in ignored `config/`, `local/` and `archive/` are not
product material. Tracked STATUS, ops-split and mixed todo are the owner's
operational records; they remain in place, not fresh-clone validation.

[Baseline evidence](docs/baseline-evidence.md) preserves specific
named incidents and dated Linux/macOS results from the pre-edit revision.
[MACOS-RESULT](MACOS-RESULT.md) and [MACOS-TEST](MACOS-TEST.md) are dated evidence
and a checklist, not proof this revision passes. No new build or runtime tests
were run for this prose pass; [gotchas](docs/gotchas.md) keep their own expiry rule.

## Credit

[Pi](https://pi.dev), [OpenClaw](https://openclaw.ai),
[Hermes Agent](https://nousresearch.com), [Lima](https://lima-vm.io).
