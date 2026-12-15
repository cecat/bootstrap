# shellcheck shell=bash
# ---------------------------------------------------------------------------
# Sourced, not run: how the host scripts act as root inside the VM.
#
#   . scripts/lib-vm.sh
#   vm_root <instance> '<shell script>'      run it as root in the guest
#   vm_admin_init <instance>                 install the admin secret's hash
#
# Why this exists. The agents run as the Lima user, and so does everything
# the host sends through `limactl shell` -- it is the only account Lima
# sets up. That user has passwordless sudo while Pi builds and loses it
# when the build is locked (`agent-egress runtime`), because the egress
# lockdown is matched on uid and root is exempt: an agent that can sudo is
# not confined by it.
#
# After the lock the host still needs root -- to re-push config, reopen the
# build phase, read policy state for verify.sh. It gets there through
# /usr/local/sbin/agent-admin, which runs a script as root only when handed
# a secret whose hash matches a root-only file in the guest. The secret
# lives in config/admin-secret on the host and is never written to the VM,
# so the agents, who share the uid but not the secret, cannot use the door.
#
# A VM built before 2026-11-14 has no agent-admin and an open sudo. Both
# functions fall back to plain sudo there, so the scripts keep working
# against it.
# ---------------------------------------------------------------------------

_LIB_VM_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Which VM does THIS checkout drive?
#
#   $AGENTS_VM          an explicit override, for a one-off
#   config/instance     what this checkout is for  <-- the durable answer
#   agents              the default, so a fresh clone behaves as it always did
#
# `config/instance` exists because an environment variable is the wrong
# place to keep the difference between a test VM and the one somebody
# depends on. Two checkouts now drive two VMs from one host, and
# `bootstrap.sh --rebuild` deletes the instance it resolves along with
# that instance's admin secret. Keyed on an env var alone, one forgetful
# shell in the dev checkout destroys production. A file in the checkout
# cannot be forgotten, is gitignored so it never travels or commits, and
# is read the same way by every script that sources this.
vm_instance() {
  if [ -n "${AGENTS_VM:-}" ]; then printf '%s' "$AGENTS_VM"; return; fi
  local f="$_LIB_VM_REPO/config/instance" v=""
  [ -r "$f" ] && v="$(tr -d '[:space:]' <"$f" 2>/dev/null)"
  case "$v" in
    ''|*[!A-Za-z0-9._-]*) printf 'agents' ;;   # malformed is not a licence to guess
    *) printf '%s' "$v" ;;
  esac
}

# The host's only way to root in a locked VM, resolved per instance.
#
# Order matters, and the third branch is load-bearing. A VM built before
# the split holds sha256(config/admin-secret) at
# /etc/agent-sandbox/admin.sha256, and vm_admin_init cannot replace it
# once sudo is locked -- it returns early. So an existing unsuffixed
# secret is ADOPTED AS IS, never renamed and never regenerated:
# generating a fresh one would install nothing and silently strand the
# host with no root path, discovered at the next repair.
_vm_secret_path() {
  local inst; inst="$(vm_instance)"
  if [ -n "${VM_ADMIN_SECRET_OVERRIDE:-}" ]; then printf '%s' "$VM_ADMIN_SECRET_OVERRIDE"
  elif [ -s "$_LIB_VM_REPO/config/admin-secret-$inst" ]; then printf '%s' "$_LIB_VM_REPO/config/admin-secret-$inst"
  elif [ -s "$_LIB_VM_REPO/config/admin-secret" ]; then printf '%s' "$_LIB_VM_REPO/config/admin-secret"
  else printf '%s' "$_LIB_VM_REPO/config/admin-secret-$inst"
  fi
}
VM_ADMIN_SECRET="${VM_ADMIN_SECRET:-$(_vm_secret_path)}"

# Make the secret if there is none. Generated, never supplied -- the same
# reasoning as OPENCLAW_GATEWAY_TOKEN. Losing this file locks the host out
# of root in a finished VM; the way back is ./bootstrap.sh --rebuild.
vm_admin_secret_ensure() {
  [ -s "$VM_ADMIN_SECRET" ] && return 0
  ( umask 077; openssl rand -hex 32 > "$VM_ADMIN_SECRET" ) || return 1
  chmod 600 "$VM_ADMIN_SECRET"
}

vm_sudo_open() {
  limactl shell "$1" -- sudo -n true >/dev/null 2>&1
}

vm_root() {
  local vm="$1" script="$2"
  if vm_sudo_open "$vm"; then
    limactl shell "$vm" -- sudo bash -c "$script"
  elif [ -s "$VM_ADMIN_SECRET" ]; then
    # The secret is the first line of stdin, the script is the rest. It is
    # never an argument: arguments are visible in the guest's process list
    # to the very user it must be kept from.
    { tr -d '\r\n' < "$VM_ADMIN_SECRET"; printf '\n%s\n' "$script"; } \
      | limactl shell "$vm" -- sudo -n /usr/local/sbin/agent-admin
  else
    echo "vm_root: sudo is locked in '$vm' and ${VM_ADMIN_SECRET#"$_LIB_VM_REPO"/} is missing." >&2
    echo "Without that file the host has no way to root in a finished VM." >&2
    return 1
  fi
}

# Install the hash of the host's secret where only root can read it. Only
# possible while sudo is still open; on a locked VM the hash is already
# there, and a mismatch shows up as agent-admin refusing.
vm_admin_init() {
  local vm="$1" hash
  vm_admin_secret_ensure || { echo "could not create $VM_ADMIN_SECRET" >&2; return 1; }
  vm_sudo_open "$vm" || return 0
  hash="$(tr -d '\r\n' < "$VM_ADMIN_SECRET" | openssl dgst -sha256 | awk '{print $NF}')"
  case "$hash" in *[!a-f0-9]*|'') echo "could not hash the admin secret" >&2; return 1 ;; esac
  limactl shell "$vm" -- sudo bash -c "
    install -d -m 0755 /etc/agent-sandbox
    umask 077
    printf '%s\n' '$hash' > /etc/agent-sandbox/admin.sha256
    chown root:root /etc/agent-sandbox/admin.sha256
    chmod 0600 /etc/agent-sandbox/admin.sha256
  "
}

# The VM definition THIS checkout wants: lima/agents.yaml, with the
# memory line replaced when config/agents.env sets VM_MEMORY (a whole
# number of GiB, e.g. "32"). The template's 8GiB suits a laptop; a host
# that can spare more says so here, not by editing the committed file.
# Both bootstrap.sh (at creation) and upgrade-vm.sh (which replaces the
# frozen copy) use this, so a resize survives the next upgrade.
vm_memory() {
  local v=""
  v="$(sed -n 's/^VM_MEMORY="\{0,1\}\([^"]*\)"\{0,1\}[[:space:]]*$/\1/p' \
        "$_LIB_VM_REPO/config/agents.env" 2>/dev/null | tail -1)"
  case "$v" in
    '') ;;
    *[!0-9]*) printf 'VM_MEMORY="%s" in config/agents.env is not a whole number of GiB\n' "$v" >&2; return 1 ;;
    *) printf '%s' "$v" ;;
  esac
}
vm_definition() {   # vm_definition <out-file>
  local mem
  mem="$(vm_memory)" || return 1
  if [ -n "$mem" ]; then
    sed -E "s/^memory:.*/memory: \"${mem}GiB\"/" "$_LIB_VM_REPO/lima/agents.yaml" >"$1"
  else
    cp "$_LIB_VM_REPO/lima/agents.yaml" "$1"
  fi
}
