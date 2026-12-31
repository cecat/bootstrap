# Target state for this machine

You are Pi, running inside a sandboxed VM. Build the agent environment
described below.

Your **deliverable is `~/agent-bootstrap/setup.sh`** — an idempotent script
that brings a fresh VM to this state. The script is the product, not the
running system. Put every change in the script and run the script; do not
configure anything by typing ad hoc commands.

Read the tool's documentation for unspecified details. If the installed
version contradicts this file, follow the software, keep every other
requirement, and report the exact discrepancy and evidence in your summary.

---

## Rules

1. **Never weaken the sandbox.** Public web is allowed; the host, its other
   services and private LAN are denied. Report blocks; never run
   `agent-egress unlock` or edit iptables/allowlists.

   **You have `sudo` while you build; the agents will not have it
   afterwards.** The lockdown applies to your user and not to root, so
   `sudo curl`, `sudo -E ...` and the like go straight round it — that is
   weakening the sandbox, and it also proves nothing, because the agents
   cannot do the same. Use `sudo` for what an installer needs and for
   reading state (`sudo agent-egress status`, `sudo agent-egress log` for
   squid's access log). Nothing you build may need root to *run*: once
   this build is locked the agent user has no `sudo` at all.

2. **Never let a bot be reachable without an allowlist.** Agents have shell access
   without permission prompts; Telegram can deliver strangers' DMs and
   carry stolen credentials out through its allowed API.

   Order matters: restrict first, enable last. `openclaw channels add`
   leaves the channel enabled with no `allowFrom`, so disable it
   immediately, set the policy and the allowlist, and only re-enable once
   everything else verifies. Hermes has no enable flag — its adapter polls
   from the moment the gateway starts, so its `TELEGRAM_ALLOWED_USERS` must
   be set *before* first start.

3. **Never run a command that does not exit.** No `tail -f`, `watch`,
   `journalctl -f` or prompts: nothing can interrupt them, so the turn is
   killed and its work lost. Read log files; use `timeout` for long commands
   and inspect output.

4. **Never pipe an installer into a shell.** Download to
   `~/agent-bootstrap/installers/`, record the SHA256, execute the saved file.

5. **Never write plaintext secrets into configuration except the specifically
   required credential stores and immediately migrated onboarding output below.**
   Never write secrets to logs or reports. The central source is
   `~/.config/agent-sandbox/agents.env` (0600); services use
   `EnvironmentFile=` and OpenClaw uses env SecretRefs. Hermes' required
   `~/.hermes/.env` (0600) is the vendor credential-store exception described
   below, not permission to invent other copies. Onboarding's temporary
   plaintext must be migrated immediately and audited before channel exposure.
   Print variable names, never values; keep secrets out of command arguments.

6. **Report verified evidence, including failures.** "Installed" requires
   exit zero and quoted output; "blocked/unsupported" requires the showing
   command. Say "not checked" rather than inventing a diagnosis.

7. **No placeholders reported as done.** If configuration cannot be resolved,
   report and stop. Logs claiming actions absent from code are not evidence.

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

Use the selected model, not an installer/onboarding/example default.

A per-agent `agents.entries.<id>.model` given as a plain string is
strict — it takes no fallback. That is intended unless the optional vLLM
fallback below is configured; then use the object form with the selected
`primary` and its own `fallbacks`. `docs/failover.md` records the separate
fallback deployment and its unproven-switch limitations.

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

Argo-proxy serves `/v1/messages` (Anthropic, Pi) and
`/v1/chat/completions` (OpenAI, Hermes/OpenClaw), confirmed 2026-11-09.
OpenClaw uses `api: "openai-completions"`; output caps are adapter-specific.
Shell requests use `--noproxy '*'` for the uid-allowed fixed host:port;
other traffic uses environment proxy `127.0.0.1:3128`. Service routing is
specified separately below.

**Client base URLs end `/v1`:** `VM_BASE_URL` is bare `http://HOST:PORT`;
set `$VM_BASE_URL/v1` for Hermes `providers.argo-gateway.base_url` and
OpenClaw `baseUrl`. Clients append the trailing API segment. Measured
2026-11-09: every bare-host completion returned `HTTP 405: Method Not Allowed`
at `/chat/completions`; `curl "$VM_BASE_URL/v1/chat/completions"` returned 200.
The model-list precondition does not prove this route works.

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

Timezone controls relative dates, scheduled work and prompt timestamps.
Do not rely on an inherited host zone: it may be silently wrong on a clone.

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
- First agent: use `OPENCLAW_AGENT_NAME` for display identity. Onboarding
  chooses its id and offers no rename (add/delete/set-identity only); do not
  add a replacement agent. Set identity and read back `openclaw agents list`.
  Derive workspace/SOUL paths from that output, never an assumed id.
  Extra `OPENCLAW_AGENT_<n>_NAME` agents share this gateway (see below).
- `onboard` writes the gateway token and apiKey into `openclaw.json` as
  plaintext. Migrate both to env SecretRefs (`openclaw secrets apply`).
  `openclaw secrets audit --check` must report `plaintext=0` **and
  `unresolved=0`** from a clean login shell. Quote that line.
- **Onboard once**, guarded on agent existence. Repeated onboarding leaves
  plaintext `argo-gateway:setup-*` profiles counted by the audit. Inspect with
  `openclaw models auth list`; remove with
  `openclaw models auth logout <profileId> --yes`, not interactive
  `secrets configure`.
- Reference the gateway token as an env SecretRef to
  `OPENCLAW_GATEWAY_TOKEN`, the name `agents.env` already carries. A
  second name for the same token makes `openclaw doctor` report a
  conflict.
- `openclaw.json` stays mode 600. A `jq ... > tmp && mv` rewrite resets
  it to the umask, and doctor flags the result.
- **Size the gateway heap to the VM.** `gateway install` writes
  `--max-old-space-size` to unit `ExecStart` once; reinstalls keep it.
  Compare with `openclaw gateway status`'s current installer recommendation.
  If lower, set that value in the unit (`NODE_OPTIONS` loses to argv),
  `daemon-reload`, restart once, and show `/proc/<pid>/cmdline`.
  Found 2026-12-15: growing 8→32 GiB kept 3959 MiB, versus recommended 8192.
  Owner chose the recommendation, not more: it is a ceiling; VM has no swap.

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

**Compaction is version-dependent.** Read the installed version's schema
and compaction documentation before configuring a model override. On versions
supporting `agents.defaults.compaction.model`, set it to `AGENT_AUX_MODEL`
and `compaction.thinkingLevel: "off"` where supported. Do not write rejected
or retired keys and call them effective.

The repository's dated compatibility record says 2026.12.6 accepted the model
key, while 2026.12.21 retired it. Current vendor documentation says built-in
compaction uses the session's own model and account; a different engine is a
separate context-engine choice, not an implicit requirement to install one.
For such a version, report session-model compaction and the unavailable
auxiliary override plainly. Do not silently claim cheap-model compaction.

The original rationale remains: thinking can exhaust a summary allowance,
leaving history uncompacted and producing safeguard warnings even with
`notifyUser: false` in the recorded version. Preserve this failure evidence,
but use the installed version's documented warning/compaction semantics.

**Memory indexing:** unset `memory.search.provider` selects OpenAI embeddings
without a key, while `session-memory` still writes files. The agent accumulates
unsearchable memories and appears over weeks to forget what it was told,
without errors. Configure the
`openai-compatible` provider (generic `/v1/embeddings`) at `$VM_BASE_URL/v1`
with `CREDENTIAL`. Resolve exact keys from installed config/vendor memory
reference; follow software and report discrepancies rather than guess.

Measured 2026-11-12: `argo:text-embedding-3-small` returns a 1536-dimension
vector from `POST $VM_BASE_URL/v1/embeddings`; `ada-002` and `3-large` are
also listed. Reindex once: `openclaw memory index --force --agent <id>`.

**Check nightly dreaming by status, not enabled config.** `memory-core`
manages its 03:00 consolidation job promoting entries to `MEMORY.md`; delivery
is "not requested", so failure can be silent while doctor reports enabled.

1. Inspect `openclaw automations list`.
2. If the dreaming row is `error`, remove it with
   `openclaw automations rm <id>`; memory-core recreates it within a minute.
3. Confirm the new row runs clean with `openclaw automations run <id> --wait`.

A bad stored row is the known cause of `MCP_AUTHORIZATION_RETIRED` here;
do not infer an MCP-config defect from that message. Keep this job distinct
from the unwanted onboarding proactive-check row below.

**Vendor defaults and final doctor (2026.12.x):**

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
processed"*. Set `model.default` to `HERMES_AGENT_MODEL` when nonblank,
otherwise `AGENT_MODEL`, as the selection table requires. Preserve the full
selected name including `argo:`; do not shorten it to make a completion pass.

Credentials resolve from `~/.hermes/.env` before exported environment.
Discover the installed variable name, put it in that file, and prove a
completion without `--api-key`; an export alone is insufficient.

Install the gateway service (`hermes gateway install`) when Telegram tokens
are present. Its Telegram adapter needs three things: the
`telegram-platform` plugin enabled, its `python-telegram-bot` dependency
fetched from pypi.org (**bootstrap allowlist only — it must happen while you
run**), and credentials in `~/.hermes/.env`. Confirm from the journal that
the adapter connected; a running service proves nothing.

**Pin a window verified for the selected model and serving route.** The
1,000,000 value below is the recorded 2026-12-04 Opus-route example, not a
universal value for `HERMES_AGENT_MODEL` or other selected models. Preserve
both context pin and base URL; for another model use its evidenced capacity.
If capacity is unknown, report it as unverified rather than invent a window,
change the selected model, or claim the window requirement is satisfied.

Recorded configuration for that route:

    model.context_length: 1000000
    model.base_url: <VM_BASE_URL>/v1

Hermes v0.23 maps configured `argo-gateway` to runtime `custom`.
Without `base_url`, route comparison uses those unequal names and silently
discards the pin; with it, matching URLs preserve the pin. Keep both keys.

Measured 2026-12-04. Pinning alone logged:

    Using hardcoded context length 200,000 ... (catalog match on 'claude')
    Model context warmed: argo:claude-5.5-opus -> 200000 tokens (detected)

and with `base_url` also set:

    Model context warmed: argo:claude-5.5-opus -> 1000000 tokens (config)

`(config)` versus `(detected)` is the whole test — read that line rather
than the config value, which reads back 1000000 either way.

A disagreement warning may appear; it is not proof the pin failed.
Hermes v0.23.0 warns once per model/pin within a process, not unconditionally
on every start. The recorded warning was:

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

Keep the pin in this build contract: a value only in `todo.md` is not applied.

`model.context_length` is the highest-priority explicit pin. Hermes v0.23.0
uses `(pinned)` on rendered window displays; that is distinct from the dated
`(config)` warming log above. Its warning helper treats endpoint/disk caches
and the hardcoded catalog as advertised sources, so missing window metadata
in `/v1/models` does not imply no warning. Check effective runtime window,
not warning presence alone. Pin applicability is route-sensitive: re-apply
and confirm it after selected model, provider or base-URL changes.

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

Hermes re-arms compression progress on substantive streaming events.
A buffering proxy supplies none until completion, so the progress timeout
can cut the connection and misleadingly report `finish_reason=length` /
"the summary was truncated: generation hit the output token cap". In that
buffering-timeout incident no cap was hit and nothing was truncated; the
connection was cut.

The telemetry is unmistakable once read. Every failed attempt on this
deployment took the same ~52 seconds — 52553, 52463, 52690, 52278 ms —
while the successes finished in 14s. Identical durations are a timeout,
never a length limit.

`no_progress_timeout` defaults to 60s; raising `timeout` alone does not
widen it. `context_timeout_seconds` is the outer inactivity budget and
must also increase. Ordinary upstream stale timeouts remain 90s.

**Remove `compression.threshold_tokens`:** run
`hermes config unset compression.threshold_tokens` and confirm empty.
Existing installs have 60000 from the mistaken 4096-output-cap theory;
this requires removal, not omission. Summary size derives from the window
(`min(context_length × 0.05, 12000)`), not the threshold. Lowering it only
made compression fire more often without shortening summaries/timeouts.

**Give the summary an output cap, or compression cannot work at all.**
Set:

    auxiliary.compression.extra_body.max_tokens: 32000

Hermes omits summary `max_tokens`: its source says "NO max_tokens:
Anthropic/NIM wires forward it and a hard cap truncates summaries
(thinking models burn it on reasoning)". Argo-proxy instead defaults an
omitted cap to **4096**, including reasoning; omission is not unlimited.

**Measured 2026-12-22, OpenAI streamed request without max_tokens:**
- Opus spent 4096/4096 on reasoning, returned zero characters; Haiku truncated.
- "Summary model returned empty content … falling back to main model"
  and the fallback main Opus model failed the same way. This caused two
  calls/~56s per failure, cooldown 60s → 300s → 900s, and one
  session reached 640,000 tokens unchecked.
- On a 522-message session, aux needed 21,115 output tokens (4,392 reasoning).
  16000 truncated/fell back; **32000 completed alone in 90s**.
- Hermes' observed `max_summary_tokens` ceiling (10,000 here) did not bind:
  no request cap was sent and the summary used twice that budget.

Use `extra_body`: it merges into the request, while `_forwards_max_tokens()`
drops plain `max_tokens` on a custom OpenAI route. Do not disable thinking:
Opus 5.5 rejects it with HTTP 400. The earlier contrary 8000-token experiment
explicitly sent `max_tokens`, unlike compression; retain that distinction.

**Declare the selected aux model's verified window too.** The following
Haiku keys/values are the historical configuration example; the Opus probe
above does not independently establish Haiku capacity. Confirm the selected
aux model's serving window before applying a value. If it is unverified,
**block that auxiliary-window configuration and report the missing evidence
and the history-loss risk**;
do not apply the historical value as a default or silently accept a catalog
guess. Continue unrelated authorized work, but do not claim this configuration
or complete acceptance passed. Do not substitute a model or change fallback
policy to avoid the block. The examples below are evidence, not instructions
to bypass it. Use both provider names where required by the installed version,
escaping dots in the actual model id:

    model_overrides.argo-gateway.argo:claude-5\.5-haiku.context_window: 1000000
    model_overrides.custom.argo:claude-5\.5-haiku.context_window: 1000000

Without this Hermes logs `Using hardcoded context length 200,000 …
(catalog match on 'claude')` for the aux model and then, on every turn,
`auto-lowered session threshold to 200000` — so compaction fires at
200k of a 1M window, twice as often as it should. The two names are the
same `argo-gateway` → `custom` renaming the `stale_timeout_seconds`
note describes, and a dotted config path splits `5.5` into levels
unless the dots are escaped.

**The value must match the model and route, not be copied.** The historical
1M configuration is not proof for every Claude alias or a smaller aux model.
Hermes' docs are explicit that a summary model with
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

Compression is mechanical work: use `AGENT_AUX_MODEL`, verified by a
real completion rather than `/v1/models`. If it fails, report and stop;
do not silently substitute another model.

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

These defaults fail quietly; an approval-classifier timeout can fall through
on the path intended to gate shell commands.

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

**Give each task an explicit `provider`; mechanical tasks also get a model.**
Keep the background-review no-model exception above and do not choose a vision
model merely to set its provider. Use
`auxiliary.<task>.provider: argo-gateway`, the name under `providers:`.
The default is `auto`, and a model name with no provider beside it is
the same mistake as `model.default` without `model.provider`. Set
`auxiliary.vision.provider` too, even though no vision model is chosen:
left on `auto` it asks for Nous Portal at every gateway start and logs
two warnings each time.

**Prune ended sessions:** `sessions.auto_prune: true`,
`sessions.retention_days: 90`; live Telegram threads remain untouched.
Vendor evidence: unpruned `state.db` reached multi-GB within weeks on
Gateway/cron installs. Otherwise the bot may ask about disk pruning on Telegram.

**Pin upstream stale timeout under both names:**
`providers.argo-gateway.stale_timeout_seconds: 90` and
`providers.custom.stale_timeout_seconds: 90`. Hermes v0.23 resolves the
configured provider to runtime `custom`; that block contains only this timeout,
not a provider definition. Prove runtime provider/function lookup, not config.

Localhost/LAN auto-detection relaxes socket read 120s→1800s, stale-stream
180s→900s, and disables non-streaming stale detection. `VM_BASE_URL`'s
`192.168.x.x` route triggers this silently. It is a translation shim for
remote service, not a slow local GPU: otherwise a quiet upstream can hang
Telegram thirty minutes rather than fail in ninety seconds. Explicit timeout
is honoured even for local endpoints; compression budgets remain separate.

**Disable missed-slot replay:** `cron.catch_up_missed: false` prevents
one stale run per missed schedule after suspend/reboot/restart, delivered
to Telegram. Jobs intentionally wanting late runs can opt in per-job.

**No stranger pairing:** `unauthorized_dm_behavior: ignore`, not default
`pair`, which sends unknown Telegram users a one-time code. Sender access
is the only access control on an agent with shell, mailbox and Drive capabilities.

**Keep the curator default:** it archives agent-written skills unused
for 30 days; bundled skills, including Google, are exempt. Report this
expected disappearance rather than treating it as a fault.

**Compact idle context:** `compression.idle_compact_after_seconds: 1800`
avoids rereading the entire stale thread on return. A rebuilt system prompt
might refresh `Current time:`; that is inference, not a documented promise.
Do not report clock refresh fixed without measurement.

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

**Resolve paths, never invent them.** `~/.openclaw/agents/<id>/` is state:
`agent/` holds `openclaw-agent.sqlite`, with `sessions/` and `recovery/`;
it is not loaded as identity. OpenClaw initializes its workspace as a git
repo with AGENTS/IDENTITY/USER/MEMORY/SOUL files; put each agent's seed there,
under its own name. Non-default workspaces may be
`<stateDir>/workspace-<agentId>`, not `~/.openclaw/workspace`.

These are seeds: once written, the file belongs to the agent and its user,
and your script must never touch it again.

Guard on **content, not existence** — both vendors seed templates.
An existing `You are <NAME>` seed is adopted and must be preserved; a later
name change does not authorize replacing it. Preserve other user/agent-edited
identity content too. Replace only an identified untouched vendor placeholder,
not any file merely lacking the current name. OpenClaw's placeholder begins
*"You're not a chatbot. You're becoming someone."*. If adoption/template status
is uncertain, report and stop that write rather than overwrite personality.

**Then confirm what the gateway actually loads, rather than what you
wrote.** For OpenClaw, `openclaw doctor` reports per-file raw and injected
character counts for `SOUL.md`. A file you created that reports nothing
injected is in the wrong place — say so instead of reporting success.

**Write the seed's absolute live path into it.** Hermes' decoy `~/SOUL.md`
has repeatedly looked plausible but is never loaded; it can also block
rewrites because Hermes requires a full prior read. OpenClaw's decoy is
`~/.openclaw/agents/<id>/SOUL.md`. Neither agent nor supervisor should infer
identity from a plausible filename.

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

Substitute all four placeholders: `NAME` from `agents.env`, the resolved
`ABSOLUTE_PATH_TO_THIS_FILE`, `YOUR_AGENT_DIR` and `OTHER_AGENT_DIR`.
Use expanded `/home/<user>/...` paths, never `~` or guesses. Hermes uses
`.hermes` as its tree and `.openclaw` as the other; OpenClaw reverses them.
Its SOUL path is the resolved workspace; Hermes' is its resolved home.

The tree convention prevents credential mixing, **not enforced isolation**:
0600 cannot separate agents sharing one Unix user, and a copied Google or
Telegram token still works. Enforced separation would require another Unix
user or VM, neither part of this build. Do not imply a stronger boundary.

### Telegram channels

For the supported fresh base build, every configured agent needs its own
Telegram token and the numeric `TELEGRAM_ALLOWED_USER_ID`. Host bootstrap
stops for missing required values and rejects invalid/duplicate tokens;
an unreachable token check is still unverified, not a pass. Validate inside
this build before enabling channels. Missing, rejected or unchecked credentials
prevent complete channel acceptance: report the specific blocked agent/channel,
leave it unexposed, and do not claim the fresh build's human round-trip passed.

Only an explicitly scoped partial/recovery task may skip an absent channel;
report the skip and do not treat it as complete base-build acceptance. For
valid tokens, configure each channel restricted to `TELEGRAM_ALLOWED_USER_ID`.

Validate every token first and quote the result — `api.telegram.org` is
allowlisted in both phases specifically so you can test rather than
configure blind:

```sh
printf 'url = "https://api.telegram.org/bot%s/getMe"\n' "$TOKEN" \
  | curl -sS --max-time 20 -K -
```

Pass the URL on stdin as above, not curl's command line; keep shell tracing
and verbose URL logging off. Report the parsed getMe result, never the token
or an error body that repeats its URL. This follows the host token-check script.

A rejected token means configure no reachable channel for that agent and
report the rejection; it does not silently authorize removing that agent
from the requested roster. Bot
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

**Set OpenClaw command ownership:**
`commands.ownerAllowFrom: ["telegram:<TELEGRAM_ALLOWED_USER_ID>"]`.
`allowFrom` controls ordinary access, not owner status; configured allowlists
do not bootstrap ownership as pairing does. Without it, every Telegram turn
is non-owner; writes to `USER.md`/`MEMORY.md` are quarantined from context
on 2026.12.x (`core/doctor/memory-provenance`).

Found 2026-12-09: LuoJi's `USER.md`, written on Telegram a month earlier,
silently disappeared from context after updating to 2026.12.6. Setting ownership or editing through
an agent does not release already-quarantined content: "a tracked write
on top of unchanged `untrusted` content keeps the file `untrusted`".
Only an untracked change (shell/editor/git/Control UI) releases it; on an
existing VM, the owner must review the file first.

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
  `agents.defaults.model.fallbacks` (`openclaw models fallbacks add`) for
  agents using the shared default. Explicit per-agent primary selections do
  not inherit that chain: preserve each selected primary in its model object
  and set that object's own `fallbacks` when fallback is requested. Confirm
  effective selection/chain for every agent from the installed-version docs.
  Prove the provider answers one completion; that alone does not prove a switch.

The recorded fallback window is 131k against the historical primary's 1M;
compare it with the selected primary's verified window. Say what
each agent does when a session larger than that fails over, from the
docs, rather than assuming it compresses.

---

## Idempotence

Every step guards before it acts. Run `setup.sh` twice: the second run must
exit 0, change nothing, restart no services and reinstall nothing. If it
changes something, find the guard rather than re-running and hoping.

Guards that grep multi-line JSON never match — `jq -e` instead.

## When you are done

Stop after the required acceptance work. Do not message live channel bots to
try them out; the human performs those round-trips. The explicitly required
private `chat.send` Active Memory test above is permitted build acceptance,
not a substitute for human Telegram/Discord messaging. No other ad hoc agent
conversation is implied.

Summarise: what you installed with versions; the actual text from your
verification commands; both idempotence runs; installer checksums; what you
skipped and why; per-agent channel state with the `dmPolicy`/`allowFrom` you
read back; the secrets audit line; the `getMe` result per token; and
anything that surprised you — including where this spec was wrong.

Before writing it, check each claim against rule 6: point at the output that
proves it, or change the wording.
