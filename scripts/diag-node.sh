#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Where did this VM's Node come from, and when did it move?
#
#   ./scripts/diag-node.sh [instance]
#
# Asked because lima/agents.yaml provisions Node from NodeSource's **22.x**
# channel, and both VMs report 24.x. Until that is explained, any Node
# upgrade is a hand-edit to a box that the next build silently reverts --
# the "fix the spec, not the VM" rule, broken in the usual way.
#
# READ-ONLY, and deliberately NEVER root. It uses plain `limactl shell`
# and no vm_root, so it is safe to point at any instance including the
# live one. That matters: on 2026-12-26 a dev checkout run against the
# production VM produced 12 failures that were pure artefact, because
# vm_root could not resolve a secret for that instance and the error
# string got interpolated into every root-requiring check. Nothing here
# needs root -- dpkg's log and apt's metadata are world-readable -- so
# nothing here can reproduce that. Do not "improve" this with vm_root.
# ---------------------------------------------------------------------------
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO"
# shellcheck source=scripts/lib-vm.sh
. "$REPO/scripts/lib-vm.sh"
VM="${1:-$(vm_instance)}"

if [ -t 1 ]; then B=$'\033[1m'; Z=$'\033[0m'; else B=''; Z=''; fi
section() { printf '\n%s== %s ==%s\n' "$B" "$1" "$Z"; }
g() { limactl shell "$VM" -- bash -lc "$1" 2>&1; }

[ "$(limactl list --format '{{.Status}}' "$VM" 2>/dev/null | head -1 || true)" = "Running" ] || {
  echo "instance '$VM' is not running." >&2; exit 1; }

printf '%sNode provenance for instance: %s%s\n' "$B" "$VM" "$Z"

section "Which node, and what provides it"
g 'echo "node:      $(command -v node)  $(node --version 2>&1)"
   echo "realpath:  $(readlink -f "$(command -v node)" 2>/dev/null)"
   echo "all on PATH:"; which -a node 2>/dev/null | sed "s/^/  /"
   echo "owned by package:"
   dpkg -S "$(readlink -f "$(command -v node)" 2>/dev/null)" 2>&1 | sed "s/^/  /"'

section "What apt thinks is installed and available"
g 'apt-cache policy nodejs 2>&1 | head -20'

section "Which repository is configured"
g 'for f in /etc/apt/sources.list.d/*nodesource* /etc/apt/sources.list.d/*node*; do
     [ -f "$f" ] || continue; printf "%s:\n" "$f"; sed "s/^/  /" "$f"
   done 2>/dev/null; echo "(none listed above means no NodeSource repo file)"'

section "When did nodejs change? (dpkg history)"
# The answer to "who moved it" is usually here: an install line names the
# version that landed, an upgrade line names both sides and the date.
g 'zgrep -h " nodejs" /var/log/dpkg.log* 2>/dev/null \
     | grep -E " (install|upgrade) " | tail -15 | sed "s/^/  /"
   echo "--- apt history ---"
   zgrep -hA2 -E "^(Start-Date|Commandline).*" /var/log/apt/history.log* 2>/dev/null \
     | grep -iB1 -E "nodejs|node" | tail -20 | sed "s/^/  /"'

section "Is it held, and what else could it move to"
g 'echo "holds: $(apt-mark showhold 2>/dev/null | tr "\n" " ")"
   apt-cache madison nodejs 2>/dev/null | head -5 | sed "s/^/  /"'

section "WHO moved it to 24.x (uid 1000, so not the yaml)"
# The yaml installs 22.x as root. Something then switches the repo to
# node_24.x and upgrades, as the agent user, on every build. Nothing in
# the host repo asks for that, so it comes from a vendor installer Pi
# runs -- and which one decides where a version fix belongs: in our spec,
# or outside our control.
g 'echo "--- Pi'"'"'s deliverable ---"
   grep -niE "nodesource|node_24|setup_24|nodejs" "$HOME/agent-bootstrap/setup.sh" 2>/dev/null | head -10
   echo "--- other setup scripts ---"
   grep -liE "nodesource|node_24" "$HOME"/agent-bootstrap/*.sh 2>/dev/null | sed "s/^/  /"
   echo "--- downloaded installers kept by the build ---"
   ls -la /opt/agent-sandbox/installers/ 2>/dev/null | sed "s/^/  /"
   echo "--- any installer that mentions node 24 ---"
   grep -liE "node_24|setup_24" /opt/agent-sandbox/installers/* 2>/dev/null | sed "s/^/  /"'

section "Other Node runtimes on this box (vendors bundle their own)"
# Hermes ships its own interpreter; OpenClaw uses the system one. A
# version report that does not say WHICH node is being talked about is
# how two different answers both look correct.
g 'ls -d "$HOME"/.hermes/tools/node-* 2>/dev/null | sed "s/^/  hermes: /"
   ls -d "$HOME"/.nvm "$HOME"/.fnm /usr/local/lib/nodejs 2>/dev/null | sed "s/^/  other: /"
   echo "  openclaw gateway runs:"
   systemctl --user cat openclaw-gateway.service 2>/dev/null \
     | sed -n "s/^ExecStart=\([^ ]*\).*/    \1/p"'

printf '\n'
