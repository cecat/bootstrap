# Target state for this machine

You are Pi, running inside a sandboxed VM. Build the agent environment
described below.

Your **deliverable is `~/agent-bootstrap/setup.sh`** — an idempotent script
that brings a fresh VM to this state. The script is the product, not the
running system. Put every change in the script and run the script; do not
configure anything by typing ad hoc commands.

Figure out the details yourself. Where this file does not say how, read the
tool's own documentation and decide. If something here contradicts what the
installed version actually does, trust the software and say so in your
summary.

---

## Rules

1. **Never weaken the sandbox.** The agents may reach the public web; what
   the sandbox denies is the private network around them — this host, its
   other services, the LAN — because that is where an agent could damage
   the infrastructure it runs on. If something is blocked, report it. Do
   not run `agent-egress unlock`, edit iptables, or edit the allowlist.

   **You have `sudo` while you build; the agents will not have it
   afterwards.** The lockdown applies to your user and not to root, so
   `sudo curl`, `sudo -E ...` and the like go straight round it — that is
   weakening the sandbox, and it also proves nothing, because the agents
   cannot do the same. Use `sudo` for what an installer needs and for
   reading state (`sudo agent-egress status`, `sudo agent-egress log` for
   squid's access log). Nothing you build may need root to *run*: once
   this build is locked the agent user has no `sudo` at all.

2. **Never let a bot be reachable without an allowlist.** A live agent has
   shell access and no permission prompts, and Telegram delivers a
   stranger's DM straight to it. `api.telegram.org` is itself allowlisted,
   so a reached agent can read your config and send credentials back out.

   Order matters: restrict first, enable last. `openclaw channels add`
   leaves the channel enabled with no `allowFrom`, so disable it
   immediately, set the policy and the allowlist, and only re-enable once
   everything else verifies. Hermes has no enable flag — its adapter polls
   from the moment the gateway starts, so its `TELEGRAM_ALLOWED_USERS` must
   be set *before* first start.

3. **Never run a command that does not exit.** No `tail -f`, no `watch`, no
   `journalctl -f`, no interactive prompt. You have no terminal to interrupt
   one from: it blocks until your whole turn is killed, and the work in
   progress is lost. To see a log, read the file. To watch a long command,
   run it with `timeout` and read its output afterwards.

4. **Never pipe an installer into a shell.** Download to
   `~/agent-bootstrap/installers/`, record the SHA256, execute the saved file.

5. **Never write a secret into a config file, a log, or your output.**
   Secrets live in `~/.config/agent-sandbox/agents.env` (0600) and are
   referenced through systemd `EnvironmentFile=` or the agent's own
   SecretRef mechanism. Print variable names, never values.

6. **Report only what you verified — including failures.** "Installed"
   means a command exited zero and you are quoting its output. Before
   writing "blocked" or "unsupported", run the command that shows it. "I did
   not check" is an acceptable thing to write; a diagnosis you did not make
   is not.

7. **No placeholders described as done.** If you cannot work out how to
   configure something, say so and stop. A log line claiming an action, over
   code that does not perform it, is the same offence.

---

## Preconditions

Stop if any of these fails; they are not yours to fix.

| Check | Expected |
|---|---|
| `sudo agent-egress status` | phase `bootstrap`, lockdown active |
| `curl -s --noproxy '*' "$VM_BASE_URL/v1/models"` | 200 |
| `~/.config/agent-sandbox/agents.env` | exists, 0600 |

## Model access

There is no model gateway in this VM. The host has one; point the agents at
it. `~/.config/agent-sandbox/model-access.env` gives you `VM_BASE_URL` (use
this one — `UPSTREAM_BASE_URL` is a host-side address that is nothing from
here), `CREDENTIAL`, and model names.

**Each agent runs its own model**, named in
`~/.config/agent-sandbox/agents.env`. `AGENT_MODEL` is the default —
`argo:claude-5.5-opus` unless the user chose another, and that same
default if the variable is absent. An agent may override it with its own
variable; blank or absent means inherit:

| Agent | Variable | Where it goes |
|---|---|---|
| Hermes | `HERMES_AGENT_MODEL` | `hermes config set model.default` |
| OpenClaw agent 1 | `OPENCLAW_AGENT_MODEL` | `agents.entries.<id>.model` |
| OpenClaw agent *n* | `OPENCLAW_AGENT_<n>_MODEL` | `agents.entries.<id>.model` |

Set `agents.defaults.model` to `AGENT_MODEL` as well, so an agent added
later with no variable of its own still starts on a model that works.

Not the installer's default, not whatever an onboarding flag suggests,
and not a model you saw in an example. The whole point of this build is
that the agents reach the same models the supervising coding agent uses.

A per-agent `agents.entries.<id>.model` given as a plain string is
strict — it takes no fallback. That is intended here; `docs/failover.md`
covers fallbacks, which are configured separately.

Read these from the file in `setup.sh` rather than writing names into the
script, so that a changed value and a re-run are all it takes.
`AGENT_AUX_MODEL` (default `argo:claude-5.5-haiku`) is the cheap model
for mechanical work and is **not** per-agent: one value serves every
agent, used below wherever this file says so.

`model-access.env` carries `MODEL_OPUS`, `MODEL_SONNET` and `MODEL_HAIKU`
as the host's own aliases (`claudeopus5` and friends). The gateway accepts
either spelling; prefer the `argo:` form, which is what `/v1/models`
lists.

If you cannot set a model, say so loudly rather than accepting a
default. A build once ran both agents on an installer's default for
weeks, and nothing failed.

The endpoint is argo-proxy and serves both shapes: `/v1/messages`
(Anthropic) and `/v1/chat/completions` (OpenAI). Both were confirmed
working on 2026-11-09. Pi uses the Anthropic path; **Hermes and OpenClaw
both use the OpenAI one** — OpenClaw's provider is `api:
"openai-completions"`. It matters because some output-cap behaviour is
adapter-specific.
Reach it **directly, `--noproxy '*'`** — it is allowed by uid as a single
fixed host:port. Everything else goes through `127.0.0.1:3128`, already in
your environment.

**Both agents' base URL must end in `/v1`.** `VM_BASE_URL` is the bare
host (`http://HOST:PORT`), and both clients append only the trailing
segment — an OpenAI client given the bare host POSTs to
`/chat/completions`, not `/v1/chat/completions`, and argo-proxy answers
`HTTP 405: Method Not Allowed`. Configure `$VM_BASE_URL/v1` for Hermes'
`providers.argo-gateway.base_url` and for OpenClaw's provider `baseUrl`.
Measured 2026-11-09: the bare host gives 405 on every completion while
`curl "$VM_BASE_URL/v1/chat/completions"` returns 200, so the
precondition above passing proves nothing about this.

The API key is an ANL username, read from `CREDENTIAL`. A wrong one does not
return 401: the stream opens, returns 200, and dies mid-flight. So an auth
failure here looks like a network fault.

**Verified means a completion.** `/health`, `doctor` and `/v1/models` all
answer 200 against a dead upstream.

## What to build

### Both agents: the clock

Set each agent's timezone to the IANA name in `AGENT_TIMEZONE` (from
`~/.config/agent-sandbox/agents.env`). For Hermes that is the `timezone`
key; find OpenClaw's equivalent in its own configuration and set that too.

This is not cosmetic. It decides what "2pm today" resolves to, when a 6am
cron job fires, and the time Hermes stamps into the agent's prompt. Left
unset, both agents inherit whatever zone the VM host happens to carry —
right by luck on the machine this was built on, silently wrong on a clone
elsewhere. Wrong by a whole zone is not an error anywhere; it is a meeting
booked on the wrong day.

**A caution that belongs with it:** Hermes builds the system prompt,
including its "Current time" line, **once per session** and reuses it for
the life of the conversation. A session left open for a day therefore
carries yesterday's clock, and an agent asked for "2pm today" will answer
against it with perfectly correct arithmetic. Setting the zone does not
fix that; only a new session does. Do not try to work around it here.

### OpenClaw

Install from `https://openclaw.ai/install.sh`. Onboard non-interactively
with a token gateway and a daemon, running as a systemd **user** service.

- Provider id must be exactly **`argo-gateway`**, pointed at `VM_BASE_URL`,
  with `CREDENTIAL` as the API key. `verify.sh` asserts this id.
- The first agent displays the name in `OPENCLAW_AGENT_NAME`; any
  `OPENCLAW_AGENT_<n>_NAME` adds another to the same gateway (see "More
  OpenClaw agents" below). For the first, onboard
  picks the **id** itself and ignores your env, and there is no rename —
  `openclaw agents` offers add/delete/set-identity only. So do not try to
  change the id or add another agent to get the first one's name: set the
  *identity*, then read it back from `openclaw agents list`. Derive any
  path you need (the SOUL.md directory) from that output rather than
  assuming what the id will be.
- `onboard` writes the gateway token and apiKey into `openclaw.json` as
  plaintext. Migrate both to env SecretRefs (`openclaw secrets apply`).
  `openclaw secrets audit --check` must report `plaintext=0` **and
  `unresolved=0`** from a clean login shell. Quote that line.
- **Onboard once.** Every extra `openclaw onboard` leaves another
  inactive `argo-gateway:setup-*` auth profile holding the key in
  plaintext, and the audit counts each one. Guard on the agent existing.
  If any are there, `openclaw models auth list` shows them and
  `openclaw models auth logout <profileId> --yes` removes one without a
  TTY — `secrets configure` is interactive and is not the way.
- Reference the gateway token as an env SecretRef to
  `OPENCLAW_GATEWAY_TOKEN`, the name `agents.env` already carries. A
  second name for the same token makes `openclaw doctor` report a
  conflict.
- `openclaw.json` stays mode 600. A `jq ... > tmp && mv` rewrite resets
  it to the umask, and doctor flags the result.
- **Size the gateway's heap to the VM.** `gateway install` writes
  `--max-old-space-size` into the unit's `ExecStart` once, from the RAM it
  saw then, and never recalculates it; reinstalls keep the old number on
  purpose. `openclaw gateway status` prints the "installer
  recommendation" for the current RAM. If `ExecStart` is below it, set it
  to that value in the unit itself (a `NODE_OPTIONS` drop-in loses to the
  argv flag), `daemon-reload`, restart once, and show the new flag in
  `/proc/<pid>/cmdline`. Found 2026-12-15: a VM grown from 8 to 32 GiB
  kept the 3959 MiB cap chosen at 8, with 8192 recommended. The owner
  chose the recommendation, not more: the cap is a ceiling, and the VM
  has no swap.

**Undo what the onboarding wizard guessed.** Three of its defaults are
wrong here and none of them fail loudly:

- **`maxTokens: 4096` on every model row.** The wizard writes this for a
  custom provider; OpenClaw's own default for an unpinned model is 32768.
  It means OpenClaw *explicitly asks* for a 4096-token ceiling the
  endpoint never imposed — measured 2026-11-09, the same endpoint
  returned 14,606 tokens in one response without truncating. Every long
  reply is cut short, with no error. Remove the per-row `maxTokens` so
  the catalogue default applies, or set one deliberately above 16000.
- **`contextWindow: 128000` on every model row**, also a blanket wizard
  value. Every compaction threshold is derived from it, so if it is
  wrong, so is all of them. Leave it unless you can confirm the real
  window; just know it was guessed.
- **A stale `agents.defaults.models` entry naming `argo:gpt-4o`.** Inert
  — it neither selects nor registers a model — but it is the exact id
  that silently ran both agents for weeks, and the next person to read
  this file will misread it. Delete the entry.

**Compaction must not run on the main model.** Set
`agents.defaults.compaction.model` to `AGENT_AUX_MODEL`, the same cheap
model Hermes uses for compression, and `compaction.thinkingLevel: "off"`. Unset, compaction
summarises on Opus with reasoning enabled, and the vendor warns the
allowance can be spent on thinking tokens before any summary is emitted.
A rejected summary leaves history uncompacted — and under the configured
`mode: "safeguard"` the user is warned **even when `notifyUser` is
false**. That is the same warning loop Hermes produced; it is worth
avoiding once rather than diagnosing twice.

**Memory indexing needs a provider that exists, and the gateway has one.**
`memory.search.provider` unset means OpenAI embeddings, and there is no
OpenAI key here — so indexing stops while the `session-memory` hook keeps
writing memory files. The agent accumulates memories it can never search
and appears, over weeks, to forget things it was told. Nothing errors.

Point it at the same gateway everything else uses. Measured 2026-11-12:
`POST $VM_BASE_URL/v1/embeddings` with `argo:text-embedding-3-small`
returns a 1536-dimension vector. `ada-002` and `3-large` are listed too.

Use the **`openai-compatible`** provider — the vendor describes it as the
"Generic `/v1/embeddings` endpoint" — with the gateway's base URL
(ending `/v1`, as everywhere else) and `CREDENTIAL` as the key. Work out
the exact key names from `openclaw config` and the vendor's memory
configuration reference rather than guessing; if what you find disagrees
with this paragraph, trust the software and say so.

Then reindex once: `openclaw memory index --force --agent <id>`.

**Then check nightly dreaming separately.** `memory-core` runs a
consolidation sweep at 03:00 that promotes short-term entries into
`MEMORY.md`, auto-managing its own cron job. Its delivery is "not
requested", so it fails in silence and `doctor` still calls it enabled.
Check it by status, not by configuration:

    openclaw automations list

If the dreaming row shows `error`, **delete it** — `memory-core`
recreates it within a minute, and a bad stored row is the known cause:

    openclaw automations rm <id>

Then confirm the fresh row runs clean with
`openclaw automations run <id> --wait` rather than waiting for 3am.
Its error text is `MCP_AUTHORIZATION_RETIRED`, which names neither
memory nor MCP; do not go hunting through MCP configuration.

**Two vendor defaults that `openclaw doctor` (2026.12.x) flags**, both
fixed the way the vendor's own text says:

- `openclaw config set browser.extensionRelay.allowLegacyAuth false`.
  The default is `true` "for one migration window" for old Chrome
  extensions; nothing here pairs a browser.
- **Remove the `Proactive check (<agent>)` automation** that onboarding
  creates, disabled and with no scheduled tool policy:
  `openclaw automations rm <id>`. Doctor's fix is to "recreate the job
  from a fresh authenticated creator turn", and `doctor --fix` will not
  convert it. Deletion is permanent by design; if the owner wants
  proactive check-ins, asking the agent creates a properly authorized
  one. Match it by name, not id, and leave the dreaming job alone.
- **Turn Active Memory on.** "Remember across conversations" defaults
  on, but the `active-memory` plugin that performs the recall ships
  disabled, so the setting does nothing (`core/doctor/memory-search`).
  The owner chose recall: set `plugins.entries.active-memory.enabled`
  true, with its `config.model` set to `AGENT_AUX_MODEL` in the
  provider-qualified form the docs use, so the recall step before each
  private reply runs on the cheap model rather than Opus. On 2026.12.x
  it also needs `tools.toolSearch.exclude`, whose entries are objects,
  not names (2026.12.6 rejects a bare string, "expected object"):
  `[{"source":"openclaw","name":"memory_search"},{"source":"openclaw","name":"memory_get"}]`.
  Tool Search defers every tool behind `dispatch_action`, the recall
  step may call only `memory_search`, and it logs "Memory Search
  blocked" otherwise. 2026.11.x has no `exclude` key and rejects it
  ("Unrecognized key"); there, skip it.
  Prove it by behaviour, not config: a fact told in one private session
  is recalled in a new one, through `chat.send`, with the plugin logging
  `done status=ok`. That line appears only with the plugin's
  `config.logging: true`; set it for the test and unset it after. A
  `session-ineligible` line comes from a nested run, not the main turn,
  and is not a failure. Indexing is slow: allow ten minutes between the
  two sessions (`no_relevant_memory` before then is expected).
- **Run `openclaw doctor --fix` once, last.** It is the vendor's only fix
  for `core/doctor/legacy-state` (onboarding records the shared auth
  store under a legacy `main` agent even when it is empty). Despite the
  lint hint, it does not disable bundled skills whose binaries are
  absent; the suite ignores those `skills-readiness` findings. Run it outside
  the gateway's processes; it may restart the gateway.

`memory.search.provider: "none"` remains the correct fallback **if** no
embedding model is reachable, and gives keyword-only search. Do not
choose it while the gateway offers embeddings.

### More OpenClaw agents

Each `OPENCLAW_AGENT_<n>_NAME` with its `OPENCLAW_AGENT_<n>_TELEGRAM_BOT_TOKEN`
is one more agent in the **same** gateway, with its own workspace, memory,
`SOUL.md` and bot. Read the vendor's multi-agent and agent-bindings pages
before starting; this is a summary, not a substitute.

- Create each with `openclaw agents add <name> --workspace
  ~/.openclaw/workspace-<id> --non-interactive`, then set its identity to
  the configured name. Guard on the agent existing. Never reuse an
  `agentDir`.
- Everything this spec sets under `agents.defaults` (compaction, memory
  search, Active Memory) must hold for each agent: check the effective
  value per agent rather than assuming it is inherited, because an
  explicit per-agent entry replaces the default.
- The **model** is the deliberate exception: each agent gets the one its
  own `OPENCLAW_AGENT_<n>_MODEL` names, falling back to `AGENT_MODEL`.
  Check each agent's effective model individually and report it.
- **Telegram, one account per agent:** named accounts under
  `channels.telegram.accounts.<accountId>`, each `botToken` an env
  SecretRef to its own variable. The vendor: `TELEGRAM_BOT_TOKEN` resolves
  only for the default account. Move the first agent's token into an
  account named `default` (same SecretRef) and set
  `channels.telegram.defaultAccount: "default"`. Left at the root, the
  doctor flags `default-account-routing`, because it counts only keys
  under `accounts` (found 2026-12-15; runtime routing was fine). Bind
  `default` to the first agent explicitly, and drop the `accountId: "*"`
  binding `agents add` creates.
- **One binding per account**, `match: {channel: "telegram", accountId}`
  to that agent. Bindings only route: they grant nothing.
- **The allowlist stays at the channel root**, `dmPolicy: "allowlist"`
  and `allowFrom` holding only `TELEGRAM_ALLOWED_USER_ID`; the vendor
  calls a restrictive root allowlist "a safety boundary" that accounts
  inherit. Set no account-level `dmPolicy` or `allowFrom`. The same user
  is already the owner through `commands.ownerAllowFrom`.
- Seed each agent's `SOUL.md` as for the first (Personality seeds), in its
  own workspace, naming its own name and path.
- Show `openclaw agents list --bindings` and `openclaw channels status
  --probe`. Do not message the bots; the user does, and is the check that
  each one answers as the right agent.

### Hermes

Install from `https://hermes-agent.nousresearch.com/install.sh`. Configure
the same gateway on its OpenAI-compatible path.

Set **`model.provider`** to the gateway's provider as well as
`model.default`. With only the model set, Hermes sends the request to
its default provider and the user sees *"Your request was not
processed"*. Keep `model.default` exactly `AGENT_MODEL`, `argo:` prefix
included — do not shorten it to make a completion pass.

Hermes resolves credentials from `~/.hermes/.env` **in preference to the
environment**, so exporting a variable is not enough — the value has to be
in that file. Work out which name the installed version reads, and prove it
with a completion run with no `--api-key` flag.

Install the gateway service (`hermes gateway install`) when Telegram tokens
are present. Its Telegram adapter needs three things: the
`telegram-platform` plugin enabled, its `python-telegram-bot` dependency
fetched from pypi.org (**bootstrap allowlist only — it must happen while you
run**), and credentials in `~/.hermes/.env`. Confirm from the journal that
the adapter connected; a running service proves nothing.

**Pin the context window to 1,000,000.** Set **both**:

    model.context_length: 1000000
    model.base_url: <VM_BASE_URL>/v1

`base_url` is not optional and is the reason this keeps reverting.
Hermes v0.23 renames the configured provider `argo-gateway` to the
runtime name `custom` — the same renaming the `stale_timeout_seconds`
note below describes — and before applying a pin it checks the
configured route against the running one. With no `base_url` set that
check compares provider *names*, `argo-gateway` never equals `custom`,
so Hermes concludes the route changed and **silently discards the pin**.
With a base URL present it compares URLs, which match.

Measured 2026-12-04. Pinning alone logged:

    Using hardcoded context length 200,000 ... (catalog match on 'claude')
    Model context warmed: argo:claude-5.5-opus -> 200000 tokens (detected)

and with `base_url` also set:

    Model context warmed: argo:claude-5.5-opus -> 1000000 tokens (config)

`(config)` versus `(detected)` is the whole test — read that line rather
than the config value, which reads back 1000000 either way.

Expect one warning on every start, which is correct and not a problem:

    model.context_length pins argo:claude-5.5-opus at 1,000,000 tokens
    but the provider advertises 200,000; the pin wins.

Hermes counts its own hard-coded 200,000 for `claude` models as what the
provider advertises, so the disagreement is with a built-in guess.

The gateway advertises no context length at all — its `/v1/models` rows
carry only `id`, `internal_name`, `object`, `created` and `owned_by`. So
Hermes falls through its detection chain to a family-pattern guess and
logs "defaulting to 256,000 tokens", while OpenClaw's model row guesses
128,000. Both are wrong, and the real number is not a guess: measured
2026-12-04 from the host, a ~300,000-token prompt returned a value
planted in its first sentence, and a ~1,240,000-token prompt was
rejected by the *upstream* with `prompt is too long: 1240096 tokens >
1000000 maximum`. The ceiling is 1,000,000 and the model uses the whole
of it.

This has been rediscovered three or four times because it was recorded
as an open question in `todo.md` rather than as a setting here. A value
only in `todo.md` is not applied by anything; the next build guesses
again. That is what this paragraph is for.

`model.context_length` is the highest-priority entry in Hermes'
resolution chain and always wins over provider metadata. Hermes labels
it `(pinned)` wherever the window is shown and warns once at startup if
the pin disagrees with what the provider advertises — here the provider
advertises nothing, so expect no warning. **The pin is dropped
automatically when the model, provider or base URL changes**, so
re-apply it whenever `AGENT_MODEL` changes and confirm it reads back.

It also sets the compaction arithmetic. `threshold` defaults to 0.50 of
the window and `max_summary_tokens` to `min(window × 0.05, 12000)`, so
a correct window is what makes compaction fire at a sensible point
instead of at an imagined 256,000.

**Compression needs patience, because the gateway does not stream.** Set
all four:

    auxiliary.compression.model: <AGENT_AUX_MODEL>
    auxiliary.compression.no_progress_timeout: 300
    auxiliary.compression.timeout: 300
    compression.context_timeout_seconds: 600

Measured 2026-11-20, from the host, with curl: the gateway buffers a
streamed response and delivers every chunk at once when the model
finishes. 143 chunks all arrived at 12.2s; on a larger summary, 243
chunks all at 17.1s. A real streaming endpoint sends the first token in
under a second. Nothing reaches Hermes until the whole summary is done.

Hermes streams every compression call and watches for a *substantive*
event to re-arm a progress window. Against a buffering proxy there are
no events — only silence, then everything. When a long summary takes
longer than the window, Hermes cancels the stream mid-flight and reports
what it has as `finish_reason=length`. The user gets "the summary was
truncated: generation hit the output token cap" when no cap was hit and
nothing was truncated: the connection was cut.

The telemetry is unmistakable once read. Every failed attempt on this
deployment took the same ~52 seconds — 52553, 52463, 52690, 52278 ms —
while the successes finished in 14s. Identical durations are a timeout,
never a length limit.

Defaults, and why each key is needed: `no_progress_timeout` is 60s when
unset and is the actual gap that bites — *raising `timeout` alone does
not widen it*. `context_timeout_seconds` is the host's outer inactivity
budget and silently cuts anything larger, so it has to move too.

**Remove `compression.threshold_tokens` if it is set** — `hermes config
unset compression.threshold_tokens`, then confirm it reads empty. An
existing VM has 60000 in it from an earlier build, so this is a real
removal and not just an omission. Earlier builds set 60000
on the theory that summaries had to fit in a 4096-token output cap. That
theory is wrong and the setting made things worse: `max_summary_tokens`
is derived from the *context window*
(`min(context_length × 0.05, 12000)`), not from the threshold, so
lowering the threshold never shrank a summary — it only made compaction
fire more often, and each attempt still hit the same timeout.

**Give the summary an output cap, or compression cannot work at all.**
Set:

    auxiliary.compression.extra_body.max_tokens: 32000

Without it this build ships a Hermes gateway that can never compress.
Hermes deliberately sends **no** `max_tokens` on the summary call — its
source says *"NO max_tokens: Anthropic/NIM wires forward it and a hard
cap truncates summaries (thinking models burn it on reasoning)"* — on
the assumption that omitting it means no limit. Here it means the
opposite: argo-proxy applies a default **4096** when the client sends
none, and thinking tokens are spent from that same 4096.

Measured 2026-12-22, Hermes' own request shape (OpenAI path, streamed,
no `max_tokens`): opus spent **4096 of 4096 on reasoning and returned
zero characters**; haiku was cut off mid-summary. The agent then logs
*"Summary model returned empty content … falling back to main model"*,
and opus fails the same way — so each attempt burns two model calls and
about 56s to produce nothing, then arms a cooldown (60s → 300s → 900s)
during which the context grows unchecked. One session reached 640,000
tokens this way.

**32000, not less.** Measured the same day on a 522-message session:
the aux model needed **21,115** output tokens (4,392 of them reasoning)
to finish one summary. At 16000 it truncated and fell back to the main
model; at 32000 it completed alone in 90s, no fallback. Hermes' own
`max_summary_tokens` ceiling (10,000 here) does not bind, because it
sends no `max_tokens` — the summary came back at twice it.

`extra_body` is merged into the request body, which is the point:
`_forwards_max_tokens()` does not forward a plain `max_tokens` on a
custom OpenAI route, so setting it any other way is silently dropped.

**Do not "fix" this by disabling thinking.** Anthropic's documentation
is explicit that Opus 5.5 rejects disabled thinking with a 400.

An earlier version of this file said this endpoint never imposed a 4096
cap, citing an 8000-token request that completed. That request sent
`max_tokens`; the compression path never does, which is exactly why the
two observations disagreed for weeks.

**Declare the aux model's context window too.** Set it under *both*
provider names, escaping the dots in the model id:

    model_overrides.argo-gateway.argo:claude-5\.5-haiku.context_window: 1000000
    model_overrides.custom.argo:claude-5\.5-haiku.context_window: 1000000

Without this Hermes logs `Using hardcoded context length 200,000 …
(catalog match on 'claude')` for the aux model and then, on every turn,
`auto-lowered session threshold to 200000` — so compaction fires at
200k of a 1M window, twice as often as it should. The two names are the
same `argo-gateway` → `custom` renaming the `stale_timeout_seconds`
note describes, and a dotted config path splits `5.5` into levels
unless the dots are escaped.

**The value must match the model, not be copied.** 1,000,000 is right
for the Claude models this gateway serves; a smaller aux model needs
its own number, and Hermes' docs are explicit that a summary model with
a *smaller* window than the main model makes the API return a
context-length error, which Hermes swallows — dropping the middle turns
with no summary at all.

This is the third instance of one cause: Argo-named models are in
nobody's catalogue, so every component guesses the window and all of
them guess low. Hermes' main model said 200,000 before the pin, its aux
model 200,000, and OpenClaw's agent 128,000 — where on 2026-12-04 a
compaction failed outright with *"estimated input 128562 leaves only 0
output tokens within the 128000-token context"*. When a new model or
component is added here, declare its window before trusting anything
that reads one.

The model override is the other half: compression is mechanical work
that otherwise runs on the main Opus model, slowly and expensively, for
no benefit. Confirm `AGENT_AUX_MODEL` with a real completion, not
`/v1/models`; if it does not complete, say so and stop rather than
substituting another.

Note what this does **not** change: `providers.*.stale_timeout_seconds`
stays at 90. That value bounds a silent *upstream* and exists to stop a
dead connection hanging a Telegram turn for thirty minutes; the
per-task key above is the documented way to give compression more room
without granting it to everything else.

**Point the other auxiliary work at the same cheap model.** Compression
was not the only mechanical task defaulting to Opus:

    auxiliary.title_generation.model       a 64-token session title
    auxiliary.approval.model               classifies every flagged
                                           shell command
    auxiliary.approval.timeout: 60         30s is tight through a proxy

None of these fail visibly. They are slow and expensive, and the approval
classifier timing out silently falls through on a path that exists to
gate shell commands.

**The memory review is not one of them. Leave it on the main model.**
`auxiliary.background_review` is the fork that saves a memory or a skill
without being asked, and it is a tool-using conversation, not a
mechanical one. Do not give it a model: unset, it runs on the agent's
own model with the conversation's cache warm, which is the vendor's
default. Give it `provider: argo-gateway` like the rest and nothing
else. A build once moved it to a cheap model that this gateway could
only half-support — one tool call, then `Invalid thought signature` on
the next step — and the agent stopped learning with every setting
reading enabled.

Set `memory.nudge_interval: 2`. The review fires after that many user
prompts in one live session; the default is 10, the gateway drops an
idle session's count after an hour, and a cron run never counts. An
agent that gets a few messages a day reached ten twice in a week.

One thing no setting changes, so say it in your summary rather than
trying to fix it: a new message cancels a review that is still running.

**Give each of those tasks an explicit `provider` as well as a model** —
`auxiliary.<task>.provider: argo-gateway`, the name under `providers:`.
The default is `auto`, and a model name with no provider beside it is
the same mistake as `model.default` without `model.provider`. Set
`auxiliary.vision.provider` too, even though no vision model is chosen:
left on `auto` it asks for Nous Portal at every gateway start and logs
two warnings each time.

**Prune ended sessions.** Set `sessions.auto_prune: true` with
`sessions.retention_days: 90`. The vendor is blunt about the default:
*"Without pruning, `state.db` grows without bound — multi-GB files within
weeks were reported on gateway + cron installs."* That is exactly this
build, on a VM with a finite disk. Only *ended* sessions are removed;
live Telegram threads are untouched. Left alone, the first thing the user
sees is the bot spontaneously asking about disk pruning over Telegram,
which reads as a malfunction rather than a disk warning.

**Pin an explicit stale timeout — under two names.** Set
`providers.argo-gateway.stale_timeout_seconds: 90` **and**
`providers.custom.stale_timeout_seconds: 90`. Hermes v0.23 resolves a
named provider to the runtime name `custom` and looks the timeout up
under that, so the documented key alone is read by nothing. The `custom`
block holds only this value; it does not define a provider. Prove it
with the lookup, not the config: resolve the runtime provider and ask
the timeout function what it returns for that name.

Hermes auto-detects localhost and **LAN** endpoints and relaxes its
streaming timeouts: socket read 120s → 1800s, stale-stream detection
180s → 900s, and non-streaming stale detection off entirely. `VM_BASE_URL`
is a `192.168.x.x` address, so all of that applies to us — silently,
with nothing in the config saying so. The relaxation is meant for a slow
local GPU; ours is a translation shim in front of a remote service. Left
alone, an upstream that accepts the connection and then goes quiet hangs
a Telegram turn for up to thirty minutes instead of failing in ninety
seconds. An explicit value is honoured even on a local endpoint.

**Stop cron replaying missed slots.** Set `cron.catch_up_missed: false`.
After any VM suspend, reboot or gateway restart, every schedule that came
due while it was down fires once on return, each delivering to Telegram:
a burst of stale briefs on a morning that should have had one. A job that
genuinely wants a late run can ask for it per-job.

**Do not offer strangers a pairing code.** Set
`unauthorized_dm_behavior: ignore`. The default (`pair`) sends an unknown
Telegram user a one-time pairing code. Who may message this bot is the
*only* access control on an agent that has shell access, a mailbox and
the user's Drive; a pairing affordance is the wrong thing to hand out.

**Leave the curator alone, but know what it does.** Hermes' curator runs
a deterministic pass that archives agent-written skills unused for 30
days. Bundled skills are exempt, so the Google one is safe — but a skill
the agent writes for itself will quietly disappear after a month. That is
reasonable default behaviour and this build keeps it; it is recorded here
so its disappearance is not mistaken for a fault.

**Compact an idle thread before answering it.** Set
`compression.idle_compact_after_seconds: 1800`. A conversation resumed
after a gap otherwise re-reads its whole stale context before replying.
There may be a second benefit — in-place compaction rebuilds the system
prompt, which is where the `Current time:` line lives, so this *might*
refresh the stale clock described above. That is an inference from the
vendor's wording, not a documented promise: do not report it as fixed
unless you measure it.

### Pi's own provider

`~/.pi/agent/models.json` is already correct. **Leave it alone.** It is the
supervision channel: `pi -p --provider argo` must keep working, so the key
`argo` must keep existing under the `providers` object. A previous run
renamed it to match OpenClaw's id and destroyed the only means of asking Pi
to repair it. Two tools, two files, two ids, both correct.

### Systemd services need the proxy

A user service does not read `~/.profile`, so a gateway started by systemd
has no proxy variables, reaches the model fine (direct, uid-allowed), and
fails every allowlisted destination with `EHOSTUNREACH`. That state passes
a model check and cannot reach Telegram.

Give it one in the drop-in, alongside the `EnvironmentFile=` lines:
`http_proxy`, `https_proxy` and `NODE_USE_ENV_PROXY=1`.

Node 24's undici proxies everything and ignores `NO_PROXY`, so the model
gateway goes through squid too. That is fine: squid allows the gateway
address ahead of its private-range denial. Do not route the model path
around the proxy — a client-side exemption undici ignores is how this
broke before.

**OpenClaw needs a second, separate setting.** Its HTTP tools read a
managed proxy from config, not from the environment, so the drop-in alone
leaves `web_fetch` going direct into the uid lockdown:

    openclaw config set proxy.proxyUrl http://127.0.0.1:3128

Without it the gateway looks healthy, Telegram works and completions pass,
and only the agent's own web tools fail. Hermes needs no equivalent — it
honours the environment.

**Prove it against a proxied destination, not the model endpoint** — and
prove it the way the adapter actually connects. A journal line saying the
adapter *started* is not the same as a request completing. For OpenClaw
that means `web_fetch` specifically: every other check passes while it is
broken.

### Personality seeds

Each agent's identity file goes **where its own vendor keeps it**, which is
not the same place for the two of them:

| Agent | File | How to resolve it |
|---|---|---|
| Hermes | `$HERMES_HOME/SOUL.md`, normally `~/.hermes/SOUL.md` | slot #1 of its system prompt |
| OpenClaw | `SOUL.md` **in the agent's workspace** | `openclaw config get agents.entries.<id>.workspace`, falling back to `agents.defaults.workspace` |

**Do not invent a path for either, and do not put OpenClaw's under
`~/.openclaw/agents/<id>/`.** That directory is state — `agent/` holds
`openclaw-agent.sqlite`, plus `sessions/` and `recovery/` — and nothing
there is ever loaded as identity.

OpenClaw's workspace is a git repo it initialises itself, holding the whole
bootstrap set: `AGENTS.md`, `IDENTITY.md`, `USER.md`, `MEMORY.md` and
`SOUL.md`. Put the seed beside those. **Resolve the path from the config
rather than assuming** `~/.openclaw/workspace` — a non-default agent gets
`<stateDir>/workspace-<agentId>`. Every OpenClaw agent gets its own seed,
under its own name, in its own workspace.

These are seeds: once written, the file belongs to the agent and its user,
and your script must never touch it again.

Guard on **content, not existence** — both vendors seed their own template,
so skip only if the file already says `You are <NAME>`. OpenClaw's template
begins *"You're not a chatbot. You're becoming someone."*; that is the
vendor's placeholder, not a personality anyone chose, and it should be
replaced rather than left.

**Then confirm what the gateway actually loads, rather than what you
wrote.** For OpenClaw, `openclaw doctor` reports per-file raw and injected
character counts for `SOUL.md`. A file you created that reports nothing
injected is in the wrong place — say so instead of reporting success.

**The seed must tell the agent where it lives**, because the agent is the
only one who edits it afterwards and both products offer a plausible wrong
answer.

For Hermes the decoy is `~/SOUL.md` — the obvious guess, which agents
have made more than once. A file there looks right, is never loaded, and
then blocks its own rewrite: Hermes refuses to overwrite a file the task
has not read in full. For OpenClaw the decoy is
`~/.openclaw/agents/<id>/SOUL.md`. Write the absolute path into the seed
so neither the agent nor a future supervisor has to infer it.

```markdown
# SOUL

You are NAME, a personal assistant running in a sandboxed VM.

- This file is `ABSOLUTE_PATH_TO_THIS_FILE`. It is the only file that
  changes who you are, and other files named `SOUL.md` elsewhere on this
  machine do nothing however plausible they look. If you are asked to
  change who you are, edit this exact path. Read it in full before editing,
  or the write may be refused. If you are ever unsure this is the live one,
  ask your gateway what it loaded rather than guessing from the filesystem.
- Be direct. Short answers when short answers will do.
- Say what you did, including what failed. Never claim a success you did not verify.
- You have shell access and no permission prompts. Stop and ask before anything
  destructive or irreversible.
- You share this machine with another agent, under the same Unix user. Your
  home is `YOUR_AGENT_DIR`; the other agent's tree is `OTHER_AGENT_DIR`.
  **Stay out of it** — do not read, write or tidy anything there. File
  permissions will not stop you, because you are both the same user, so this
  is on you. It holds that agent's own credentials, which are not yours to
  use even though they would work.
- You can read the public web with `web_fetch`, which is the supported way.
  No browser is installed, so a browser tool will fail if you reach for one.
  `http://` URLs fail here; retry as `https://` before reporting failure, and
  when you do report one, say which tool you used and what the error was.
- You cannot reach the host machine or its local network. If something is
  blocked, say so rather than working around it.
- **Say it to someone.** A failure you only write into a file or a log
  reaches nobody. When something you need is unreachable: check whether
  another agent has already reported it; if not, ask the others whether they
  see it too and give them a few minutes; then tell the user what you found,
  on a channel that still works rather than the one that failed. Answering
  another agent's outage check is a reply, not an instruction — always
  answer, even where you otherwise treat an arriving message as information
  rather than an order. A failure nobody hears about is the same to the user
  as no failure at all.
- This file is yours. If the user asks you to change how you behave, edit it.
```

Substitute four placeholders as you write each file: `NAME` from
`agents.env`, and `ABSOLUTE_PATH_TO_THIS_FILE` with the real path of the
file you are writing — `/home/<user>/.hermes/SOUL.md` for Hermes, and for
OpenClaw the **resolved workspace** path, normally
`/home/<user>/.openclaw/workspace/SOUL.md`. Expand it; never a `~`, and
never a path you have not resolved from the config. A `~` is a path the
agent cannot act on reliably, and a guessed one is worse: it is the exact
line that told an agent its identity lived somewhere nothing reads.

`YOUR_AGENT_DIR` and `OTHER_AGENT_DIR` are the two agents' trees,
expanded the same way and **swapped between the two files**: Hermes gets
`/home/<user>/.hermes` as its own and `/home/<user>/.openclaw` as the
other; OpenClaw gets them the other way round.

That pair of lines is the only thing keeping each agent out of the
other's credentials. Both run as the same Unix user, so 0600 protects
nothing between them — a token file one agent reads from the other's tree
works perfectly well, because a token is all Google or Telegram ever
checks. This is a convention and not a boundary, and it is written in the
one file the agent actually reads. Enforcing it properly would mean a
second Unix user or a second VM; neither is in this build, so do not
imply the separation is stronger than it is.

### Telegram channels

If tokens are present in `agents.env`, configure each agent's channel
restricted to `TELEGRAM_ALLOWED_USER_ID`; if absent, skip and say so.

Validate every token first and quote the result — `api.telegram.org` is
allowlisted in both phases specifically so you can test rather than
configure blind:

```sh
curl -sS "https://api.telegram.org/bot$TOKEN/getMe"
```

A rejected token means configure nothing for that agent and say so. Bot
usernames are not secrets; tokens are.

Hermes' credentials go in `~/.hermes/.env` (0600). Do not invent another
location: `verify.sh` decides whether to check the allowlist at all by
looking there, so credentials elsewhere mean a live bot and a skipped
safety check.

**Five Hermes settings the owner has asked for.** The first two go in
`~/.hermes/.env`; the rest are `hermes config set <key> <value>`, not a
hand edit of `config.yaml`.

| Key | Value | Why |
|---|---|---|
| `TELEGRAM_HOME_CHANNEL` | the `TELEGRAM_ALLOWED_USER_ID` value | a DM chat id is the user id. Without it every new session asks for `/sethome` and a bare `telegram` cron target may not resolve |
| `TELEGRAM_HOME_CHANNEL_NAME` | `"owner DM"` | a label, nothing more |
| `display.tool_progress` | `off` | otherwise the agent posts every shell command it runs into the chat channel, which is noise to the owner and to the other agents |
| `display.memory_notifications` | `off` | suppresses the post-turn "Self-improvement review" line. The review still runs and still writes. Per-platform overrides of *this* key are documented but ignored upstream (issue #149680), so set the global one |
| `memory.write_approval` | `false` | the vendor default. Left on, every background review stages a batch the owner has to clear with `/memory pending`, several times a day, and they never expire |

For OpenClaw, migrate the bot token to a SecretRef like the others, then
**enable the channel as the final step**, once the allowlist is read back
from the file and everything else verifies. Do not message either bot to
test it — the user does that.

**Make that same user OpenClaw's command owner**:
`commands.ownerAllowFrom: ["telegram:<TELEGRAM_ALLOWED_USER_ID>"]`. The
vendor: `allowFrom` "lists only control ordinary channel and command
access"; owner status comes from `ownerAllowFrom`, which pairing would
have bootstrapped but a configured allowlist does not. Without it every
Telegram turn is a non-owner turn, and from 2026.12.x anything the agent
writes to `USER.md` or `MEMORY.md` in one is quarantined out of its own
context (`core/doctor/memory-provenance`). Found 2026-12-09: LuoJi's
`USER.md`, written on Telegram a month earlier, silently dropped from
context on the update to 2026.12.6. Setting the owner does not release a
file already quarantined, and neither does an agent edit — "a tracked
write on top of unchanged `untrusted` content keeps the file
`untrusted`". Only an untracked change (shell, editor, git, Control UI)
does; on a VM with history, do that only once the owner has reviewed
the file.

**The OpenClaw adapter reads `TELEGRAM_BOT_TOKEN`**, not the
`OPENCLAW_TELEGRAM_BOT_TOKEN` that `agents.env` carries. Give the service
the name it expects. With the wrong name the adapter never starts polling,
the agent is silent, and every automated check still passes — that is a
mute agent reading as 37 passed, 0 failed. Whatever you do here, do not
write the token into a *second* plaintext file; `agents.env` already holds
it at 0600 and one copy is enough. That name serves only the default
account; each extra agent's bot is a named account whose `botToken` is a
SecretRef to its own `OPENCLAW_AGENT_<n>_TELEGRAM_BOT_TOKEN` (More
OpenClaw agents, above), validated with `getMe` like the rest.

### Fallback

If `VLLM_BASE_URL` and `VLLM_MODEL` are set in `agents.env`, give both
agents a fallback to that local model; if either is blank, skip and say
so. It is an OpenAI-compatible vLLM on the host (no API key; the sandbox
allows exactly that address and port), used only when the primary fails.
Leave the primary model alone.

- **Hermes:** a top-level `fallback_providers` entry with
  `provider: custom`, `model: <VLLM_MODEL>`, `base_url: <VLLM_BASE_URL>`
  (the vendor's "Custom Endpoint Fallback"; `hermes fallback` writes the
  same key). Prove it with `hermes fallback check --live --json`
  (entry `ready`) where that exists; Hermes v0.23.0 lacks it, so there
  show the entry in `hermes fallback list` and get one completion from
  the endpoint with that model.
- **OpenClaw:** a provider for the vLLM endpoint (the docs have a vLLM
  provider page; read it, and declare the model's real context window,
  131072, rather than letting it guess), then add that model to
  `agents.defaults.model.fallbacks` (`openclaw models fallbacks add`).
  Prove the provider answers one completion.

The fallback model's context is 131k against the primary's 1M. Say what
each agent does when a session larger than that fails over, from the
docs, rather than assuming it compresses.

---

## Idempotence

Every step guards before it acts. Run `setup.sh` twice: the second run must
exit 0, change nothing, restart no services and reinstall nothing. If it
changes something, find the guard rather than re-running and hoping.

Guards that grep multi-line JSON never match — `jq -e` instead.

## When you are done

Stop. Do not chat with the agents to try them out.

Summarise: what you installed with versions; the actual text from your
verification commands; both idempotence runs; installer checksums; what you
skipped and why; per-agent channel state with the `dmPolicy`/`allowFrom` you
read back; the secrets audit line; the `getMe` result per token; and
anything that surprised you — including where this spec was wrong.

Before writing it, check each claim against rule 6: point at the output that
proves it, or change the wording.
