#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Bring everything back up after a host reboot, a crash, or a power cut.
#
#   ./scripts/start-agents.sh            start what is down, report what is up
#   ./scripts/start-agents.sh --check    report only, change nothing
#
# Run it any time. Everything here is idempotent: if a piece is already
# running it is left alone, so this is also the fastest way to answer
# "are my agents actually up?"
#
# THE CHAIN, bottom to top. Each layer needs the one below it:
#
#   1. the SSH tunnel      host:44497 -> the Argo gateway at lambda5.
#                          NOT part of this repo and not on this host. If
#                          it is down both agents go quiet on Telegram
#                          with no error -- docs/linux.md says so, and it
#                          is the single most likely thing to be missing
#                          after a reboot, because a tunnel does not
#                          survive one.
#   2. the Lima VM         `agents`. Its own systemd brings the two
#                          gateways up inside it, and the egress lockdown
#                          re-applies on boot (provision scripts re-run).
#   3. the two gateways    hermes-gateway and openclaw-gateway, user
#                          services with linger on. Started by the VM, not
#                          by this script -- it only waits and reports.
#
# WHY THE ORDER MATTERS: the agents try to reach the gateway as soon as
# they start. Starting the VM first means both agents spend their first
# minute failing against a tunnel that is not there yet. Cheap to avoid.
#
# WHAT THIS DOES NOT DO. It does not touch vLLM, and it does not restart
# a gateway inside the VM that is merely unhealthy -- that is a repair,
# not a start, and it belongs in a diagnosis. It also never reaches past
# the VM boundary to fix anything: this repo's rule is to fix the spec
# and re-run, never to hand-patch the VM.
# ---------------------------------------------------------------------------
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO"
# shellcheck source=scripts/lib-vm.sh
. "$REPO/scripts/lib-vm.sh"
INSTANCE="$(vm_instance)"
TUNNEL_HOST="${ARGO_TUNNEL_HOST:-argo-tunnel}"

CHECK_ONLY=0
case "${1:-}" in
  --check) CHECK_ONLY=1 ;;
  "") ;;
  *) echo "usage: $0 [--check]" >&2; exit 2 ;;
esac

if [ -t 1 ]; then B=$'\033[1m'; R=$'\033[31m'; Y=$'\033[33m'; G=$'\033[32m'; Z=$'\033[0m'
else B=''; R=''; Y=''; G=''; Z=''; fi
step() { printf '\n%s== %s ==%s\n' "$B" "$*" "$Z"; }
ok()   { printf '  %sok%s    %s\n' "$G" "$Z" "$*"; }
warn() { printf '  %swarn%s  %s\n' "$Y" "$Z" "$*"; }
bad()  { printf '  %sdown%s  %s\n' "$R" "$Z" "$*"; }

FAILED=0

# The gateway's host:port, from the file bootstrap.sh generated. Falls
# back to the known default so this still works on a fresh clone.
GW="$(cat config/model-gateway 2>/dev/null || echo '192.168.5.2:44497')"
GW_PORT="${GW##*:}"

# ---------------------------------------------------------------------------
step "1. Argo tunnel (host loopback :$GW_PORT)"

tunnel_up() {
  # The real question is whether the far end answers, not whether a
  # process exists: a dead tunnel can hold the port open and refuse
  # every request. /v1/models is a cheap authenticated GET.
  [ "$(curl -sS -m 8 -o /dev/null -w '%{http_code}' \
       "http://127.0.0.1:$GW_PORT/v1/models" 2>/dev/null)" = "200" ]
}

if tunnel_up; then
  ok "answering on 127.0.0.1:$GW_PORT"
elif [ "$CHECK_ONLY" -eq 1 ]; then
  bad "not answering on 127.0.0.1:$GW_PORT"
  FAILED=1
else
  # Clear a half-dead master first. Without this, `ssh -f -N` sees an
  # existing control socket, exits 0, and changes nothing -- the failure
  # mode where the script reports success over a tunnel that is still
  # broken.
  ssh -O exit "$TUNNEL_HOST" >/dev/null 2>&1 || true
  printf '  starting the tunnel...\n'

  # BatchMode so a passphrase-protected key fails immediately with a
  # readable message instead of hanging a script forever on a prompt
  # nobody is watching.
  if ssh -f -N -o BatchMode=yes -o ConnectTimeout=15 "$TUNNEL_HOST" 2>/tmp/argo-tunnel.err; then
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      tunnel_up && break
      sleep 1
    done
    if tunnel_up; then
      ok "tunnel up, answering on 127.0.0.1:$GW_PORT"
    else
      bad "tunnel process started but the far end is not answering"
      FAILED=1
    fi
  else
    bad "could not start the tunnel"
    sed 's/^/        /' /tmp/argo-tunnel.err 2>/dev/null | head -5
    cat <<EOF

  This is the one step that may need you. Two usual causes:

    - the SSH key has a passphrase, so it cannot be loaded unattended.
      Run it yourself, once, and the agents will follow:

          ssh -f -N $TUNNEL_HOST

    - you are off the network that can reach lambda5 (VPN).

  Without this, both agents stay quiet on Telegram and report no error.
EOF
    FAILED=1
  fi
fi

# ---------------------------------------------------------------------------
step "2. The VM ($INSTANCE)"

vm_status() { limactl list --format '{{.Status}}' "$INSTANCE" 2>/dev/null | head -1; }
st="$(vm_status)"

if [ "$st" = "Running" ]; then
  ok "running"
elif [ -z "$st" ]; then
  bad "no instance called '$INSTANCE' exists -- this host has never been built"
  printf '        Build it with ./bootstrap.sh\n'
  FAILED=1
elif [ "$CHECK_ONLY" -eq 1 ]; then
  bad "status is '$st'"
  FAILED=1
else
  printf '  starting it (a minute or two)...\n'
  # KVM lives behind a group this shell may predate -- docs/linux.md is
  # explicit that setfacl is the wrong fix, because udev drops the ACL
  # whenever the qemu packages change. Re-exec under the group instead,
  # exactly as bootstrap.sh does.
  if [ -e /dev/kvm ] && [ ! -w /dev/kvm ] && command -v sg >/dev/null 2>&1; then
    printf '  (/dev/kvm is not writable by this shell; using sg kvm)\n'
    sg kvm -c "limactl start '$INSTANCE'" || true
  else
    limactl start "$INSTANCE" || true
  fi
  if [ "$(vm_status)" = "Running" ]; then
    ok "running"
  else
    bad "did not reach Running (status: $(vm_status))"
    FAILED=1
  fi
fi

# ---------------------------------------------------------------------------
step "3. The agents"

if [ "$(vm_status)" != "Running" ]; then
  warn "skipped -- the VM is not running"
  FAILED=1
else
  # The VM's own systemd starts these; linger is on, so they come back by
  # themselves. Give them a moment after a cold boot rather than calling
  # a slow start a failure.
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do
    out="$(limactl shell "$INSTANCE" -- bash -lc \
      'systemctl --user is-active hermes-gateway.service openclaw-gateway.service 2>/dev/null | tr "\n" " "' 2>/dev/null)"
    case "$out" in *inactive*|*activating*|*failed*|"") sleep 5 ;; *) break ;; esac
  done

  h="$(printf '%s' "$out" | awk '{print $1}')"
  o="$(printf '%s' "$out" | awk '{print $2}')"
  [ "$h" = "active" ] && ok "hermes-gateway: active"   || { bad "hermes-gateway: ${h:-unknown}";   FAILED=1; }
  [ "$o" = "active" ] && ok "openclaw-gateway: active" || { bad "openclaw-gateway: ${o:-unknown}"; FAILED=1; }

  # The sandbox is supposed to re-apply itself on boot. Say so plainly --
  # a VM that came back with egress open is the one outcome nobody wants
  # to discover later.
  ph="$(limactl shell "$INSTANCE" -- cat /etc/agent-sandbox/phase 2>/dev/null | tr -d '[:space:]')"
  case "$ph" in
    runtime) ok "sandbox phase: runtime (locked)" ;;
    "")      warn "could not read the sandbox phase" ;;
    *)       warn "sandbox phase is '$ph', not 'runtime' -- this VM is not locked" ;;
  esac
fi

# ---------------------------------------------------------------------------
step "Summary"

if [ "$FAILED" -eq 0 ]; then
  cat <<EOF
  Everything is up.

  A gateway being "active" is not proof an agent can reach a model, and
  a 200 from the tunnel is not proof either. For that:

      ./verify/verify.sh --models      the full suite, with real completions

  And the check no script does: message each bot and watch it answer.
EOF
else
  printf '  %sSomething above is down.%s Fix it top-down -- the tunnel first,\n' "$R" "$Z"
  printf '  since the VM and both agents depend on it.\n\n'
  printf '  Diagnosis, once things are running:\n'
  printf '      ./verify/verify.sh --models\n'
  printf '      ./scripts/diag-compression.sh\n'
  exit 1
fi
