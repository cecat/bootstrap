#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Push local config into the VM and lock egress down.
#
#   ./scripts/install-config.sh [instance]      (default instance: agents)
#   ./scripts/install-config.sh --reopen        ...and return a finished VM
#                                               to the build phase
#
# A VM that is already locked (phase `runtime`) STAYS locked: config is
# re-pushed and the same phase re-applied. This used to drop every VM back
# to the build phase, so re-running bootstrap.sh on a working system
# quietly reopened it -- which now would also hand the agents sudo. Going
# back is a decision, so it has a flag: --reopen, for re-checking
# idempotence or letting Pi repair something that needs root.
#
# No model gateway runs in the VM. The host has one; detection recorded
# where, and the VM reaches it through Lima's host gateway.
#
# The VM has no mounts, so everything crosses via `limactl copy` over SSH.
# Idempotent: safe to re-run after editing anything in config/.
# ---------------------------------------------------------------------------
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CFG="$REPO/config"
# shellcheck source=scripts/lib-vm.sh
. "$REPO/scripts/lib-vm.sh"

say()  { printf '\033[1m==>\033[0m %s\n' "$*"; }
fail() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }

# Honour AGENTS_VM like every other script here. This one did not, so run
# on its own against a second instance it would have reconfigured the
# first.
REOPEN=0 INSTANCE=""
for a in "$@"; do
  case "$a" in
    --reopen) REOPEN=1 ;;
    -*) fail "unknown option: $a" ;;
    *)  INSTANCE="$a" ;;
  esac
done
# A positional argument still wins; otherwise AGENTS_VM, then
# config/instance, then 'agents'. See scripts/lib-vm.sh.
INSTANCE="${INSTANCE:-$(vm_instance)}"

command -v limactl >/dev/null 2>&1 || fail "limactl not found."
[ "$(limactl list --format '{{.Status}}' "$INSTANCE" 2>/dev/null | head -1)" = "Running" ] \
  || fail "instance '$INSTANCE' is not running."

# --- 1. The detected model profile -----------------------------------------
PROFILE="$CFG/model-access.env"
[ -f "$PROFILE" ] || fail "config/model-access.env missing. Run ./scripts/detect-model-access.sh"
# shellcheck disable=SC1090
set -a; . "$PROFILE"; set +a
[ -f "$CFG/agents.env" ] || fail "config/agents.env missing. Run ./bootstrap.sh, which creates it and says what to fill in."

case "${PROVIDER_KIND:-}" in
  gateway) MODEL_URL="$VM_BASE_URL"; GATEWAY="$VM_GATEWAY" ;;
  *)       fail "provider '${PROVIDER_KIND:-unknown}' is not implemented: this build needs a
local Argo gateway on the host's loopback. See README.md, 'Before you start'." ;;
esac

# The model Pi itself runs on, and the one the gates below call. From
# agents.env so there is one place to change it; the default is what every
# build so far has used.
PI_MODEL="$( set -a; . "$CFG/agents.env" 2>/dev/null; set +a; printf %s "${PI_MODEL:-argo:claude-5.5-opus}" )"
AGENT_MODEL="$( set -a; . "$CFG/agents.env" 2>/dev/null; set +a; printf %s "${AGENT_MODEL:-argo:claude-5.5-opus}" )"
AGENT_AUX_MODEL="$( set -a; . "$CFG/agents.env" 2>/dev/null; set +a; printf %s "${AGENT_AUX_MODEL:-argo:claude-5.5-haiku}" )"

# Per-agent models. AGENT_MODEL is the default and every agent that names
# none inherits it, so a new agent nobody gave a model to still starts.
# agents.env is copied into the guest whole, so these need no plumbing to
# arrive -- Pi reads them there. What they need is checking, here, where a
# mistake is one line of output instead of a 30-minute Pi run.
AGENT_MODEL_VARS="HERMES_AGENT_MODEL OPENCLAW_AGENT_MODEL"
for n in 2 3 4 5 6 7 8 9; do AGENT_MODEL_VARS="$AGENT_MODEL_VARS OPENCLAW_AGENT_${n}_MODEL"; done
MODELS_IN_USE="$PI_MODEL
$AGENT_MODEL
$AGENT_AUX_MODEL"
for v in $AGENT_MODEL_VARS; do
  val="$( set -a; . "$CFG/agents.env" 2>/dev/null; set +a; eval "printf %s \"\${$v:-}\"" )"
  [ -n "$val" ] || continue
  case "$val" in *[!A-Za-z0-9.:_/-]*) fail "$v in config/agents.env has characters outside [A-Za-z0-9.:_/-]." ;; esac
  MODELS_IN_USE="$MODELS_IN_USE
$val"
done
MODELS_IN_USE="$(printf '%s\n' "$MODELS_IN_USE" | sort -u)"
case "$PI_MODEL$AGENT_MODEL$AGENT_AUX_MODEL" in *[!A-Za-z0-9.:_/-]*) fail "PI_MODEL, AGENT_MODEL or AGENT_AUX_MODEL in config/agents.env has characters outside [A-Za-z0-9.:_/-]." ;; esac

# A host-side tunnel must actually be up, or everything downstream fails
# confusingly. Check before touching the VM.
if [ -n "$GATEWAY" ]; then
  curl -fsS --noproxy '*' --max-time 8 "$UPSTREAM_BASE_URL/health" >/dev/null 2>&1 \
    || fail "nothing is answering on $UPSTREAM_BASE_URL.
That is the model gateway your coding agent uses (argo-proxy, or the SSH
tunnel to it). Bring it up, then re-run."
  say "host gateway is live; the VM will use $MODEL_URL"

  # Ask every model named in agents.env to identify itself.
  #
  # Nothing cheaper works. /v1/models is a catalogue, not an inventory: on
  # 2026-12-24 it advertised 68 models while the completions endpoint
  # rejected 14 of them -- every GPT-6.2, three of the four Gemini 4s --
  # and served several it never listed.
  #
  # Worse, a name the gateway does not recognise at all is not an error.
  # It is answered by argo:gpt-5.4-nano, with a 200 and no warning. So a
  # typo in a model name does not break a build; it quietly gives an agent
  # a different, much smaller model. That is the failure this repo opens
  # with -- both agents silently on argo:gpt-4o for weeks -- reproducible
  # on demand. A check that only looked for errors would pass it.
  #
  # So: one tiny completion per distinct model, and the reply must come
  # back FROM that model. The response names who served it; every word of
  # the configured id has to appear in that name. gpt-5.4-nano answering
  # for argo:claude-5.5-opus fails on 'claude'.
  if [ -z "${CREDENTIAL:-}" ]; then
    printf '\033[33mnote:\033[0m no credential here; model names unchecked.\n' >&2
  else
    bad="$(printf '%s\n' "$MODELS_IN_USE" | CRED="$CREDENTIAL" URL="$UPSTREAM_BASE_URL" python3 -c '
import json, os, re, sys, urllib.request, urllib.error
url, cred = os.environ["URL"].rstrip("/") + "/v1/chat/completions", os.environ["CRED"]
def words(s): return set(w for w in re.split(r"[^A-Za-z0-9]+", s.split(":")[-1].lower()) if w)
for want in [l.strip() for l in sys.stdin if l.strip()]:
    req = urllib.request.Request(url, headers={"Content-Type": "application/json",
        "Authorization": "Bearer " + cred},
        data=json.dumps({"model": want, "max_tokens": 16,
                         "messages": [{"role": "user", "content": "hi"}]}).encode())
    try:
        with urllib.request.urlopen(req, timeout=45) as r: got = json.load(r).get("model", "")
    except urllib.error.HTTPError as e:
        msg = e.read(160).decode("utf8", "replace").replace("\n", " ")
        print("%s -> HTTP %s %s" % (want, e.code, msg)); continue
    except Exception as e:
        print("%s -> %s" % (want, type(e).__name__)); continue
    if not words(want) <= words(got):
        print("%s -> served by %s" % (want, got))
' 2>/dev/null)" || bad="CHECK_FAILED"
    if [ "$bad" = CHECK_FAILED ]; then
      printf '\033[33mnote:\033[0m the model check could not run; names unverified.\n' >&2
    elif [ -n "$bad" ]; then
      fail "config/agents.env names models this gateway does not serve as asked:

$(printf '%s\n' "$bad" | sed 's/^/  /')

A model answered by a different one is not an error you will see later --
it is an agent quietly running something you did not choose."
    else
      say "all $(printf '%s\n' "$MODELS_IN_USE" | grep -c .) models answered as themselves"
    fi
  fi
fi

# --- 2. Generate what is derivable ----------------------------------------
# The live allowlists are gitignored copies of the committed templates.
# Seed when absent, and report drift rather than silently using a stale
# copy: edits to the template would otherwise never take effect, and edits
# to only the copy would vanish on a fresh clone.
for phase in bootstrap runtime; do
  live="$CFG/allowlist-$phase.conf"
  tmpl="$live.example"
  if [ ! -f "$live" ]; then
    cp "$tmpl" "$live"
  elif ! diff -q "$live" "$tmpl" >/dev/null 2>&1; then
    printf '\033[33mnote:\033[0m %s differs from its template.\n' "$live" >&2
    printf '      Using your local copy. If you meant to pick up a template\n' >&2
    printf '      change, diff them and delete the local copy to reseed:\n' >&2
    printf '        diff %s %s\n' "$live" "$tmpl" >&2
  fi
done

# Pi needs a provider before it can run at all; it cannot configure itself.
# argo-proxy runs with username-passthrough: the API key IS the ANL username.
# A placeholder fails with "the username is not registered in ARGO". The key
# is an env reference, so the value is never written into this file.
# One row per distinct model: PI_MODEL and AGENT_MODEL are the same by
# default, and a catalogue naming one id twice is not something to find
# out about from Pi.
#
# contextWindow is not optional. The gateway advertises none, so Pi falls
# back to 128,000 and clamps each reply to whatever is left under that.
# On 2026-12-07 a build session reached ~125k tokens and every turn after
# came back as one token with stop reason max_tokens: Pi "finished" in the
# middle of OpenClaw with no summary and no error. The real ceiling is
# 1,000,000, measured (spec, "context length"). maxTokens is Pi's own
# default, written down so the next reader does not have to look it up.
PI_ROW='"contextWindow": 1000000, "maxTokens": 16384'
PI_MODELS_JSON="        { \"id\": \"$PI_MODEL\", $PI_ROW }"
[ "$AGENT_MODEL" = "$PI_MODEL" ] || PI_MODELS_JSON="$PI_MODELS_JSON,
        { \"id\": \"$AGENT_MODEL\", $PI_ROW }"
cat > "$CFG/pi-models.json" <<JSON
{
  "\$schema": "https://pi.dev/schemas/models.schema.json",
  "providers": {
    "argo": {
      "baseUrl": "$MODEL_URL",
      "api": "anthropic-messages",
      "apiKey": "\$ARGO_CREDENTIAL",
      "models": [
$PI_MODELS_JSON
      ]
    }
  }
}
JSON
printf '%s\n' "$GATEWAY" > "$CFG/model-gateway"

# Squid needs the bare address: the model gateway is a private IP the agents
# must reach, so it is allowed ahead of the private-range denial. A client
# that proxies everything -- Node 24's undici, even with NO_PROXY set --
# would otherwise have its completions refused, and the failure is silent.
# Never empty: squid will not start on an empty `acl dst` file, and that
# would take all egress down. 255.255.255.255 matches nothing.
printf '%s\n' "${GATEWAY:-255.255.255.255}" | cut -d: -f1 > "$CFG/model-gateway-ip"
# And the port, because squid allows the pair and not the address alone:
# under user-mode networking that address is the host's loopback, every
# port of it. Port 1 beside an address nothing can name allows nothing.
if [ -n "$GATEWAY" ]; then printf '%s\n' "${GATEWAY##*:}"; else echo 1; fi > "$CFG/model-gateway-port"

# The local fallback model, when VLLM_BASE_URL names one. Same treatment as
# the gateway: ONE address and ONE port, allowed in iptables (direct
# clients) and squid (Node, which proxies everything). On the Spark this is
# 192.168.5.2:8000 -- the host's loopback, where spark-ops'
# agents-vllm-bridge forwards to the unpublished vLLM container. Its own
# file pair, not extra lines in the gateway's: squid ANDs an address list
# with a port list, so two hosts in one pair would allow each other's port.
VLLM_BASE_URL="$( set -a; . "$CFG/agents.env" 2>/dev/null; set +a; printf %s "${VLLM_BASE_URL:-}" )"
FALLBACK=""
if [ -n "$VLLM_BASE_URL" ]; then
  FALLBACK="${VLLM_BASE_URL#*://}"; FALLBACK="${FALLBACK%%/*}"
  printf '%s' "$FALLBACK" | grep -Eq '^[0-9]{1,3}(\.[0-9]{1,3}){3}:[0-9]{1,5}$' \
    || fail "VLLM_BASE_URL must be http://<IPv4>:<port>/v1 (got '$VLLM_BASE_URL'). An address and a port are what the sandbox allows; a name would need DNS it cannot pin."
fi
printf '%s\n' "$FALLBACK" > "$CFG/model-fallback"
printf '%s\n' "${FALLBACK:-255.255.255.255}" | cut -d: -f1 > "$CFG/model-fallback-ip"
if [ -n "$FALLBACK" ]; then printf '%s\n' "${FALLBACK##*:}"; else echo 1; fi > "$CFG/model-fallback-port"

# --- 3. Copy into the guest ------------------------------------------------
say "copying config into $INSTANCE"
limactl shell "$INSTANCE" -- rm -rf /tmp/agent-config
limactl shell "$INSTANCE" -- mkdir -p /tmp/agent-config
# Only the agent user's own files travel this way. The egress policy files
# do not: see the root-owned half below.
for f in agents.env model-access.env pi-models.json; do
  limactl copy "$CFG/$f" "$INSTANCE:/tmp/agent-config/$f"
done

# NOTE: single-quoted guest script. No apostrophes below this line until the
# closing quote -- one contraction silently runs the rest on the host.
say "installing config"
limactl shell "$INSTANCE" -- bash -eo pipefail -c '
  install -d -m 0700 "$HOME/.config/agent-sandbox"
  install -m 0600 /tmp/agent-config/agents.env       "$HOME/.config/agent-sandbox/agents.env"
  install -m 0600 /tmp/agent-config/model-access.env "$HOME/.config/agent-sandbox/model-access.env"

  # Pi opens ~/.pi/agent/sessions/<cwd>/<id>.jsonl without creating the parent
  # chain, so a missing sessions/ dir aborts the run with ENOENT. Create both.
  install -d -m 0700 "$HOME/.pi/agent" "$HOME/.pi/agent/sessions"
  install -m 0600 /tmp/agent-config/pi-models.json "$HOME/.pi/agent/models.json"
  rm -rf /tmp/agent-config

  # Export the credentials that the SecretRefs above resolve against.
  #
  # Delimited and rewritten in place, never appended-once. A guard like
  # "is ARGO_CREDENTIAL already present" means later additions to this
  # block never reach a VM that was already provisioned, and this script
  # is re-run whenever config changes.
  PROFILE_BEGIN="# >>> agent-sandbox env >>>"
  PROFILE_END="# <<< agent-sandbox env <<<"
  touch "$HOME/.profile"
  if grep -qF "$PROFILE_BEGIN" "$HOME/.profile"; then
    sed -i "/$PROFILE_BEGIN/,/$PROFILE_END/d" "$HOME/.profile"
  fi
  # Retire the pre-delimiter version of this block if it is still there.
  if grep -q "ARGO_CREDENTIAL" "$HOME/.profile"; then
    python3 - "$HOME/.profile" <<-PYEOF
		import re, sys
		p = sys.argv[1]
		s = open(p).read()
		s = re.sub(r"\n# Model credential, read from the 0600 profile.*?\nfi\n(if \[ -r \"\$HOME/\.config/agent-sandbox/agents\.env\" \]; then.*?\nfi\n)?",
		           "\n", s, flags=re.S)
		open(p, "w").write(s)
	PYEOF
  fi
  {
      echo "$PROFILE_BEGIN"
      echo "# Model credential, read from the 0600 profile rather than inlined."
      echo "if [ -r \"\$HOME/.config/agent-sandbox/model-access.env\" ]; then"
      echo "  . \"\$HOME/.config/agent-sandbox/model-access.env\""
      echo "  export ARGO_CREDENTIAL=\"\$CREDENTIAL\""
      echo "  # Hermes reads its key from the environment. The systemd unit"
      echo "  # gets it via EnvironmentFile, but an interactive shell does not,"
      echo "  # and the gateway rejects an empty key with"
      echo "  # \"the username is not registered in ARGO\"."
      echo "  export HERMES_API_KEY=\"\$CREDENTIAL\""
      echo "  # OpenClaw resolves gateway.auth.token and its provider apiKey"
      echo "  # from env SecretRefs, so openclaw.json holds no plaintext."
      echo "  # Without these, every openclaw CLI call fails with"
      echo "  # \"configured as a secret reference but is unavailable in"
      echo "  # this command path\". The service gets them from a systemd"
      echo "  # drop-in; this is what makes an interactive shell work."
      echo "  export CREDENTIAL"
      echo "fi"
      echo "if [ -r \"\$HOME/.config/agent-sandbox/agents.env\" ]; then"
      echo "  . \"\$HOME/.config/agent-sandbox/agents.env\""
      echo "  # Every secret an agent config may hold as an env SecretRef must"
      echo "  # be exported here, not just the gateway token: openclaw secrets"
      echo "  # audit reports unresolved=N for any ref it cannot see, and the"
      echo "  # CLI refuses the command path. Channel tokens are easy to miss"
      echo "  # because the gateway itself resolves them from its EnvironmentFile"
      echo "  # and keeps working, so only the CLI looks broken."
      echo "  export OPENCLAW_GATEWAY_TOKEN"
      echo "  export OPENCLAW_TELEGRAM_BOT_TOKEN"
      echo "  export HERMES_TELEGRAM_BOT_TOKEN"
      echo "  export TELEGRAM_ALLOWED_USER_ID"
      echo "  # Bot tokens of the extra OpenClaw agents, however many."
      echo "  for _v in \$(sed -n \"s/^\\(OPENCLAW_AGENT_[0-9]*_TELEGRAM_BOT_TOKEN\\)=.*/\\1/p\" \"\$HOME/.config/agent-sandbox/agents.env\"); do export \"\$_v\"; done"
      echo "fi"
      echo "$PROFILE_END"
  } >> "$HOME/.profile"

'

# The root-owned half. Through vm_root rather than a bare sudo, so that
# re-running this against a finished VM -- where the agent user no longer
# has sudo -- still works. The hash goes in first, while sudo is open.
#
# The policy files are sent INSIDE the root script, as here-documents, not
# staged in /tmp for root to pick up. /tmp is the agents' to write, and a
# file root installs from there is a file an agent can swap first -- which
# would let it name its own host and port as "the model gateway".
vm_admin_init "$INSTANCE" || fail "could not install the admin secret hash in the VM."
root_script='set -e
install -d -m 0755 /etc/agent-sandbox/allowlists
'
for pair in \
    "allowlist-bootstrap.conf:/etc/agent-sandbox/allowlists/allowlist-bootstrap.conf" \
    "allowlist-runtime.conf:/etc/agent-sandbox/allowlists/allowlist-runtime.conf" \
    "model-gateway:/etc/agent-sandbox/model-gateway" \
    "model-gateway-ip:/etc/agent-sandbox/model-gateway-ip" \
    "model-gateway-port:/etc/agent-sandbox/model-gateway-port" \
    "model-fallback:/etc/agent-sandbox/model-fallback" \
    "model-fallback-ip:/etc/agent-sandbox/model-fallback-ip" \
    "model-fallback-port:/etc/agent-sandbox/model-fallback-port"; do
  src="$CFG/${pair%%:*}"; dst="${pair#*:}"
  ! grep -q '^AGENT_SANDBOX_EOF$' "$src" || fail "$src contains the here-document marker."
  root_script+="install -m 0644 /dev/stdin '$dst' <<'AGENT_SANDBOX_EOF'
$(cat "$src")
AGENT_SANDBOX_EOF
"
done
vm_root "$INSTANCE" "$root_script" || fail "could not install the egress policy files in the VM."

# --- 4. Lock egress down ---------------------------------------------------
PREV_PHASE="$(limactl shell "$INSTANCE" -- cat /etc/agent-sandbox/phase 2>/dev/null | tr -dc 'a-z' || true)"
if [ "$PREV_PHASE" = "runtime" ] && [ "$REOPEN" = "0" ]; then
  PHASE=runtime
  say "this VM is finished and locked; re-applying the runtime policy and leaving it locked"
else
  PHASE=bootstrap
  [ "$PREV_PHASE" != "runtime" ] || say "--reopen: returning a finished VM to the build phase (sudo open to the agents until ./scripts/finish-build.sh)"
  say "applying the build-phase egress policy"
fi
vm_root "$INSTANCE" "/usr/local/sbin/agent-egress $PHASE" \
  || fail "could not apply the $PHASE egress policy."

# --- 5. Gate on a real completion ------------------------------------------
# Not /health: it answers 200 from local state even when the upstream is dead.
# That false green cost hours. Only a completion proves the whole path.
#
# STREAMING, because that is what Pi does. A non-streaming gate passes on a
# path where SSE is broken, and the user then sees Pi die with an opaque
# upstream error that looks like anything but "the gate did not test this".
#
# Retried, because the first real failure here was transient: one attempt
# returned "Upstream stream ended before completion" and every attempt
# afterwards succeeded. A single-shot gate turns a blip into a hard stop
# halfway through a build.
say "issuing a real streaming completion from inside the VM"
ok_path=0
for attempt in 1 2 3; do
  RESP="$(limactl shell "$INSTANCE" -- bash -c "
    curl -sN --noproxy '*' --max-time 90 -X POST '$MODEL_URL/v1/messages' \
      -H 'content-type: application/json' \
      -d '{\"model\":\"$PI_MODEL\",\"max_tokens\":16,\"stream\":true,\"messages\":[{\"role\":\"user\",\"content\":\"Reply with exactly: PATH_OK\"}]}'
  " 2>/dev/null)"
  # Reassemble the text_delta fragments before matching. A stream splits the
  # marker across deltas ("PATH" + "_OK"), so grepping the raw SSE for
  # PATH_OK never matches and this gate fails against a perfectly good
  # gateway -- which it did, on the first run after it was written.
  #
  # message_stop as well as the text: a stream that delivers content and then
  # dies mid-flight is exactly the failure this gate exists to catch.
  TEXT="$(printf '%s' "$RESP" | grep -o '"text": *"[^"]*"' | sed 's/.*: *"//; s/"$//' | tr -d '\n')"
  if [ "$TEXT" = "PATH_OK" ] && printf '%s' "$RESP" | grep -q message_stop; then
    ok_path=1
    [ "$attempt" -eq 1 ] || say "succeeded on attempt $attempt (the first was transient)"
    break
  fi
  [ "$attempt" -lt 3 ] && { say "attempt $attempt failed; retrying in 5s"; sleep 5; }
done

if [ "$ok_path" = "1" ]; then
  say "model path works end to end (streaming)"
else
  printf '\033[31merror:\033[0m streaming completion failed from the VM, 3 times.\n' >&2
  printf 'Endpoint tried: %s\n%s\n' "$MODEL_URL" "$(printf '%s' "$RESP" | head -c 300)" >&2
  printf '\nIf a NON-streaming request to the same URL works, the gateway is\n' >&2
  printf 'reachable but its SSE path is not -- check argo-proxy, not the network.\n' >&2
  exit 1
fi

# --- 6. Gate on a PROXIED destination too ----------------------------------
# The completion above uses --noproxy, because the model gateway is reached
# directly and is exempt from squid by uid. That means it proves nothing
# about the proxy path -- a VM with a broken proxy still passes it, and then
# every channel fails later with EHOSTUNREACH while the model path stays
# green. Check an allowlisted host that must traverse squid.
say "checking the proxy path (not just the direct model path)"
PROXY_CODE="$(limactl shell "$INSTANCE" -- bash -lc "
  curl -s -o /dev/null -w '%{http_code}' --max-time 30 https://pi.dev/ 2>/dev/null
" 2>/dev/null | tr -dc '0-9')"

case "$PROXY_CODE" in
  2??|3??) say "proxy path works (pi.dev -> HTTP $PROXY_CODE)" ;;
  *)
    printf '\033[31merror:\033[0m the proxy path is broken (pi.dev -> %s).\n' "${PROXY_CODE:-no response}" >&2
    printf 'The model path works, so this is easy to miss -- but every\n' >&2
    printf 'allowlisted destination, including chat channels, will fail\n' >&2
    printf 'EHOSTUNREACH until it is fixed. Check http_proxy/https_proxy and\n' >&2
    printf 'NODE_USE_ENV_PROXY in the guest, and squid: agent-egress status.\n' >&2
    exit 1
    ;;
esac

echo
say "done. egress status:"
vm_root "$INSTANCE" '/usr/local/sbin/agent-egress status'
if [ "$PHASE" = "runtime" ]; then
  printf '\nConfig re-pushed; the VM is still locked. If you changed a value an\n'
  printf 'agent uses (a token, a name, a model), have Pi re-apply it -- see\n'
  printf 'docs/updating.md.\n'
elif [ "$PREV_PHASE" = "runtime" ]; then
  printf '\nReopened. When you are done: ./scripts/finish-build.sh\n'
else
  printf '\nNext: ./scripts/pi-session.sh build\n'
fi
