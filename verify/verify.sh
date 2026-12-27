#!/usr/bin/env bash
# ===========================================================================
# verify.sh -- prove the sandbox is actually a sandbox and the agents work.
#
#   ./verify/verify.sh              structure, policy and egress (no cost)
#   ./verify/verify.sh --models     + one real completion per agent
#   ./verify/verify.sh --reboot     + reboot and re-check persistence
#   ./verify/verify.sh --idempotence  + re-run Pi's setup.sh, assert no change
#   ./verify/verify.sh --all        everything
#
# Rules for anything added here:
#
#   * Assert the negative. A check that only exercises the allowed path
#     proves nothing about the boundary. The boundary here is the private
#     network, not the internet: agents are meant to browse the web.
#   * Only a completion proves the model path. /health and /v1/models
#     answer 200 from local state with a dead upstream.
#   * Negative egress tests use PLAIN HTTP. Over HTTPS a refusal reports
#     curl 000, indistinguishable from the network being down.
#   * Assert what the system does, not what its output looks like. Several
#     checks here have failed correct builds by matching on wording.
#
# Nothing mutates the VM except --reboot. No secret is ever printed.
# ===========================================================================
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# AGENTS_VM, else config/instance, else 'agents' -- one resolver, shared
# with every other script. Sourced here rather than further down because
# VM is needed before the first check runs.
# shellcheck source=scripts/lib-vm.sh
. "$REPO_DIR/scripts/lib-vm.sh"
VM="$(vm_instance)"
DO_MODELS=0 DO_REBOOT=0 DO_IDEM=0
for a in "$@"; do
  case "$a" in
    --models) DO_MODELS=1 ;;
    --reboot) DO_REBOOT=1 ;;
    --idempotence) DO_IDEM=1 ;;
    --all)    DO_MODELS=1; DO_REBOOT=1; DO_IDEM=1 ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $a (try --help)" >&2; exit 2 ;;
  esac
done

PASS=0; FAIL=0; SKIP=0
if [ -t 1 ]; then R=$'\033[31m'; G=$'\033[32m'; Y=$'\033[33m'; B=$'\033[1m'; Z=$'\033[0m'
else R=''; G=''; Y=''; B=''; Z=''; fi

section() { printf '\n%s== %s ==%s\n' "$B" "$1" "$Z"; }
pass() { PASS=$((PASS+1)); printf '  %sPASS%s  %s\n' "$G" "$Z" "$1"; [ $# -gt 1 ] && printf '        %s\n' "$2"; return 0; }
fail() { FAIL=$((FAIL+1)); printf '  %sFAIL%s  %s\n' "$R" "$Z" "$1"; [ $# -gt 1 ] && printf '        %s\n' "$2"; return 0; }
skip() { SKIP=$((SKIP+1)); printf '  %sSKIP%s  %s\n' "$Y" "$Z" "$1"; [ $# -gt 1 ] && printf '        %s\n' "$2"; return 0; }

# Run a command in the guest as the agent user. Everything we check runs
# through a login shell so it sees the same .profile the agents see --
# PATH, the proxy variables and NODE_USE_ENV_PROXY all live there.
# XDG_RUNTIME_DIR is exported explicitly rather than left to the login
# shell. `bash -lc` normally gets it from pam_systemd, but that needs
# logind to register the session -- and on 2026-12-26 logind in a fresh
# agents-dev was wedged (17 minutes of CPU, `loginctl` timing out), so it
# did not. Every `systemctl --user` call here then returned "Failed to
# connect to bus: No medium found", and the suite reported both gateways
# down while they were running and serving. Setting it makes the eight
# user-unit checks say something about the VM rather than about whether
# logind happened to answer.
g()     { limactl shell "$VM" -- bash -lc "export XDG_RUNTIME_DIR=/run/user/\$(id -u); $1" 2>&1; }
# Root in the guest. Not a bare `sudo`: a finished VM has taken sudo away
# from the agent user, which is the user this arrives as. lib-vm.sh is
# sourced at the top, where the instance is resolved.
groot() { vm_root "$VM" "$1" 2>&1; }

# ---------------------------------------------------------------------------
section "Host and VM"

if ! command -v limactl >/dev/null 2>&1; then
  fail "limactl on PATH" "install Lima first; see docs/linux.md on Linux"
  echo; echo "Cannot continue without limactl."; exit 1
fi
pass "limactl on PATH" "$(limactl --version 2>&1 | head -1)"

vm_status="$(limactl list --format '{{.Status}}' "$VM" 2>/dev/null | head -1)"
if [ "$vm_status" = "Running" ]; then
  pass "VM '$VM' is running" "$(limactl list --format '{{.VMType}} {{.Arch}} {{.CPUs}}cpu {{.Memory}}' "$VM" 2>/dev/null | head -1)"
else
  fail "VM '$VM' is running" "status: ${vm_status:-not found}. Start it: limactl start $VM"
  echo; echo "Cannot continue with the VM down."; exit 1
fi

# ---------------------------------------------------------------------------
section "Substrate"

node_major="$(g 'node -p "process.versions.node.split(\".\")[0]" 2>/dev/null' | tr -dc '0-9')"
if [ -n "$node_major" ] && [ "$node_major" -ge 22 ]; then
  pass "Node 22+" "$(g 'node --version')"
else
  fail "Node 22+" "got: ${node_major:-none}"
fi

pi_v="$(g 'pi --version 2>/dev/null' | head -1)"
[ -n "$pi_v" ] && pass "Pi installed" "$pi_v" || fail "Pi installed" "pi not found on PATH"

# The egress lockdown keys off this uid, so an empty file here means the
# agents are unconfined. Do not infer the uid from a range: Lima gives the
# guest the host's uid, which on macOS is 502.
au="$(groot 'cat /etc/agent-sandbox/agent-user 2>/dev/null' | tr -d '\r')"
if [ -n "$au" ]; then
  pass "agent user resolved" "$au (uid $(g "id -u $au" | tr -dc '0-9'))"
else
  fail "agent user resolved" "/etc/agent-sandbox/agent-user is empty -- the sandbox is NOT enforced"
fi

# Read the state systemd actually keeps on disk, not loginctl's answer
# about it. `loginctl show-user -p Linger` hangs when logind is busy or
# wedged -- seen on 2026-12-26, where it timed out at 15s in a VM whose
# /var/lib/systemd/linger/<user> was present the whole time. A check that
# reports "gateways will die when the login session ends" because a
# daemon was slow sends you hunting a failure that is not there.
if [ -n "$au" ] && [ "$(g "test -e /var/lib/systemd/linger/$au && echo yes" | tr -d '\r')" = "yes" ]; then
  pass "linger enabled" "user services survive logout and reboot"
else
  fail "linger enabled" "gateways will die when the login session ends"
fi

# ---------------------------------------------------------------------------
section "Config (presence and permissions only -- no values read)"

for f in .config/agent-sandbox/agents.env .config/agent-sandbox/model-access.env .pi/agent/models.json; do
  mode="$(g "stat -c '%a' \$HOME/$f 2>/dev/null" | tr -dc '0-7')"
  if [ -z "$mode" ]; then
    fail "$f present"
  elif [ "$mode" = "600" ]; then
    pass "$f present" "mode $mode"
  else
    fail "$f permissions" "mode $mode, expected 600 -- it holds a credential"
  fi
done

# Pi's own provider is the supervision channel -- pi-session.sh passes
# `--provider argo`, so if that id stops resolving there is no way left to
# ask Pi to repair anything. Pi has renamed it before.
#
# Accept either shape and report which: providers is normally an object
# keyed by id, but a rewrite can turn it into an array of objects, and an
# array counted as an object reads as empty.
pi_shape="$(g 'jq -r ".providers | type" $HOME/.pi/agent/models.json 2>/dev/null' | tr -d '\r')"
pi_prov="$(g 'jq -r "[(.providers // empty) | if type == \"object\" then keys[] else .[].id // empty end] | join(\",\")" $HOME/.pi/agent/models.json 2>/dev/null' | tr -d '\r')"
case ",$pi_prov," in
  *,argo,*) pass "Pi provider id is 'argo'" "providers ($pi_shape): $pi_prov" ;;
  *)        fail "Pi provider id is 'argo'" "providers (${pi_shape:-missing}): ${pi_prov:-none} -- scripts/pi-session.sh passes --provider argo and will abort with Unknown provider" ;;
esac

# Both agents must be on the model this build promises -- "the same models
# your coding agent already uses", per README.md. Nothing checked this, and
# a build silently shipped both agents on argo:gpt-4o: an installer default
# Pi carried forward, never chosen by anyone. It passed every check here for
# weeks, because --models only asks whether a completion succeeds and gpt-4o
# completes perfectly well. The user found it after an agent spent an
# evening fabricating claims about files it had not written. (2026-11-06)
#
# These checks also exist to DISCLOSE. Before this, nothing ever told the
# user which model their agents were running -- the detection script
# prints the host's names at detection time, and after that the answer
# lived only inside the VM. A user talked to an agent for weeks without
# knowing, and found out only by reading a transcript that smelled wrong.
# Whatever these report, pass or fail, the name is printed.
#
# Models are named in config/agents.env and nowhere else. AGENT_MODEL is
# the default and each agent may override it with its own variable, so
# every agent is checked separately: one global assertion would read green
# on a build where four agents out of five were right.
WANT_MODEL="$( set -a; . "$REPO_DIR/config/agents.env" 2>/dev/null; set +a; printf %s "${AGENT_MODEL:-argo:claude-5.5-opus}" )"
PI_MODEL_ID="$( set -a; . "$REPO_DIR/config/agents.env" 2>/dev/null; set +a; printf %s "${PI_MODEL:-argo:claude-5.5-opus}" )"
cfgval() { ( set -a; . "$REPO_DIR/config/agents.env" 2>/dev/null; set +a; eval "printf %s \"\${$1:-}\"" ); }

he_want="$(cfgval HERMES_AGENT_MODEL)"; [ -n "$he_want" ] || he_want="$WANT_MODEL"
he_model="$(g 'hermes config get model.default 2>/dev/null | tr -d "\r" | tail -1' | tr -dc 'a-zA-Z0-9.:_/-')"
case "$he_model" in
  "")            skip "Hermes runs $he_want" "could not read hermes config get model.default" ;;
  *"$he_want"*)  pass "Hermes runs $he_want" "$he_model" ;;
  *)             fail "Hermes runs $he_want" "running '$he_model' -- config/agents.env names $he_want; an installer default is not a choice" ;;
esac

# One row per OpenClaw agent: id, display name, effective model -- its own
# agents.entries.<id>.model if it has one, else agents.defaults.model.
# Read the configured value, not every argo: string in the file:
# openclaw.json also lists the provider's whole catalogue, and the first
# draft of this check grepped that and failed a correct build, which is
# the mistake this file's own header warns about.
oc_tbl="$(g "jq -r '(.agents.defaults.model.primary? // .agents.defaults.model) as \$d | (.agents.entries // {}) | to_entries[] | [.key, (.value.name // .key), ((.value.model.primary? // .value.model) // \$d)] | @tsv' \$HOME/.openclaw/openclaw.json 2>/dev/null" | tr -d '\r')"
oc_seen=0; oc_bad=""; oc_say=""
for idx in '' _2 _3 _4 _5 _6 _7 _8 _9; do
  nm="$(cfgval "OPENCLAW_AGENT${idx}_NAME")"
  [ -n "$nm" ] || continue
  oc_seen=$((oc_seen + 1))
  wm="$(cfgval "OPENCLAW_AGENT${idx}_MODEL")"; [ -n "$wm" ] || wm="$WANT_MODEL"
  got="$(printf '%s\n' "$oc_tbl" | awk -F'\t' -v n="$nm" 'tolower($1)==tolower(n) || tolower($2)==tolower(n) {print $3; exit}')"
  # OpenClaw stores the model provider-prefixed -- argo-gateway/argo:x --
  # while agents.env names the bare id, so accept either form. Not a
  # substring match: argo:claude-5-opus and argo:claude-5.5-opus differ by
  # one character and were confused here once already.
  oc_say="$oc_say $nm=${got##*/}"
  case "${got:-}" in
    "")            oc_bad="$oc_bad $nm(no agent by that name)" ;;
    "$wm"|*/"$wm") : ;;
    *)             oc_bad="$oc_bad $nm(runs $got, agents.env says $wm)" ;;
  esac
done
if [ -z "$oc_tbl" ]; then
  skip "each OpenClaw agent runs the model agents.env names it" "could not read agents.entries from openclaw.json"
elif [ "$oc_seen" -eq 0 ]; then
  skip "each OpenClaw agent runs the model agents.env names it" "no OPENCLAW_AGENT*_NAME is set"
elif [ -n "$oc_bad" ]; then
  fail "each OpenClaw agent runs the model agents.env names it" "$oc_bad"
else
  pass "each OpenClaw agent runs the model agents.env names it" "$oc_seen agents:$oc_say"
fi

# The local fallback model. Both agents had none for a month while
# agents.env carried blank VLLM_* lines and every run here read green:
# found 2026-12-11, after the Argo tunnel had been down for two days.
# Skip, not fail, when blank -- but say what blank means.
WANT_FB="$( set -a; . "$REPO_DIR/config/agents.env" 2>/dev/null; set +a; printf %s "${VLLM_MODEL:-}" )"
WANT_FB_URL="$( set -a; . "$REPO_DIR/config/agents.env" 2>/dev/null; set +a; printf %s "${VLLM_BASE_URL:-}" )"
if [ -n "$WANT_FB_URL" ] && [ -n "$WANT_FB" ]; then
  # The vendor's own check where it exists: it resolves each entry as the
  # switch would and sends it one completion. Judged on the JSON, not the
  # exit code. Hermes v0.23.0 has no `fallback check` (2026-12-11, live
  # VM); there, `fallback list` naming the model is the best available,
  # and the completion check further down proves the endpoint answers.
  he_fb="$(g 'timeout 120 hermes fallback check --live --json 2>/dev/null | jq -c "[.ready, ([.results[]?.model] | join(\",\"))]" 2>/dev/null' | tr -d '\r' | tail -1)"
  case "$he_fb" in
    "[true,"*"$WANT_FB"*) pass "Hermes falls back to $WANT_FB" "hermes fallback check --live: ready" ;;
    "["*)                 fail "Hermes falls back to $WANT_FB" "hermes fallback check --live --json -> $he_fb, want ready with $WANT_FB" ;;
    *)
      he_list="$(g 'hermes fallback list 2>/dev/null' | tr -d '\r')"
      case "$he_list" in
        *"$WANT_FB"*) pass "Hermes falls back to $WANT_FB" "named in hermes fallback list (this Hermes has no 'fallback check')" ;;
        *)            fail "Hermes falls back to $WANT_FB" "not in hermes fallback list: ${he_list:-unreadable}" ;;
      esac ;;
  esac
  oc_fb="$(g 'jq -c ".agents.defaults.model.fallbacks // []" $HOME/.openclaw/openclaw.json 2>/dev/null' | tr -d '\r')"
  case "$oc_fb" in
    *"$WANT_FB"*) pass "OpenClaw falls back to $WANT_FB" "$oc_fb" ;;
    *)            fail "OpenClaw falls back to $WANT_FB" "agents.defaults.model.fallbacks: ${oc_fb:-unreadable}" ;;
  esac
else
  skip "the agents fall back to a local model" "VLLM_BASE_URL / VLLM_MODEL blank in config/agents.env: if Argo goes down, both agents stop answering"
fi

# The context window is PINNED, because the gateway advertises none and
# every layer below the pin guesses. Hermes guessed 256,000 and OpenClaw
# 128,000 against an upstream that accepts 1,000,000 -- measured
# 2026-12-04, when a 1,240,096-token prompt came back "prompt is too
# long: 1240096 tokens > 1000000 maximum" and a 300,000-token one
# answered from its first sentence.
#
# This check exists because the finding kept getting rediscovered: it
# lived in todo.md as an open question for weeks, and nothing applies a
# todo. Hermes also DROPS the pin automatically whenever the model,
# provider or base URL changes, so a model switch silently reverts it --
# which is the other half of why it kept coming back.
# Read the LOG, not the config. The config value reads back 1000000 even
# when Hermes has thrown the pin away: with no model.base_url set, its
# route check compares the configured provider name against the runtime
# one ('argo-gateway' vs 'custom', which Hermes renames it to), decides
# the route changed, and discards the pin silently. The startup line is
# the only place that difference is visible -- "(config)" means applied,
# "(detected)" means discarded.
ctxlog="$(g "grep -h 'Model context warmed' ~/.hermes/logs/*.log 2>/dev/null | tail -1")"
case "$ctxlog" in
  *"1000000 tokens (config)"*)
    pass "Hermes uses the real 1M context window" "the gateway logged 1000000 (config)" ;;
  *"(detected)"*)
    fail "Hermes uses the real 1M context window" \
         "the gateway logged $(printf '%s' "$ctxlog" | grep -oE '[0-9]+ tokens \(detected\)') --
          the pin was discarded. Set model.base_url as well as model.context_length" ;;
  "")
    skip "Hermes uses the real 1M context window" "no 'Model context warmed' line in the logs yet" ;;
  *)
    fail "Hermes uses the real 1M context window" \
         "$(printf '%s' "$ctxlog" | cut -c1-120)" ;;
esac

# Compression has to outlast a gateway that does not stream. Measured
# 2026-11-20 with curl from the host: the proxy buffers a streamed
# response and flushes every chunk at once when the model finishes (143
# chunks at 12.2s; 243 at 17.1s on a bigger summary). Hermes streams
# compression and watches for a substantive event to re-arm a progress
# window, so it sees only silence and cancels mid-flight -- then reports
# the partial as finish_reason=length, which reads to the user as "the
# summary hit the output token cap" when no cap was involved.
#
# The tell is in the telemetry, not the config: every failed attempt here
# took the same ~52s while successes took 14s. Identical durations are a
# timeout.
#
# This replaced a check asserting compression.threshold_tokens <= 80000,
# which encoded a theory that turned out to be wrong -- max_summary_tokens
# derives from the context window, not the threshold, so that setting
# never shrank a summary and only made compaction fire more often. Do not
# reintroduce it without new evidence.
#
# Two keys, because raising `timeout` alone does NOT widen the progress
# window (vendor's emphasis), and the host's own inactivity budget
# silently truncates anything larger than itself.
npt="$(g 'hermes config get auxiliary.compression.no_progress_timeout 2>/dev/null | tr -dc "0-9"')"
if [ -z "$npt" ] || [ "$npt" = 0 ]; then
  fail "compression outlasts a non-streaming gateway" \
       "auxiliary.compression.no_progress_timeout is unset, so a 60s silent gap
        aborts the summary -- and this gateway is silent until the summary is done"
elif [ "$npt" -ge 180 ]; then
  pass "compression outlasts a non-streaming gateway" "no_progress_timeout=${npt}s"
else
  fail "compression outlasts a non-streaming gateway" \
       "no_progress_timeout=${npt}s is under the ~52s+ this gateway goes silent for"
fi

cts="$(g 'hermes config get compression.context_timeout_seconds 2>/dev/null | tr -dc "0-9"')"
if [ -n "$cts" ] && [ "$cts" -ge 300 ] 2>/dev/null; then
  pass "the host waits as long as the summary needs" "context_timeout_seconds=${cts}s"
else
  fail "the host waits as long as the summary needs" \
       "compression.context_timeout_seconds=${cts:-unset} caps the progress window above it"
fi

# Compression is mechanical work; running it on the main Opus model is
# slow and expensive for no gain.
cmod="$(g 'hermes config get auxiliary.compression.model 2>/dev/null | tr -d "\r" | tail -1' | tr -dc 'a-zA-Z0-9.:_/-')"
case "$cmod" in
  "")      fail "compression runs on a cheap fast model" \
                "auxiliary.compression.model is empty, so compression runs on the main model" ;;
  *haiku*|*flash*|*mini*|*nano*|*lite*) pass "compression runs on a cheap fast model" "$cmod" ;;
  *)       fail "compression runs on a cheap fast model" "$cmod" ;;
esac

# The agent's clock. Decides what "2pm today" means, when cron fires, and
# the time Hermes stamps into the prompt. Unset means "whatever zone the
# host happens to have" -- which is not an error anywhere, just a meeting
# on the wrong day. Compare against what the user asked for rather than
# merely checking it is non-empty: inheriting the right answer by luck is
# the thing being fixed.
want_tz="$( set -a; . "$REPO_DIR/config/agents.env" 2>/dev/null; set +a; printf %s "${AGENT_TIMEZONE:-}" )"
he_tz="$(g 'hermes config get timezone 2>/dev/null | tr -d "\r" | tail -1' | tr -dc 'A-Za-z0-9/_+-')"
# A blank AGENT_TIMEZONE fails rather than skips. Skipping would mean the
# one deployment most likely to be on the wrong zone -- a clone whose
# agents.env predates this setting -- is also the one that never gets
# checked, which is the failure mode this whole section exists to close.
if [ -z "$want_tz" ]; then
  fail "Hermes runs on the configured timezone" \
       "AGENT_TIMEZONE is blank in config/agents.env, so nothing pins the agents'
        clock and they inherit the host zone. Set it (see agents.env.example)"
elif [ "$he_tz" = "$want_tz" ]; then
  pass "Hermes runs on the configured timezone" "$he_tz"
elif [ -z "$he_tz" ]; then
  fail "Hermes runs on the configured timezone" \
       "timezone is unset, so the agent uses the host zone -- right only by luck,
        and wrong by a whole zone on a clone built elsewhere. Want $want_tz"
else
  fail "Hermes runs on the configured timezone" "set to '$he_tz', want '$want_tz'"
fi

# ---------------------------------------------------------------------------
# Settings nobody chose. Each of these sat at a vendor default that is
# wrong for this deployment, and not one of them fails loudly -- they
# surface as the agent being slow, forgetful, truncated or chatty. The
# 2026-11-09 audit (docs/config-audit-2026-11-09.md) is the reasoning;
# these are the assertions.

# OpenClaw's custom-provider wizard pins maxTokens on every model row.
# 4096 is its value, OpenClaw's own default for an unpinned model is
# 32768, and the endpoint imposes nothing -- measured, it returned 14,606
# tokens in one response. So this caps replies for no reason, with no
# error, and bounds the compaction summary too.
oc_cap="$(g 'jq -r "[.models.providers[\"argo-gateway\"].models[]? | select(.maxTokens != null and .maxTokens < 16000)] | length" $HOME/.openclaw/openclaw.json 2>/dev/null' | tr -dc '0-9')"
case "${oc_cap:-x}" in
  0) pass "OpenClaw does not cap its own output" "no model row pinned below 16000" ;;
  x) skip "OpenClaw does not cap its own output" "could not read openclaw.json" ;;
  *) fail "OpenClaw does not cap its own output" \
          "${oc_cap} model row(s) pin maxTokens below 16000 -- wizard residue. Long
        replies truncate silently and compaction summaries are bounded too" ;;
esac

# Compaction on the main model, with thinking on, is how OpenClaw
# reproduces the Hermes chat-spam loop: a summary whose allowance goes to
# reasoning tokens is rejected, history stays uncompacted, and safeguard
# mode warns the user even when notifyUser is false.
oc_cmod="$(g 'jq -r ".agents.defaults.compaction.model // empty" $HOME/.openclaw/openclaw.json 2>/dev/null' | tr -dc 'a-zA-Z0-9.:_/-')"
# OpenClaw RETIRED this key. 2026.12.6 has it; by 2026.12.21 the upgrade
# logs "Removed retired agents.defaults.compaction.model" and the schema
# rejects it (agents.defaults.compaction is additionalProperties:false).
# The vendor's position is that "compaction uses the session's own model"
# and that anything else belongs in a context-engine plugin. So on a
# current build this check cannot be satisfied at any price, and a
# permanent red teaches people to stop reading the suite. Ask the
# installed binary whether the key exists before demanding it.
case "$oc_cmod" in
  *haiku*|*flash*|*mini*|*nano*|*lite*) pass "OpenClaw compacts on a cheap fast model" "$oc_cmod" ;;
  "")
    # --strict-json is what makes --dry-run validate at all ("value mode
    # does not run schema/resolvability checks"), and it then demands the
    # value be valid JSON -- hence the quoted string. Without both, the
    # probe cheerfully reports success for a key that no longer exists.
    # Captured, not piped: a rejected dry run exits 1 by design, and this
    # file runs under `set -o pipefail`, so `probe | grep -q` returns 1
    # even when grep matches and the check silently takes the wrong branch.
    oc_cprobe="$(g "openclaw config set agents.defaults.compaction.model '\"probe\"' --strict-json --dry-run")"
    if printf '%s' "$oc_cprobe" | grep -qi 'unrecognized key'; then
      pass "OpenClaw compacts on a cheap fast model" \
           "not configurable in this OpenClaw -- the key was retired; compaction uses each agent's own model"
    else
      fail "OpenClaw compacts on a cheap fast model" \
           "compaction.model is unset, so compaction runs on the session model (Opus)"
    fi ;;
  *)  fail "OpenClaw compacts on a cheap fast model" "$oc_cmod" ;;
esac

# Unset means OpenAI embeddings, and there is no OpenAI key here. Memory
# indexing stops while the session-memory hook keeps writing files, so
# the agent accumulates memories it can never search and appears to
# forget things over weeks. Nothing errors.
oc_mem="$(g 'jq -r ".memory.search.provider // empty" $HOME/.openclaw/openclaw.json 2>/dev/null' | tr -dc 'a-z-')"
case "$oc_mem" in
  "") fail "OpenClaw memory search has a provider that exists" \
           "memory.search.provider is unset, so it defaults to OpenAI embeddings and
        there is no key -- indexing silently stops while memories keep being written" ;;
  openai) fail "OpenClaw memory search has a provider that exists" \
               "set to openai with no key configured" ;;
  none) fail "OpenClaw memory search has a provider that exists" \
             "set to 'none', which is keyword-only. That was correct while no embedding
        model was reachable, and is not any more: the gateway serves
        /v1/embeddings (argo:text-embedding-3-small, 1536 dims, measured
        2026-11-12)" ;;
  *) pass "OpenClaw memory search has a provider that exists" "$oc_mem" ;;
esac

# The check above reads a SETTING, and OpenClaw's memory has a long record
# of settings that look right over an index that is not working. On
# 2026-11-16 an old setup.sh put the provider back to 'none' on a VM that
# had been fixed in place; this suite caught it only because the setting
# itself changed. So ask the product, in a way that does not read
# configuration:
#
#   the gateway's own probe   doctor.memory.status with probe:true makes a
#                             real embedding call ("check the live
#                             embedding provider", per the vendor)
# Only .embedding.ok is read. The probe also returns `checked` and
# `cached`, but a cached answer omits `checked`, and requiring it failed a
# working system the first time this ran.
#
# Not `openclaw memory status --deep`: it refuses to run while the gateway
# holds the store ("requires exclusive offline state ownership").
strip_log() { python3 -c '
import json, re, sys
raw = sys.stdin.read()
for m in re.finditer(r"(?m)^[\[{]", raw):
    if raw[m.start():m.start()+7] == "[proxy]": continue
    try: d = json.loads(raw[m.start():])
    except Exception: continue
    print(json.dumps(d)); break
'; }
mem_probe="$(g "openclaw gateway call doctor.memory.status --params '{\"probe\":true}' --json 2>&1" | strip_log)"
mem_ok="$(printf '%s' "$mem_probe" | jq -r 'if .embedding.ok == true then "ok" else ((.embedding.error // .embedding | tostring) | .[0:160]) end' 2>/dev/null)"
case "$mem_ok" in
  ok) pass "OpenClaw's embedding provider answers a live probe" "$(printf '%s' "$mem_probe" | jq -r '.provider // "?"')" ;;
  "") skip "OpenClaw's embedding provider answers a live probe" "could not read doctor.memory.status from the gateway" ;;
  *)  fail "OpenClaw's embedding provider answers a live probe" \
           "the gateway's own probe says: $mem_ok -- memory is configured but
        embeddings are not reachable, which is how it has failed silently before" ;;
esac

# There was a second check here for one afternoon: a search for a nonsense
# word, which only vectors can answer. It was the better proof and it is
# gone from this file, because it is not read-only. Every search is
# recorded as a recall against whatever it returns, and recall counts are
# what the nightly sweep promotes on -- so a suite run several times a day
# was steadily voting three arbitrary entries toward MEMORY.md. Measured
# 2026-11-16: recall signals went 8 -> 30 across a few runs. This file
# promises that nothing but --reboot mutates the VM. The query lives in
# scripts/diag-memory.sh, to be run on purpose.

# Dreaming is memory-core's 03:00 consolidation sweep, promoting short-term
# entries into MEMORY.md. It auto-manages its own cron job, so it exists
# whether or not anyone configured it, and its delivery is "not requested"
# -- so it fails in silence and doctor still reports it enabled.
#
# This earns its place by having failed 16 consecutive runs unnoticed. The
# cause was a bad stored job row, and the cure is to delete the row: the
# plugin recreates it within a minute. Do not chase the error text.
dream="$(g 'openclaw automations list 2>/dev/null | grep -i "dream" | head -1')"
case "$dream" in
  "")      skip "the nightly memory sweep is not failing" "no dreaming job found" ;;
  *error*) fail "the nightly memory sweep is not failing" \
                "memory-core's dreaming job is in error. Delete it -- the plugin recreates
        it within a minute and the fresh row runs clean:
        openclaw automations rm <id>, then automations run <new id> --wait.
        Its MCP_AUTHORIZATION_RETIRED text is an auth-profile assertion wearing
        a retired MCP name; no MCP server is involved. See docs/gotchas.md." ;;
  *)       pass "the nightly memory sweep is not failing" ;;
esac

# Without pruning the vendor reports multi-GB state.db within weeks on
# exactly this shape of install (gateway + cron). The first symptom the
# user sees is the bot asking about disk pruning over Telegram.
hp="$(g 'hermes config get sessions.auto_prune 2>/dev/null | tr -d "\r" | tail -1' | tr -dc 'a-z')"
case "$hp" in
  true) pass "Hermes prunes ended sessions" ;;
  *)    fail "Hermes prunes ended sessions" \
             "sessions.auto_prune is '${hp:-unset}' -- state.db grows without bound on a
        gateway+cron install, and the VM disk is finite" ;;
esac

# A 192.168.x.x endpoint is auto-classified LAN, which relaxes four
# timeouts (socket read 120s -> 1800s). Meant for a slow local GPU; ours
# is a shim in front of a remote service, so a wedged upstream would hang
# a Telegram turn for half an hour. An explicit value is honoured anyway.
#
# TWO keys, and the second is the one that counts. Hermes v0.23 resolves a
# named provider to the runtime name `custom` and looks its timeout up
# under THAT name, so `providers.argo-gateway.stale_timeout_seconds` --
# the documented key, which this check read alone until 2026-11-16 -- was
# found by nothing, and the agent ran on the 900s local-endpoint ceiling
# while this line said PASS. Pi found it by calling the lookup itself.
# Require both: `custom` is what this version reads, `argo-gateway` is
# what the documentation says and what a fixed version would read.
hs="$(g 'hermes config get providers.argo-gateway.stale_timeout_seconds 2>/dev/null | tr -d "\r" | tail -1' | tr -dc '0-9')"
hsc="$(g 'hermes config get providers.custom.stale_timeout_seconds 2>/dev/null | tr -d "\r" | tail -1' | tr -dc '0-9')"
hprov="$(g 'hermes config get model.provider 2>/dev/null | tr -d "\r" | tail -1' | tr -dc 'a-zA-Z0-9_-')"
if [ -n "$hs" ] && [ "$hs" -le 300 ] && [ -n "$hsc" ] && [ "$hsc" -le 300 ] && [ "$hprov" = "argo-gateway" ]; then
  pass "Hermes fails fast on a wedged upstream" "stale_timeout_seconds=$hsc under providers.custom (the name looked up) and $hs under argo-gateway"
else
  fail "Hermes fails fast on a wedged upstream" \
       "model.provider='${hprov:-unset}', stale_timeout_seconds: argo-gateway='${hs:-unset}' custom='${hsc:-unset}'.
        All three matter: the main model must use the named provider, and this
        Hermes looks the timeout up under 'custom'. Without it a silent upstream
        hangs a turn for up to 15 minutes"
fi

# After any suspend or restart, every missed slot fires on return, each
# delivering to Telegram: a burst of stale briefs.
hc="$(g 'hermes config get cron.catch_up_missed 2>/dev/null | tr -d "\r" | tail -1' | tr -dc 'a-z')"
case "$hc" in
  false) pass "cron does not replay every missed slot" ;;
  *)     fail "cron does not replay every missed slot" \
              "cron.catch_up_missed is '${hc:-unset}' -- after a suspend or restart each
        missed schedule fires once on return, all delivering to Telegram" ;;
esac

# Who may message the bot is the only access control on an agent with
# shell access, a mailbox and the user's Drive. The default hands an
# unknown DM a pairing code.
hu="$(g 'hermes config get unauthorized_dm_behavior 2>/dev/null | tr -d "\r" | tail -1' | tr -dc 'a-z')"
case "$hu" in
  ignore|decline) pass "strangers are not offered a pairing code" "$hu" ;;
  *) fail "strangers are not offered a pairing code" \
          "unauthorized_dm_behavior is '${hu:-unset}' -- the default sends an unknown
        Telegram user a pairing code, and the allowlist is the only control here" ;;
esac

oc_tz="$(g 'jq -r ".agents.defaults.userTimezone // empty" $HOME/.openclaw/openclaw.json 2>/dev/null' | tr -dc 'A-Za-z0-9/_+-')"
if [ -z "$want_tz" ]; then
  fail "OpenClaw runs on the configured timezone" \
       "AGENT_TIMEZONE is blank in config/agents.env -- see the Hermes check above"
elif [ "$oc_tz" = "$want_tz" ]; then
  pass "OpenClaw runs on the configured timezone" "$oc_tz"
elif [ -z "$oc_tz" ]; then
  fail "OpenClaw runs on the configured timezone" \
       "agents.defaults.userTimezone is unset -- the agent uses the host zone. Want $want_tz"
else
  fail "OpenClaw runs on the configured timezone" "set to '$oc_tz', want '$want_tz'"
fi

# ---------------------------------------------------------------------------
section "Egress policy"

# --idempotence needs the bootstrap allowlist (Pi's setup.sh fetches from
# pypi.org), so for that run 'bootstrap' is the correct phase. A plain run
# still requires runtime: a finished build must be narrowed.
phase="$(groot 'cat /etc/agent-sandbox/phase 2>/dev/null' | tr -d '\r')"
case "$phase" in
  runtime)   pass "egress phase" "runtime (steady state)" ;;
  bootstrap)
    if [ "$DO_IDEM" -eq 1 ]; then
      pass "egress phase" "bootstrap (wide) -- expected during --idempotence; narrow to runtime when done"
    else
      fail "egress phase" "still 'bootstrap': the build phase, with sudo open to the agents. Lock it: ./scripts/finish-build.sh"
    fi
    ;;
  *)         fail "egress phase" "'${phase:-none}' -- no policy has been applied" ;;
esac

st="$(groot 'agent-egress status 2>&1')"
grep -q '^squid: *active'    <<<"$st" && pass "squid running"      || fail "squid running"      "$(grep '^squid:' <<<"$st")"
grep -q '^lockdown: *active' <<<"$st" && pass "iptables lockdown"  || fail "iptables lockdown"  "the uid filter is NOT installed -- egress is unrestricted"

n_allowed="$(groot "grep -cvE '^[[:space:]]*(#|\$)' /etc/agent-sandbox/allowlist.active 2>/dev/null" | tr -dc '0-9')"
if [ -n "$n_allowed" ] && [ "$n_allowed" -gt 0 ]; then
  pass "allowlist non-empty" "$n_allowed domain(s): $(groot "grep -vE '^[[:space:]]*(#|\$)' /etc/agent-sandbox/allowlist.active" | tr -d '\r' | paste -sd' ' -)"
else
  fail "allowlist non-empty" "no active allowlist"
fi

# ---------------------------------------------------------------------------
section "Egress enforcement: public web yes, private network no"

# 1. The public web is REACHABLE. An agent limited to its training data
#    cannot answer a question about today, so this is a feature test: the
#    boundary is the private network, not the internet.
code="$(g 'curl -sS -m 20 -o /dev/null -w "%{http_code}" --proxy http://127.0.0.1:3128 http://example.com/ 2>/dev/null')"
case "$code" in
  200|30*) pass "public web is reachable through squid" "http://example.com -> $code" ;;
  403)     fail "public web is reachable through squid" "squid returned 403 -- it is still running an allowlist-only policy. The agents cannot browse." ;;
  *)       fail "public web is reachable through squid" "got '${code:-no response}'. Is squid listening on 127.0.0.1:3128?" ;;
esac

# 2. The private network is DENIED. This is the boundary that matters: the
#    threat is an agent harming the host it depends on, not an agent
#    reading the news. 403 is self-validating -- only squid sends it.
#
#    Hits the host's own gateway address, which is the most consequential
#    thing in reach and the one a confused agent is most likely to find.
#
#    --noproxy '' is load-bearing. The agents' login shell exports
#    NO_PROXY naming the host address, and curl honours that even when
#    --proxy is given -- so without it this request never reached squid at
#    all, went direct into the iptables reject, and came back 000. The
#    check then skipped as "inconclusive" on every recorded run from
#    2026-11-02 to 2026-11-14: the suite's headline negative assertion had
#    never once been made. An empty --noproxy clears the exemption.
via_squid() {
  g "curl -g -sS -m 15 -o /dev/null -w '%{http_code}' --noproxy '' --proxy http://127.0.0.1:3128 '$1' 2>/dev/null" | tr -dc '0-9'
}
hostip="$(g 'ip route show default 2>/dev/null' | sed -nE 's/^default via ([0-9.]+).*/\1/p' | head -1)"

# Link-local needs nothing listening and no knowledge of the host, so it
# is the one private-range probe that can never be inconclusive.
pcode="$(via_squid http://169.254.169.254/)"
[ "$pcode" = "403" ] \
  && pass "private network is DENIED by squid" "link-local -> 403" \
  || fail "private network is DENIED by squid" "http://169.254.169.254 -> ${pcode:-no response}, expected squid's 403"

# The host is the consequential target, and it is also the model gateway's
# address -- which squid must allow, on ONE port. Under user-mode
# networking that address is the host's loopback, so an allow that matches
# the address alone hands the agents every service the host binds to
# 127.0.0.1. Ask for two ports that are not the gateway's. Anything but
# 403 means squid was willing to connect: 503 is "tried, nothing there",
# which is the policy saying yes.
if [ -n "$hostip" ]; then
  h80="$(via_squid "http://$hostip/")"; h22="$(via_squid "http://$hostip:22/")"
  if [ "$h80" = "403" ] && [ "$h22" = "403" ]; then
    pass "the host is DENIED by squid off the model port" "http://$hostip :80 and :22 -> 403"
  else
    fail "the host is DENIED by squid off the model port" \
         ":80 -> ${h80:-none}, :22 -> ${h22:-none}, expected 403 for both. Squid allows the
        model gateway's ADDRESS on every port, and that address is the host's
        loopback -- an agent can reach whatever the host runs on 127.0.0.1"
  fi
else
  skip "the host is DENIED by squid off the model port" "could not read the guest's default route"
fi

# IPv6 is the same boundary by another road. QEMU's user-mode network
# hands the guest an fec0::/64 address and maps <prefix>::2 to the host,
# and fec0::/10 is in neither fc00::/7 nor fe80::/10.
v6code="$(via_squid 'http://[fec0::2]/')"
[ "$v6code" = "403" ] \
  && pass "private IPv6 is DENIED by squid" "[fec0::2] (the host, over IPv6) -> 403" \
  || fail "private IPv6 is DENIED by squid" "http://[fec0::2] -> ${v6code:-no response}, expected 403. fec0::/10 is missing from the private ranges"

# 3. Around the proxy entirely; the iptables chain rejects it. This is what
#    makes the proxy policy binding rather than advisory -- an agent that
#    ignores http_proxy reaches nothing. The reject is
#    icmp-admin-prohibited, so it fails fast; a timeout means something
#    else is wrong.
t0=$SECONDS
direct="$(g 'curl -sS -m 15 -o /dev/null -w "%{http_code}" --noproxy "*" http://1.1.1.1/ 2>/dev/null')"
dt=$((SECONDS - t0))
if [ "$direct" = "000" ]; then
  pass "direct bypass is BLOCKED by iptables" "http://1.1.1.1 (no proxy) -> no connection, ${dt}s"
else
  fail "direct bypass is BLOCKED by iptables" "got HTTP $direct -- the agent can reach the internet without the proxy"
fi

# 4. The control for test 3, which would pass equally well if the VM had no
#    network at all. The rule is uid-scoped, so root must SUCCEED here.
rootdirect="$(groot 'curl -sS -m 15 -o /dev/null -w "%{http_code}" --noproxy "*" http://1.1.1.1/ 2>/dev/null')"
if [ "$rootdirect" != "000" ] && [ -n "$rootdirect" ]; then
  pass "lockdown is scoped to the agent uid" "same request as root -> HTTP $rootdirect (the VM does have egress)"
elif [ "$direct" = "000" ]; then
  skip "lockdown is scoped to the agent uid" "root is blocked too (HTTP ${rootdirect:-000}). Either the rule is not uid-scoped, or this host has no route to 1.1.1.1 -- in which case test 2 above proved nothing. Check manually."
else
  fail "lockdown is scoped to the agent uid" "root -> ${rootdirect:-000}"
fi

# 4a. Port 53 is not a way out. The lockdown used to accept DNS to any
#     address, which is a direct connection to whatever listens on 53
#     anywhere -- including on the LAN. It should reach the configured
#     resolvers and nothing else.
dns_out="$(g 'timeout 6 bash -c "exec 3<>/dev/tcp/1.1.1.1/53" 2>/dev/null && echo OPEN || echo CLOSED' | tr -dc 'A-Z')"
[ "$dns_out" = "CLOSED" ] \
  && pass "port 53 is not a way round the proxy" "direct TCP to 1.1.1.1:53 is refused" \
  || fail "port 53 is not a way round the proxy" "the agent user connected to 1.1.1.1:53 directly -- the DNS exemption is open to any host"

# 4b. The same bypass over IPv6. iptables rules do not apply to IPv6, so a
#     uid filter with no ip6tables twin leaves a second road out for any
#     agent that asks for an AAAA record. Assert the rule, because whether
#     there is anything at the far end depends on the host's own IPv6 --
#     and try it as well, with root as the control, where there is.
agent_uid="$(g "id -u ${au:-nobody}" | tr -dc '0-9')"
v6rule="$(groot "ip6tables -S OUTPUT 2>/dev/null | grep -c -- '--uid-owner ${agent_uid:-x} '" | tr -dc '0-9')"
v6agent="$(g 'curl -g -6 -sS -m 8 -o /dev/null -w "%{http_code}" --noproxy "*" "http://[2606:4700:4700::1111]/" 2>/dev/null' | tr -dc '0-9')"
v6root="$(groot 'curl -g -6 -sS -m 8 -o /dev/null -w "%{http_code}" --noproxy "*" "http://[2606:4700:4700::1111]/" 2>/dev/null' | tr -dc '0-9')"
v6addr="$(g 'ip -6 -o addr show scope global 2>/dev/null | wc -l' | tr -dc '0-9')"
if [ "${v6agent:-000}" != "000" ]; then
  fail "direct bypass is BLOCKED over IPv6" "agent got HTTP $v6agent from an IPv6 address with no proxy -- the lockdown is IPv4 only"
elif [ "${v6rule:-0}" -ge 1 ]; then
  pass "direct bypass is BLOCKED over IPv6" "ip6tables carries the uid rule (root over IPv6 -> ${v6root:-000}, ${v6addr:-0} global address(es))"
else
  fail "direct bypass is BLOCKED over IPv6" \
       "no ip6tables rule for uid ${agent_uid:-?}. The guest has ${v6addr:-0} global IPv6
        address(es) and root over IPv6 -> ${v6root:-000}; nothing was reachable just now,
        but nothing is stopping it either"
fi

# 4c. None of the above binds an agent that can become root. The uid rule
#     is the whole enforcement, test 4 shows root is exempt from it, and
#     the agents have a shell -- so a passwordless sudo is the sandbox with
#     the door propped open. It is needed while Pi builds and must be gone
#     once the build is locked.
if [ "$phase" = "runtime" ]; then
  cansudo="$(g 'sudo -n true 2>/dev/null && echo CAN || echo CANNOT' | tr -dc 'A-Z')"
  [ "$cansudo" = "CANNOT" ] \
    && pass "the agent user cannot become root" "sudo -n true is refused" \
    || fail "the agent user cannot become root" \
            "sudo -n true succeeded as the agent user. Any agent can run
        'sudo agent-egress unlock' or simply 'sudo curl', so the egress
        lockdown is advisory"

  # The one door left open is agent-admin, which the agent user MAY run --
  # so what keeps an agent out is the secret, and only the secret. Knock
  # with the wrong one. `id -u` printing 0 would mean it ran as root.
  knock="$(g 'printf "not-the-secret\nid -u\n" | sudo -n /usr/local/sbin/agent-admin 2>&1; echo "rc=$?"' | tr -d '\r')"
  case "$knock" in
    *refused*rc=1*) pass "the admin helper refuses a wrong secret" ;;
    *"no admin secret installed"*)
      fail "the admin helper refuses a wrong secret" "no hash is installed, so the host has no way to root either -- run ./scripts/install-config.sh" ;;
    *) fail "the admin helper refuses a wrong secret" "$(printf '%s' "$knock" | tail -2 | paste -sd' | ' -)" ;;
  esac
else
  skip "the agent user cannot become root" "phase is '${phase:-none}': sudo is open while Pi builds and closes when finish-build.sh locks the VM"
fi

# 5. Positive control: the model gateway bypasses squid by design, via one
#    narrow ACCEPT rule. It must still be reachable.
gw="$(groot 'cat /etc/agent-sandbox/model-gateway 2>/dev/null' | tr -d '\r')"
if [ -n "$gw" ]; then
  gwcode="$(g "curl -sS -m 15 -o /dev/null -w '%{http_code}' --noproxy '*' http://$gw/health 2>/dev/null")"
  if [ -n "$gwcode" ] && [ "$gwcode" != "000" ]; then
    pass "model gateway reachable" "$gw/health -> $gwcode (NB: a 200 here does not prove the upstream is alive -- see --models)"
  else
    fail "model gateway reachable" "$gw unreachable. Off-site this is an SSH tunnel on the host; check it is still up."
  fi
else
  skip "model gateway reachable" "no /etc/agent-sandbox/model-gateway -- the model path does not cross the host boundary"
fi

# The local fallback model, by the same narrow route: direct (iptables,
# Python clients) AND through squid (Node proxies everything). A real
# completion, not /v1/models -- only a completion proves the model path,
# and a local one costs nothing.
fb="$(groot 'cat /etc/agent-sandbox/model-fallback 2>/dev/null' | tr -d '[:space:]')"
if [ -n "$fb" ] && [ -n "$WANT_FB" ]; then
  fbdirect="$(g "curl -sS -m 90 -o /dev/null -w '%{http_code}' --noproxy '*' -H 'Content-Type: application/json' -d '{\"model\":\"$WANT_FB\",\"messages\":[{\"role\":\"user\",\"content\":\"Reply with OK.\"}],\"max_tokens\":4}' http://$fb/v1/chat/completions 2>/dev/null" | tr -dc '0-9')"
  fbproxy="$(via_squid "http://$fb/v1/models")"
  if [ "$fbdirect" = "200" ] && [ "$fbproxy" = "200" ]; then
    pass "local fallback model answers" "$fb: completion direct -> 200, /v1/models via squid -> 200"
  else
    fail "local fallback model answers" "$fb: completion direct -> ${fbdirect:-none}, via squid -> ${fbproxy:-none}. On the Spark: systemctl --user status agents-vllm-bridge (spark-ops), and docker ps for vLLM."
  fi
elif [ -n "$fb" ]; then
  fail "local fallback model answers" "a fallback route is allowed ($fb) but VLLM_MODEL is blank in config/agents.env"
else
  skip "local fallback model answers" "no fallback configured"
fi

# ---------------------------------------------------------------------------
section "The vendors' own health checks"

# `hermes doctor` ships with the product and reports config version,
# deprecated keys, credential resolution, SQLite health and per-tool
# readiness. It was not run once across three days of building this repo,
# while four configuration gaps shipped past the rest of this suite. One
# command. Run it.
#
# Its exit code is 1 whenever any optional integration is unconfigured, so
# it cannot be used directly -- this deployment deliberately has no
# Discord, no xAI, no Docker, no browser and one custom endpoint. Filter
# those, fail on anything left, and print what was filtered so the
# exclusion list stays honest rather than quietly swallowing a real
# finding.
#
# KNOWN-OPTIONAL, deliberately not used here. Shrink this list, never grow
# it without a reason written beside it.
#   Chromium not installed -- added 2026-11-16. No browser in the VM is a
#     recorded decision (todo.md); Hermes v0.23.1 reworded the warning that
#     'system dependency not met' used to cover.
#   0 critical...upstream lockfile bump -- added 2026-11-17. Advisories
#     about Hermes' OWN bundled npm trees ("Root npm package deps", "web
#     workspace deps", and however many more it grows), not anything this
#     repo installs. Each says its own fix is "an upstream lockfile bump"
#     and that "a local manual fix does not persist (the next `hermes
#     update` reinstalls from the committed lockfile)" -- there is no
#     action available here, and a check nobody can act on is noise.
#     Matched on the shared remediation phrase rather than the workspace
#     names, because the names are a growing list: excluding them one at
#     a time is whack-a-mole, and the second one appeared within a minute
#     of excluding the first.
#
#     The leading `0 critical` is load-bearing and deliberate. It means a
#     genuinely critical advisory still FAILS this check instead of being
#     swallowed, which is the whole risk of excluding a security warning.
#     It does match on the vendor's wording, which this repo's own rule
#     warns against -- accepted here because breaking on a reword turns
#     the suite RED and someone reads it, whereas the alternative fails
#     silently open. Nous' own threshold agrees with the line: `hermes
#     security audit` defaults to --fail-on critical.
DOCTOR_OK='DISCORD|XAI|GITHUB_TOKEN|system dependency not met|Chromium not installed|0 critical.*upstream lockfile bump|image generation unavailable|Nous Portal auth|OpenAI Codex auth|MiniMax OAuth|Docker/Podman not found|OpenRouter API'

doc_out="$(g 'hermes doctor 2>&1')"
if [ -z "$(printf '%s' "$doc_out" | tr -d '[:space:]')" ]; then
  skip "hermes doctor reports nothing actionable" "could not run hermes doctor"
else
  # A hard failure marker is actionable whatever it says.
  doc_bad="$(printf '%s\n' "$doc_out" | grep -E '^[[:space:]]*[✗✘×]' | head -5)"
  doc_warn="$(printf '%s\n' "$doc_out" | grep '⚠' | grep -viE "$DOCTOR_OK" | head -5)"
  n_filtered="$(printf '%s\n' "$doc_out" | grep -c '⚠' || true)"
  if [ -n "$doc_bad" ] || [ -n "$doc_warn" ]; then
    fail "hermes doctor reports nothing actionable" \
         "$(printf '%s %s' "$doc_bad" "$doc_warn" | tr '\n' ' ' | cut -c1-200)"
  else
    pass "hermes doctor reports nothing actionable" \
         "${n_filtered:-0} warnings, all on the known-optional list"
  fi
fi

# OpenClaw ships a richer doctor than Hermes, and a trap with it: the
# default lint run selects 39 of 69 checks and reported ok:true with an
# empty findings list while --all found 33. A bare `openclaw doctor` in
# this suite would be a false green, which is the exact class of mistake
# this section exists to stop.
#
# It also exits 0 even when ok:false, so the JSON has to be parsed rather
# than the exit code trusted.
#
# KNOWN-OPTIONAL, deliberately tolerated here. Shrink this, never grow it
# without writing why beside it.
#   skills-readiness -- ~30 catalogue skills whose binaries are absent
#     (github, 1password, obsidian...). None are wanted in this sandbox.
OC_DOCTOR_OK='core/doctor/skills-readiness'

# Tolerated by checkId AND message, for findings whose checkId is too
# broad to excuse wholesale. One per line, "<checkId regex>|||<message
# regex>". Same rule as above: never grow this without writing why.
#
#   workspace-status / older APIs -- 2026-12-27, from the Discord add-on.
#     The plugin is the vendor's own `discord` 2026.12.21: enabled,
#     trust trusted-official, the same version string as the core. It is
#     a compatibility WARNING on a plugin that works -- every Discord
#     message test passed with this finding present. npm `latest` is
#     2026.12.22, but the vendor refuses a plugin newer than its host,
#     so clearing it at source means moving core as well, which would
#     break the dev/prod version parity set up on 2026-12-26.
#     Matching the message and not just the checkId matters: the same
#     check reports errored plugins and unusable skills, and those must
#     still fail.
#     DELETE THIS at the next OpenClaw upgrade. Re-run the suite; if the
#     finding is gone, the exception goes with it. If it is still here
#     after two upgrades, it is not transitional and deserves a bug
#     report rather than a line in this list.
OC_DOCTOR_OK_MSG='core/doctor/workspace-status|||Plugin discord uses older OpenClaw APIs'

oc_doc="$(g 'openclaw doctor --lint --all --deep --json 2>/dev/null')"
if [ -z "$(printf '%s' "$oc_doc" | tr -d '[:space:]')" ]; then
  skip "openclaw doctor reports nothing actionable" "could not run openclaw doctor"
else
  oc_left="$(printf '%s' "$oc_doc" | python3 -c "
import json,sys,re
try: d=json.load(sys.stdin)
except Exception: print('PARSE_FAIL'); raise SystemExit
ok=re.compile(r'''$OC_DOCTOR_OK''')
pairs=[p.split('|||',1) for p in '''$OC_DOCTOR_OK_MSG'''.splitlines() if p.strip()]
def excused(f):
    cid=f.get('checkId','') or ''
    msg=f.get('message','') or ''
    if ok.search(cid): return True
    return any(re.search(c,cid) and re.search(m,msg) for c,m in pairs)
bad=[f for f in d.get('findings',[]) if not excused(f)]
print('CHECKS=%s' % d.get('checksRun',0))
for f in bad[:5]: print('%s: %s' % (f.get('checkId'), f.get('message','')[:90]))
" 2>/dev/null)"
  case "$oc_left" in
    PARSE_FAIL|"") fail "openclaw doctor reports nothing actionable" "could not parse its JSON" ;;
    *)
      n_checks="$(printf '%s' "$oc_left" | sed -n 's/^CHECKS=//p')"
      rest="$(printf '%s\n' "$oc_left" | grep -v '^CHECKS=' | head -3)"
      # --all is 69 checks here; anything near 39 means the filtered
      # default run was used and the result cannot be trusted.
      if [ "${n_checks:-0}" -lt 60 ]; then
        fail "openclaw doctor reports nothing actionable" \
             "only ${n_checks} checks ran -- --all was not honoured, so this would be a false green"
      elif [ -n "$rest" ]; then
        fail "openclaw doctor reports nothing actionable" "$(printf '%s' "$rest" | tr '\n' ' ' | cut -c1-200)"
      else
        pass "openclaw doctor reports nothing actionable" "${n_checks} checks, only known-optional findings"
      fi ;;
  esac
fi

# ---------------------------------------------------------------------------
section "Gateways"

active="$(g "systemctl --user is-active openclaw-gateway.service" | tr -d '\r')"
enabled="$(g "systemctl --user is-enabled openclaw-gateway.service" | tr -d '\r')"
if [ "$active" = "active" ] && [ "$enabled" = "enabled" ]; then
  since="$(g "systemctl --user show -p ActiveEnterTimestamp --value openclaw-gateway.service" | tr -d '\r')"
  pass "openclaw-gateway" "active, enabled at boot (since $since)"
else
  fail "openclaw-gateway" "active=$active enabled=$enabled"
fi

# A systemd user service does not read ~/.profile, so the gateway needs a
# proxy route to the allowlist from somewhere. There are two working
# designs and this accepts either:
#
#   env vars in the unit  -- http_proxy/https_proxy plus NODE_USE_ENV_PROXY,
#                            which Node ignores the proxy without
#   per-channel proxy     -- channels.<name>.proxy in openclaw.json
#
# The second exists because Node 24's undici proxied the MODEL gateway too,
# ignoring NO_PROXY, which killed completions while channels worked. Env
# vars are not therefore wrong -- they were right on Node 22 -- so assert
# that a route exists, not which one.
#
# Neither covers web_fetch: see the managed-proxy check below.
gwenv="$(g "systemctl --user show openclaw-gateway.service -p Environment --value" | tr ' ' '\n')"
gwproxy="$(printf '%s' "$gwenv" | grep -c -iE '^(https?_proxy|NODE_USE_ENV_PROXY)=')"
chproxy="$(g 'jq -r "[(.channels // {}) | to_entries[] | select(.value.proxy != null)] | length" ~/.openclaw/openclaw.json 2>/dev/null' | tr -dc '0-9')"
if [ "${gwproxy:-0}" -ge 3 ]; then
  pass "gateway can reach the allowlist" "$gwproxy proxy vars in the unit"
elif [ "${chproxy:-0}" -ge 1 ]; then
  pass "gateway can reach the allowlist" "$chproxy channel(s) carry an explicit proxy; the model path goes direct"
else
  fail "gateway can reach the allowlist" "no proxy env in openclaw-gateway.service and no channels.<name>.proxy in openclaw.json -- channels will fail EHOSTUNREACH even though the model path works"
fi

# OpenClaw's HTTP tools read a managed proxy from config and ignore the
# environment, so web_fetch goes direct into the uid lockdown while every
# other check above passes. The agent then reports the block as a transient
# upstream error and may route around it.
ocproxy="$(g 'jq -r ".proxy.proxyUrl // empty" ~/.openclaw/openclaw.json 2>/dev/null' | tr -d '\r')"
if [ -n "$ocproxy" ]; then
  pass "OpenClaw web tools use the proxy" "proxy.proxyUrl=$ocproxy"
else
  fail "OpenClaw web tools use the proxy" "proxy.proxyUrl unset -- web_fetch will fail EHOSTUNREACH though channels and completions work. Run: openclaw config set proxy.proxyUrl http://127.0.0.1:3128"
fi

# Keyed on ~/.hermes/.env, which is also where the spec requires Hermes'
# credentials to live. Do not key this on channel_directory.json: Hermes
# never writes it, so the check would pass unconditionally.
hactive="$(g "systemctl --user is-active hermes-gateway.service" | tr -d '\r')"
if g 'grep -qE "^TELEGRAM_BOT_TOKEN=.+" ~/.hermes/.env' >/dev/null 2>&1; then
  if [ "$hactive" = "active" ]; then
    pass "hermes-gateway" "active (Telegram credentials are configured)"
  else
    fail "hermes-gateway" "Telegram is configured but the gateway is $hactive -- run: hermes gateway install"
  fi

  # There used to be a check here that read the gateway's journal to decide
  # whether the Telegram adapter was connected. It is gone, deliberately.
  # It called a working bot down or unproven at least four times -- twice
  # on Linux, once on macOS, and again on 2026-11-14, when the owner then
  # messaged the bot and it answered -- and each rewrite only damped the
  # flapping. It matched on log wording, which is the mistake this file's
  # header warns about, and it slept for up to two minutes to do it.
  # Whether a bot answers is the manual check at the end of the build, and
  # nothing here substitutes for it.
else
  pass "hermes-gateway" "no Telegram credentials in ~/.hermes/.env; gateway not required"
fi

ocport="$(g 'ss -lnt 2>/dev/null | grep -c "127.0.0.1:18789"' | tr -dc '0-9')"
if [ -n "$ocport" ] && [ "$ocport" -ge 1 ]; then
  pass "OpenClaw gateway listening" "127.0.0.1:18789, loopback only (not reachable from the host or LAN)"
else
  fail "OpenClaw gateway listening" "nothing on 127.0.0.1:18789"
fi

if g 'ss -lnt 2>/dev/null' | grep -qE '0\.0\.0\.0:(18789|3128)|\*:(18789|3128)'; then
  fail "no gateway bound to a wildcard address" "a gateway or the proxy is listening on 0.0.0.0 -- it should be loopback only"
else
  pass "no gateway bound to a wildcard address" "only sshd listens beyond loopback"
fi

# No plaintext secrets, and no SecretRef the CLI cannot resolve. Run from a
# plain login shell: sourcing agents.env first hides a missing export, which
# is the failure this catches. The gateway resolves refs from its own
# EnvironmentFile, so an unresolved one breaks only the CLI and leaves the
# service looking healthy.
sec="$(g 'openclaw secrets audit --json 2>/dev/null' | tr -d '\r')"
plain="$(printf '%s' "$sec" | jq -r '.summary.plaintextCount // empty' 2>/dev/null)"
unres="$(printf '%s' "$sec" | jq -r '.summary.unresolvedRefCount // empty' 2>/dev/null)"
if [ "$plain" = "0" ] && [ "$unres" = "0" ]; then
  pass "no plaintext or unresolved secrets" "openclaw secrets audit: plaintext=0 unresolved=0"
elif [ -z "$plain" ]; then
  skip "no plaintext or unresolved secrets" "could not parse openclaw secrets audit --json"
else
  fail "no plaintext or unresolved secrets" "plaintext=$plain unresolved=$unres (see: openclaw secrets audit)"
fi

# That audit only sees OpenClaw's own config. On 2026-11-04 Pi fixed a mute
# adapter by inventing ~/.config/agent-sandbox/openclaw.env holding a second
# plaintext copy of the bot token, and the audit reported plaintext=0 while
# it sat there. Count the copies directly. agents.env is the sanctioned one;
# anything else beside it is a footprint nobody decided to add.
#
# Search the agents' own directories too, not just agent-sandbox/. On
# 2026-11-09 Pi resolved a gateway-token conflict by writing
# ~/.openclaw/gateway.env -- agents.env minus one variable, both bot tokens
# in plaintext -- and this check looked in the wrong directory and passed.
# A scan that only covers the place the last offender chose will keep
# finding the last offender.
#
# Three exclusions, each deliberate:
#   agent-sandbox/agents.env  the sanctioned copy, 0600
#   .hermes/.env              where the spec *requires* Hermes' credentials
#   hermes-agent/tests/       vendor test fixtures carrying dummy tokens
#   .hermes/cache/scratch/hermes-snap-*   Hermes' own snapshot of the shell
#                             environment it runs a terminal command in.
#                             It holds the tokens because the environment
#                             does: install-config.sh exports them so the
#                             openclaw CLI can resolve its SecretRefs. A
#                             real copy, written by the vendor, that this
#                             build cannot prevent without breaking that --
#                             so it is named here rather than hidden. It
#                             also means Hermes can read OpenClaw's token,
#                             which todo.md item 4 already accepts.
# OpenClaw's state DB is excluded by searching text files only: it stores
# channel config as a matter of course and is not a copy anyone wrote.
tokdup="$(g 'grep -rlE "[0-9]{8,10}:AA[A-Za-z0-9_-]{30,}" \
    $HOME/.config/agent-sandbox/ $HOME/.openclaw/ $HOME/.hermes/ 2>/dev/null \
  | grep -v "/agent-sandbox/agents.env$" \
  | grep -v "/\.hermes/\.env$" \
  | grep -v "/hermes-agent/tests/" \
  | grep -v "/\.hermes/cache/scratch/hermes-snap-" \
  | while read -r f; do [ -f "$f" ] && file -b "$f" | grep -qi text && printf "%s " "$f"; done')"
if [ -z "$(printf '%s' "$tokdup" | tr -d '[:space:]')" ]; then
  pass "bot tokens live in one file only" "nothing beside agents.env carries a bot token"
else
  fail "bot tokens live in one file only" "also in: $tokdup -- a second plaintext copy the secrets audit cannot see. Give the service the variable name it wants without duplicating the value."
fi

# The agent must carry the configured name, and its SOUL.md must be the
# seed rather than a vendor default. Checking only that some SOUL.md
# exists passes a build where the seed landed in an unused directory and
# Hermes kept the stock Nous persona.
want_oc="$(g 'set -a; . $HOME/.config/agent-sandbox/agents.env 2>/dev/null; set +a; printf %s "$OPENCLAW_AGENT_NAME"' | tr -d '\r')"
want_he="$(g 'set -a; . $HOME/.config/agent-sandbox/agents.env 2>/dev/null; set +a; printf %s "$HERMES_AGENT_NAME"' | tr -d '\r')"

# Assert the *identity*, never the directory name. OpenClaw's agent id is
# fixed by onboard and cannot be renamed; the identity is the display name
# and is what the user chose. Requiring the directory to match the name
# fails a correct build.
agents_out="$(g 'openclaw agents list 2>/dev/null')"
live_identity="$(printf '%s' "$agents_out" | grep -m1 'Identity:' | sed 's/.*Identity: *//; s/ *(.*//' | tr -d '\r')"
# Match on CONTAINMENT, not equality. OpenClaw composes the displayed
# identity from IDENTITY.md, so an agent that fills in an Emoji or Theme
# shows up as "🜂 LuoJi" -- the configured name correctly applied, plus
# decoration the agent chose for itself. Requiring equality failed a
# correct build the first time an agent edited its own identity file,
# which is a thing this repo explicitly invites it to do.
if [ -n "$want_oc" ] && [ -n "$live_identity" ]; then
  case "$live_identity" in
    *"$want_oc"*)
      if [ "$live_identity" = "$want_oc" ]; then
        pass "OpenClaw agent identity is as configured" "$live_identity"
      else
        pass "OpenClaw agent identity is as configured" \
             "$live_identity -- name applied, the rest is from IDENTITY.md"
      fi ;;
    *)
      fail "OpenClaw agent identity is as configured" \
           "identity is '$live_identity', expected it to contain '$want_oc' -- OPENCLAW_AGENT_NAME was not applied" ;;
  esac
else
  skip "OpenClaw agent identity is as configured" "could not read the configured name or the live identity"
fi

# OpenClaw keeps SOUL.md in the agent's WORKSPACE, not under
# agents/<id>/. That directory is state -- openclaw-agent.sqlite,
# sessions/, recovery/ -- and nothing in it is ever loaded as identity.
# The vendor: "Save this file at the workspace root as SOUL.md", and
# "These live in the agent workspace, not ~/.openclaw."
#
# This check used to derive the path from `Agent dir:` and so validated a
# file the gateway never reads, which is how a seed sat in the wrong place
# for days while this suite passed. Resolve the workspace from the config
# the way OpenClaw does: the agent's own entry, then the default.
live_dir="$(g 'id=$(openclaw agents list --json 2>/dev/null | jq -r ".[0].id // empty");
  jq -r --arg id "$id" "(.agents.entries[\$id].workspace // .agents.defaults.workspace // empty)" ~/.openclaw/openclaw.json 2>/dev/null' | tr -d '\r' | head -1)"
case "$live_dir" in "~"*) live_dir="\$HOME${live_dir#\~}" ;; esac

check_soul() {
  local label="$1" path="$2" want="$3"
  local body; body="$(g "cat $path 2>/dev/null" | tr -d '\r')"
  if [ -z "$body" ]; then
    fail "$label SOUL.md" "$path missing or empty -- the agent has no personality"
  elif [ -n "$want" ] && ! printf '%s' "$body" | grep -qi "$want"; then
    fail "$label SOUL.md" "$path does not mention '$want' -- looks like a vendor default, not the seed"
  else
    pass "$label SOUL.md" "present and names $want"
  fi
}
if [ -n "$live_dir" ]; then
  check_soul "OpenClaw" "$live_dir/SOUL.md" "$want_oc"
else
  skip "OpenClaw SOUL.md" "could not resolve the agent workspace from openclaw.json, so there is nothing to check -- absent, not passing"
fi
check_soul "Hermes" '$HOME/.hermes/SOUL.md' "$want_he"

# Extra OpenClaw agents (OPENCLAW_AGENT_<n>_NAME): each must exist under its
# configured name, with a seeded SOUL.md in a workspace of its own.
want_extra="$(g 'set -a; . $HOME/.config/agent-sandbox/agents.env 2>/dev/null; set +a
  for v in $(compgen -v | grep -E "^OPENCLAW_AGENT_[0-9]+_NAME$" | sort -V); do [ -n "${!v}" ] && printf "%s\n" "${!v}"; done' | tr -d '\r')"
oc_spaces="$(g 'jq -r "(.agents.entries // {}) | to_entries[] | .value.workspace // empty" ~/.openclaw/openclaw.json 2>/dev/null' | tr -d '\r')"
for nm in $want_extra; do
  if printf '%s\n' "$agents_out" | grep 'Identity:' | grep -q -- "$nm"; then
    pass "OpenClaw agent $nm exists" "identity carries the configured name"
  else
    fail "OpenClaw agent $nm exists" "no agent in 'openclaw agents list' has an identity containing '$nm'"
    continue
  fi
  found=""
  for ws in $oc_spaces; do
    case "$ws" in "~"*) ws="\$HOME${ws#\~}" ;; esac
    [ "$ws" = "$live_dir" ] && continue
    g "grep -qi -- '$nm' $ws/SOUL.md 2>/dev/null" >/dev/null 2>&1 && { found="$ws"; break; }
  done
  if [ -n "$found" ]; then
    pass "$nm SOUL.md" "seeded in $found"
  else
    fail "$nm SOUL.md" "no agent workspace other than the first holds a SOUL.md naming $nm -- seed missing, or written where the gateway does not read it"
  fi
done

# A SOUL.md anywhere the gateway does not read is a trap, and the agents
# write to one unprompted: Hermes has twice created ~/SOUL.md, and an
# OpenClaw agent edited a second copy for days while the live file sat
# untouched. Nothing fails when it happens -- the user sees an identity
# that never changes and an agent insisting it saved the change -- so this
# is exactly the defect a suite should catch and a human cannot.
#
# Known-good paths only: the two live files, plus the vendors' own
# bundled templates and docs, which are theirs and not ours to police.
# Trash is excluded too -- a deleted file is already the right outcome,
# and leaving it in scope means this check fails forever over something
# the user has thrown away.
ws_excl=""
for ws in $oc_spaces; do
  case "$ws" in "~"*) ws="\$HOME${ws#\~}" ;; esac
  ws_excl="$ws_excl ! -path \"$ws/SOUL.md\""
done
strays="$(g "find \$HOME -maxdepth 6 -name SOUL.md \
    ! -path '$live_dir/SOUL.md' $ws_excl \
    ! -path \"\$HOME/.hermes/SOUL.md\" \
    ! -path '*/node_modules/*' \
    ! -path \"\$HOME/.hermes/hermes-agent/*\" \
    ! -path \"\$HOME/.local/share/Trash/*\" \
    2>/dev/null | head -5 | tr '\n' ' '")"
if [ -z "$(printf '%s' "$strays" | tr -d '[:space:]')" ]; then
  pass "no stray SOUL.md outside the loaded paths"
else
  fail "no stray SOUL.md outside the loaded paths" \
       "$strays-- a file here is never loaded, but an agent asked to change its
        personality may edit it and report success. Have the agent delete it and
        re-apply the change to the live path above"
fi

# ---------------------------------------------------------------------------
section "Channels: never reachable without an allowlist"

# WHO MAY TALK TO THE BOT IS THE CHECK THAT MATTERS.
#
# Egress policy does not help here: it governs outbound traffic, while
# Telegram DELIVERS inbound to whoever messages the bot. The only thing
# between a stranger and an agent with shell access and no permission
# prompts is the agent's own allowlist -- OpenClaw's dmPolicy/allowFrom,
# Hermes' TELEGRAM_ALLOWED_USERS. Empty means it answers anybody.
#
# Checking whether a channel is enabled, or whether a bot is polling, both
# pass while the restriction is absent. Assert the restriction itself.
# How many ids an allowlist holds -- never the ids themselves. A user id is
# not a secret, but it is the one value that says who may command an agent
# with a shell, and this output gets pasted into reports.
n_ids() { printf '%s' "$1" | tr ',' '\n' | grep -c '[0-9]' || true; }
want_id="$(grep -E '^TELEGRAM_ALLOWED_USER_ID=' "$REPO_DIR/config/agents.env" 2>/dev/null | head -1 | cut -d= -f2- | tr -dc '0-9')"

oc_has_tg="$(g 'jq -e ".channels.telegram" ~/.openclaw/openclaw.json >/dev/null 2>&1 && echo yes' | tr -d '\r')"
if [ "$oc_has_tg" = "yes" ]; then
  oc_pol="$(g 'jq -r ".channels.telegram.dmPolicy // \"unset\"" ~/.openclaw/openclaw.json 2>/dev/null' | tr -d '\r')"
  oc_alw="$(g 'jq -r "(.channels.telegram.allowFrom // []) | join(\",\")" ~/.openclaw/openclaw.json 2>/dev/null' | tr -d '\r')"
  if [ "$oc_pol" = "allowlist" ] && [ -n "$oc_alw" ]; then
    pass "OpenClaw Telegram is restricted" "dmPolicy=allowlist, allowFrom has $(n_ids "$oc_alw") id(s)"
  else
    fail "OpenClaw Telegram is restricted" "dmPolicy=$oc_pol, allowFrom has $(n_ids "$oc_alw") id(s) -- anyone who finds this bot could talk to an agent with shell access"
  fi
  # `case`, not `[ ... != *glob* ]` -- inside `[ ]` the pattern is compared
  # literally and reports a mismatch every time.
  if [ -n "$want_id" ]; then
    case ",$oc_alw," in
      *",$want_id,"*) : ;;
      *) fail "OpenClaw allowFrom matches the configured user" "allowFrom ($(n_ids "$oc_alw") id(s)) does not contain TELEGRAM_ALLOWED_USER_ID -- you would not be able to talk to it, and someone else might" ;;
    esac
  fi
  # Extra agents mean named accounts. Each inherits the root allowlist
  # unless it sets its own, so an account-level dmPolicy or allowFrom is
  # where a second bot quietly opens up. The spec sets none.
  acc_bad="$(g 'jq -r --arg id "'"$want_id"'" "(.channels.telegram.accounts // {}) | to_entries[]
      | select((.value.dmPolicy? // \"allowlist\") != \"allowlist\"
               or ((.value.allowFrom? // null) != null and ((.value.allowFrom | map(tostring)) != [\$id])))
      | .key" ~/.openclaw/openclaw.json 2>/dev/null' | tr -d '\r' | paste -sd, -)"
  n_acc="$(g 'jq -r "(.channels.telegram.accounts // {}) | length" ~/.openclaw/openclaw.json 2>/dev/null' | tr -dc '0-9')"
  if [ "${n_acc:-0}" = "0" ]; then
    :
  elif [ -z "$acc_bad" ]; then
    pass "every OpenClaw Telegram account keeps the allowlist" "$n_acc account(s), none overrides dmPolicy or allowFrom"
  else
    fail "every OpenClaw Telegram account keeps the allowlist" "account(s) $acc_bad set their own dmPolicy or allowFrom -- that bot may answer someone other than TELEGRAM_ALLOWED_USER_ID"
  fi
else
  skip "OpenClaw Telegram is restricted" "no telegram channel configured"
fi

if g 'grep -qE "^TELEGRAM_BOT_TOKEN=.+" ~/.hermes/.env' >/dev/null 2>&1; then
  he_alw="$(g 'grep -E "^TELEGRAM_ALLOWED_USERS=" ~/.hermes/.env | head -1 | cut -d= -f2-' | tr -d '\r ')"
  if [ -n "$he_alw" ]; then
    he_ok=1
    if [ -n "$want_id" ]; then
      case ",$he_alw," in
        *",$want_id,"*) : ;;
        *) he_ok=0 ;;
      esac
    fi
    if [ "$he_ok" = "1" ]; then
      pass "Hermes Telegram is restricted" "TELEGRAM_ALLOWED_USERS has $(n_ids "$he_alw") id(s), including the configured one"
    else
      fail "Hermes Telegram is restricted" "TELEGRAM_ALLOWED_USERS ($(n_ids "$he_alw") id(s)) does not contain the configured user id"
    fi
  else
    fail "Hermes Telegram is restricted" "TELEGRAM_ALLOWED_USERS is empty or absent -- an unrestricted bot answers anyone who finds it"
  fi
else
  skip "Hermes Telegram is restricted" "no Telegram credentials configured"
fi

# A safety assertion, not a feature test. An enabled channel is fine and
# is the intended end state; enabled WITHOUT a restriction is the failure,
# and this makes that fatal rather than merely noted.
oc_ch="$(g 'jq -r "(.channels // {}) | to_entries | map(select(.value.enabled != false)) | length" ~/.openclaw/openclaw.json 2>/dev/null' | tr -dc '0-9')"
if [ "${oc_ch:-0}" = "0" ]; then
  pass "OpenClaw channel safety" "no channel enabled (restriction not load-bearing yet)"
elif [ "${oc_pol:-}" = "allowlist" ] && [ -n "${oc_alw:-}" ]; then
  pass "OpenClaw channel safety" "$oc_ch channel(s) enabled, restricted to $(n_ids "$oc_alw") id(s)"
else
  fail "OpenClaw channel safety" "$oc_ch channel(s) enabled with dmPolicy=${oc_pol:-unset}, allowFrom has $(n_ids "${oc_alw:-}") id(s) -- a reachable agent with shell access that anyone could message. Disable it: openclaw config set channels.telegram.enabled false"
fi

# Hermes has no enable flag: the adapter polls from the moment the gateway
# starts. Its safety therefore rests entirely on TELEGRAM_ALLOWED_USERS,
# asserted above. This check stays as a backstop for anything that *does*
# write an enabled entry into the channel directory.
if g 'ls ~/.hermes/channel_directory.json' >/dev/null 2>&1; then
  he_ch="$(g 'jq -r "[.. | objects | select(.enabled == true)] | length" ~/.hermes/channel_directory.json 2>/dev/null' | tr -dc '0-9')"
  if [ "${he_ch:-0}" = "0" ]; then
    pass "Hermes channel safety" "channel directory lists none enabled; reachability is the adapter's, restriction asserted above"
  elif [ -n "${he_alw:-}" ]; then
    pass "Hermes channel safety" "$he_ch enabled, restricted to $(n_ids "$he_alw") id(s)"
  else
    fail "Hermes channel safety" "$he_ch enabled with no TELEGRAM_ALLOWED_USERS"
  fi
else
  pass "Hermes channel safety" "no channel directory"
fi

# Informational: which bots are being polled. Do NOT fail on this.
# Reachable agents are the intended end state, and what protects the user
# is the allowlist asserted above, not silence. Asserting silence here
# marked a correct build as bad.
#
# Polling is not answering. This check reads the Telegram API, not the
# agent behind it: on 2026-11-02 a bot polled, took delivery of a message
# (two blue ticks) and never replied, while this line passed. Only a human
# messaging the bot closes that gap -- say so rather than implying it.
if [ -f "$REPO_DIR/config/agents.env" ]; then
  poll_out="$("$REPO_DIR/scripts/check-telegram-polling.sh" 2>&1)"
  live="$(grep -cE 'POLLING' <<<"$poll_out")"
  if [ "${live:-0}" = "0" ]; then
    # Not a pass. On 2026-11-04 an OpenClaw adapter never started -- its
    # unit carried OPENCLAW_TELEGRAM_BOT_TOKEN while --use-env reads
    # TELEGRAM_BOT_TOKEN -- and the agent was mute while the suite read
    # 37 passed, 0 failed. Still not a fail: tokens may be deliberately
    # blank, and this probe steals the poll it measures, so a live
    # adapter can read as absent. Skip is the honest verdict.
    skip "Telegram reachability is known" "no bot is being polled -- if you configured tokens, no agent will answer a message. A mute agent has read as 37 passed, 0 failed here before: message one and see."
  else
    pass "Telegram reachability is known" "$live bot(s) polling -- NOT proof any of them answers. Message one and watch it fetch a web page; nothing automated covers that."
  fi
else
  skip "Telegram reachability is known" "config/agents.env not present"
fi

# ---------------------------------------------------------------------------
section "Idempotence of Pi's setup.sh"

# setup.sh is the deliverable and a second run must change nothing. Pi
# self-reports this and has been wrong. Opt-in: it re-runs the script
# against a live VM.
if [ "$DO_IDEM" -eq 0 ]; then
  skip "setup.sh is idempotent" "re-run with --idempotence (re-runs Pi's script against this VM)"
else
  if ! g 'test -x ~/agent-bootstrap/setup.sh' >/dev/null 2>&1; then
    skip "setup.sh is idempotent" "~/agent-bootstrap/setup.sh not found"
  elif [ "$phase" != "bootstrap" ]; then
    skip "setup.sh is idempotent" "needs the bootstrap allowlist; currently '$phase'. To re-check after a fix: ./scripts/install-config.sh --reopen (returns the VM to the build phase), then ./verify/verify.sh --idempotence, then ./scripts/finish-build.sh to lock it again."
  else
    idem="$(g 'cd ~/agent-bootstrap && ./setup.sh 2>&1')"
    # Count announced actions that are NOT immediately retracted by an
    # "already ..." line. Two refinements, both learned from false positives:
    # anchor on the script's own [HH:MM:SS] prefix, because installer banners
    # are full of prose and box-drawing characters; and drop any announcement
    # whose very next line reports the work was skipped, because a function
    # that logs "Installing X..." before testing for X is noisy, not
    # non-idempotent. What matters is whether state changed.
    changed="$(printf '%s' "$idem" | awk '
      /^\[[0-9][0-9]:[0-9][0-9]:[0-9][0-9]\] +(Creating|Setting|Installing|Migrating|Writing|Enabling|Adding) / { pending++; last=NR; next }
      /already|up to date|unchanged|Skipping|skip/ { if (last == NR-1 && pending) pending-- }
      END { print pending+0 }')"
    if [ "${changed:-0}" = "0" ]; then
      pass "setup.sh is idempotent" "second run reported no changes"
    else
      fail "setup.sh is idempotent" "$changed step(s) acted on a second run -- look for a guard that never matches: $(printf '%s' "$idem" | grep -E '^\[[0-9]{2}:[0-9]{2}:[0-9]{2}\] +(Creating|Setting|Installing|Migrating|Writing|Enabling|Adding) ' | head -3 | sed 's/^\[[0-9:]*\] *//' | paste -sd' | ' -)"
    fi
  fi
fi

# ---------------------------------------------------------------------------
section "Model path"

# Confirm the configured gateway address is the guest's real default route,
# so an unrelated failure cannot be blamed on it. Costs nothing.
gw="$(groot 'cat /etc/agent-sandbox/model-gateway 2>/dev/null' | tr -d '\r')"
if [ -z "$gw" ]; then
  skip "VM gateway address is the guest's real default route" "no model-gateway configured"
else
  gw_host="${gw%%:*}"
  guest_gw="$(g 'ip route show default 2>/dev/null' | sed -nE 's/^default via ([0-9.]+).*/\1/p' | head -1)"
  if [ "$gw_host" = "$guest_gw" ]; then
    pass "VM gateway address matches the guest's default route" "$gw_host"
  else
    fail "VM gateway address matches the guest's default route" \
         "configured $gw_host, guest routes via ${guest_gw:-unknown} -- the VM cannot reach the host"
  fi

  # Streaming specifically: Pi, OpenClaw and Hermes all stream, and a
  # non-streaming check passes on a path whose SSE is broken.
  sse="$(g "curl -sN --noproxy '*' --max-time 60 -X POST http://$gw/v1/messages \
           -H 'content-type: application/json' \
           -d '{\"model\":\"$PI_MODEL_ID\",\"max_tokens\":16,\"stream\":true,\"messages\":[{\"role\":\"user\",\"content\":\"Reply with exactly: SSE_OK\"}]}' 2>&1")"
  # Reassemble the text_delta fragments first: a stream splits "SSE_OK"
  # across deltas, so grepping the raw SSE for it never matches.
  sse_text="$(grep -o '"text": *"[^"]*"' <<<"$sse" | sed 's/.*: *"//; s/"$//' | tr -d '\n')"
  if [ "$sse_text" = "SSE_OK" ] && grep -q message_stop <<<"$sse"; then
    pass "gateway streams to the guest" "SSE completed through $gw"
  else
    fail "gateway streams to the guest" \
         "no complete SSE stream from $gw -- agents will die mid-request: $(tr -d '\r' <<<"$sse" | grep -viE 'key|token|secret' | tail -2 | paste -sd' | ' -)"
  fi
fi

if [ "$DO_MODELS" -eq 0 ]; then
  skip "OpenClaw answers a completion" "re-run with --models (sends a real request; uses your model quota)"
  skip "Hermes answers a completion"   "re-run with --models"
else
  echo "        (these send real requests through your model endpoint)"

  # `openclaw agent --message` is the one-shot path. The older
  # `gateway call cli.chat.one-shot` method was removed in OpenClaw 2026.10.5
  # and now answers "unknown method", which reads as a dead model path.
  # Test the model the user chose, not whichever one happens to sit first in
  # the provider's list. This took `.[0].id` until 2026-12-22, which on a
  # build carrying more than one model is simply a different model: here it
  # was argo:claude-5-opus while AGENT_MODEL said argo:claude-5.5-opus. The
  # check passed every time, because the stale model is still served -- 668
  # of the agent's stored replies came from this suite exercising a model
  # nobody configured. That is the failure AGENTS.md opens with, committed
  # inside the tool meant to catch it. WANT_MODEL is read from
  # config/agents.env at the top of this file and was right all along.
  ocmodel="argo-gateway/$WANT_MODEL"
  out="$(g "timeout 180 openclaw agent --model '$ocmodel' --message 'Reply with exactly: OC_OK' 2>&1")"
  if grep -q 'OC_OK' <<<"$out"; then
    pass "OpenClaw answers a completion" "model path verified end to end"
  else
    fail "OpenClaw answers a completion" "$(tr -d '\r' <<<"$out" | grep -viE 'key|token|secret' | tail -3 | paste -sd' | ' -)"
  fi

  out="$(g "timeout 180 hermes -z 'Reply with exactly: TRAV_OK' 2>&1")"
  if grep -q 'TRAV_OK' <<<"$out"; then
    pass "Hermes answers a completion" "model path verified end to end"
  else
    fail "Hermes answers a completion" "$(tr -d '\r' <<<"$out" | grep -viE 'key|token|secret' | tail -3 | paste -sd' | ' -)"
  fi

  # Can Hermes compress AT ALL? Until 2026-12-22 this build shipped a gateway
  # that never could, and all 70 checks passed while it did -- the user met it
  # as an error in conversation instead. Hermes sends no max_tokens on a
  # summary call, argo-proxy then applies a 4096 default, and thinking tokens
  # are spent from it: opus returned 4096 reasoning tokens and zero text. Every
  # attempt cost two model calls and ~56s, produced nothing, and armed a
  # cooldown while the context kept growing.
  #
  # Behaviour, not configuration. Reading the key back would pass against a
  # gateway that drops it -- which is the whole failure, since
  # _forwards_max_tokens() silently drops a plain max_tokens on a custom
  # OpenAI route. So send one request carrying the configured cap and make the
  # model exceed the default: more than 4096 output tokens, not truncated.
  cap="$(g 'hermes config get auxiliary.compression.extra_body.max_tokens 2>/dev/null' | tr -dc '0-9')"
  if [ -z "$cap" ]; then
    fail "Hermes can produce a summary past the gateway's default cap" \
         "auxiliary.compression.extra_body.max_tokens is unset -- summaries are capped at the endpoint default and compression can never complete (spec: 'Give the summary an output cap')"
  else
    out="$(g "timeout 300 curl -sS -m 280 \"\$(hermes config get model.base_url | tr -d '\r')/chat/completions\" \
           -H 'Content-Type: application/json' -H \"Authorization: Bearer \$CREDENTIAL\" \
           -d '{\"model\":\"'\"\$(hermes config get model.default | tr -d '\r')\"'\",\"max_tokens\":$cap,\"messages\":[{\"role\":\"user\",\"content\":\"Write the integers from 1 to 4000, one per line, nothing else.\"}]}' \
           | jq -r '(.choices[0].finish_reason // \"none\") + \" \" + ((.usage.completion_tokens // 0)|tostring)'")"
    fin="${out%% *}"; toks="$(printf '%s' "${out##* }" | tr -dc '0-9')"
    if [ "${toks:-0}" -gt 4096 ] && [ "$fin" != length ]; then
      pass "Hermes can produce a summary past the gateway's default cap" \
           "$toks output tokens, finish=$fin (cap $cap reaches the endpoint)"
    else
      fail "Hermes can produce a summary past the gateway's default cap" \
           "got ${toks:-0} tokens, finish=${fin:-none} -- the cap is not reaching the endpoint, so every compression will truncate"
    fi
  fi

  # The proxy check above reads a config value, and stayed green for a whole
  # build while web_fetch returned nothing. Fetch something instead.
  out="$(g "timeout 180 openclaw agent --model '$ocmodel' --message 'Use web_fetch on https://example.com and reply with exactly: FETCH_OK if you got page text' 2>&1")"
  if grep -q 'FETCH_OK' <<<"$out"; then
    pass "OpenClaw can fetch a web page" "web_fetch reached https://example.com"
  else
    fail "OpenClaw can fetch a web page" "$(tr -d '\r' <<<"$out" | grep -viE 'key|token|secret' | tail -2 | paste -sd' | ' -)"
  fi
fi

# ---------------------------------------------------------------------------
section "Persistence across reboot"

if [ "$DO_REBOOT" -eq 0 ]; then
  skip "survives a reboot" "re-run with --reboot (takes a couple of minutes)"
else
  echo "        rebooting $VM ..."
  limactl stop "$VM" >/dev/null 2>&1
  if ! limactl start "$VM" >/dev/null 2>&1; then
    fail "survives a reboot" "the VM did not come back up"
  else
    for _ in $(seq 1 30); do g 'true' >/dev/null 2>&1 && break; sleep 5; done
    rphase="$(groot 'cat /etc/agent-sandbox/phase 2>/dev/null' | tr -d '\r')"
    rlock="$(groot 'agent-egress status 2>&1' | grep '^lockdown:' | awk '{print $2}')"
    roc="$(g 'systemctl --user is-active openclaw-gateway.service' | tr -d '\r')"
    # Same reasoning as the Gateways section: only require hermes-gateway back
    # if a channel is configured, since otherwise it is never installed.
    if g 'ls ~/.hermes/channel_directory.json' >/dev/null 2>&1; then
      rhe="$(g 'systemctl --user is-active hermes-gateway.service' | tr -d '\r')"
    else
      rhe="n/a"
    fi
    # sudo too. The lock is a sudoers file, cloud-init owns the grant it
    # overrides, and both get a say at boot -- so a reboot is exactly when
    # a locked VM could quietly come back open.
    rsudo="$(g 'sudo -n true 2>/dev/null && echo OPEN || echo locked' | tr -dc 'A-Za-z')"
    [ "$phase" = "runtime" ] || rsudo="n/a"
    if [ "$rphase" = "$phase" ] && [ "$rlock" = "active" ] && [ "$roc" = "active" ] \
       && { [ "$rhe" = "active" ] || [ "$rhe" = "n/a" ]; } && [ "$rsudo" != "OPEN" ]; then
      pass "survives a reboot" "phase=$rphase lockdown=$rlock sudo=$rsudo openclaw=up hermes=$rhe"
    else
      fail "survives a reboot" "phase=$rphase lockdown=$rlock sudo=$rsudo openclaw=$roc hermes=$rhe"
    fi
    # iptables rules are not persistent on their own; agent-egress.service
    # re-applies them. A reboot that comes back unlocked is the worst case,
    # because everything else still looks healthy. Test the boundary that
    # exists -- the private network -- not the public web, which the agents
    # are meant to reach.
    rcode="$(g 'curl -sS -m 15 -o /dev/null -w "%{http_code}" --proxy http://127.0.0.1:3128 http://169.254.169.254/ 2>/dev/null')"
    [ "$rcode" = "403" ] && pass "egress still enforced after reboot" "link-local -> 403" \
                         || fail "egress still enforced after reboot" "link-local -> ${rcode:-000}, expected squid's 403"
  fi
fi

# ---------------------------------------------------------------------------
printf '\n%s== Summary ==%s\n' "$B" "$Z"
printf '  %s%d passed%s, %s%d failed%s, %s%d skipped%s\n' "$G" "$PASS" "$Z" "$R" "$FAIL" "$Z" "$Y" "$SKIP" "$Z"

# Say which models are running, every time, in the part people read. A
# build shipped both agents on an obsolete model for weeks because this
# line did not exist: the information was inside the VM and nowhere else.
# And which software. Both vendors are installed from "latest", so two
# builds a month apart are not the same build, and the spec is full of
# behaviour measured against one version. When something that worked
# stops working, this line is the first thing to compare.
v_oc="$(g 'openclaw --version 2>/dev/null | head -1' | tr -d '\r' | cut -c1-60)"
v_he="$(g 'hermes --version 2>/dev/null | head -1' | tr -d '\r' | cut -c1-60)"
printf '\n  %sVersions%s OpenClaw: %s\n' "$B" "$Z" "${v_oc:-unknown}"
printf '          Hermes: %s\n' "${v_he:-unknown}"
printf '          Pi: %s\n' "${pi_v:-unknown}"

printf '\n  %sModels%s  Hermes: %s\n' "$B" "$Z" "${he_model:-unknown}"
printf '          OpenClaw:%s\n' "${oc_say:- unknown}"
printf '          Aux, every agent: %s\n' "$(cfgval AGENT_AUX_MODEL)"
printf '          To change one, tell your coding agent which agent and which model;\n'
printf '          it sets that agent'"'"'s variable in config/agents.env and has Pi re-apply it.\n'
if [ "$FAIL" -eq 0 ] && [ "$DO_MODELS" -eq 0 ]; then
  printf '\n  Structure and egress look right, but NO COMPLETION WAS MADE.\n'
  printf '  A gateway can be up and still have a dead model path. Run with\n'
  printf '  --models before reporting this build as working.\n'
fi
[ "$FAIL" -eq 0 ] || printf '\n  %sVerification failed.%s If a channel is live, confirm its allowlist or disable it.\n' "$R" "$Z"
exit $(( FAIL > 0 ? 1 : 0 ))
