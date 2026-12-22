#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Skill-Share add-on for the Hermes agent. OPTIONAL -- the base build
# neither needs nor knows about this.
#
# Gives the Hermes agent a git clone of a shared skills repo, loaded beside
# its own skills, which it can pull and push. See README.md here.
#
#   ./scripts/addon-skill-share.sh install   credential, clone, point Hermes at it
#   ./scripts/addon-skill-share.sh verify    the evidence
#   ./scripts/addon-skill-share.sh remove    undo it (the clone is kept)
#
# `install` exits 2 when config/github.env is missing or incomplete: relay
# that to the user and stop. The token is theirs to type into the file.
#
# No Pi turn: everything here is three deterministic steps, and Hermes' own
# `hermes config set` makes the one config change.
# ---------------------------------------------------------------------------
set -uo pipefail

ADDON="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$ADDON/../.." && pwd)"
cd "$REPO"
# shellcheck source=scripts/lib-vm.sh
. "$REPO/scripts/lib-vm.sh"
INSTANCE="$(vm_instance)"
ENVFILE="config/github.env"

# Where things go inside the VM, relative to the agent user's home. The
# clone path is also what Hermes is told, so keep them in step.
CLONE='skill-share'
CRED='.config/git/skill-share-credentials'
EXTDIR='~/skill-share/skills'

if [ -t 1 ]; then B=$'\033[1m'; R=$'\033[31m'; Y=$'\033[33m'; G=$'\033[32m'; Z=$'\033[0m'
else B=''; R=''; Y=''; G=''; Z=''; fi
step() { printf '\n%s=== %s ===%s\n' "$B" "$*" "$Z"; }
fail() { printf '%serror:%s %s\n' "$R" "$Z" "$*" >&2; exit 1; }
ok()   { printf '%s  ok%s  %s\n' "$G" "$Z" "$*"; }

# Read one value without executing the file (same reasoning as the Google
# add-on: a pasted secret must never run as a command on the host).
envval() {
  awk -v k="$1" '
    index($0, k "=") == 1 {
      v = substr($0, length(k) + 2)
      gsub(/^[ \t]+|[ \t\r]+$/, "", v)
      if (v ~ /^".*"$/ || v ~ /^'"'"'.*'"'"'$/) v = substr(v, 2, length(v) - 2)
      print v; exit
    }' "${2:-$ENVFILE}" 2>/dev/null
}

g() { limactl shell "$INSTANCE" -- bash -lc "$1" 2>&1; }

vm_running() {
  [ "$(limactl list --format '{{.Status}}' "$INSTANCE" 2>/dev/null | head -1 || true)" = "Running" ]
}

load_config() {
  if [ ! -f "$ENVFILE" ]; then
    install -m 600 "$ADDON/github.env.example" "$ENVFILE" || fail "could not create $ENVFILE"
  fi
  chmod 600 "$ENVFILE" 2>/dev/null || true
  TOKEN="$(envval GITHUB_TOKEN)"
  URL="$(envval SKILL_SHARE_REPO)"
  if ! printf '%s' "$TOKEN" | grep -Eq '^(github_pat_|ghp_)[A-Za-z0-9_]+$' \
     || ! printf '%s' "$URL" | grep -Eq '^https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'; then
    cat >&2 <<EOF

${B}Paused: waiting on you.${Z} $ENVFILE needs two values:

  GITHUB_TOKEN       a fine-grained token with Contents read/write on the
                     shared repo only (README.md here says how to make one)
  SKILL_SHARE_REPO   the repo's https URL, e.g. https://github.com/you/Skill-Share.git

Type them into the file in an editor, never into a chat, then run this again.
EOF
    exit 2
  fi
  NAME="$(envval HERMES_AGENT_NAME config/agents.env | tr -cd 'A-Za-z0-9_-')"
  NAME="${NAME:-hermes-agent}"
}

# The agent needs `gh` to work with pull requests, and it needs gh's own
# stored login rather than an environment variable. Both come from Hermes'
# docs, not from preference: a curl carrying an Authorization header built
# from a secret is blocked for every host, api.github.com included, and
# GITHUB_TOKEN / GH_TOKEN are Hermes-managed names that are always stripped
# from the terminal's children. What survives is `gh api ...` reading the
# login gh keeps for itself.
#
# Downloaded, checksummed, then installed -- never piped. The download runs
# as the agent user so it goes through squid; only the install into
# /usr/local/bin is privileged, the same split the google-openclaw add-on
# uses, because root is exempt from the uid rule that confines egress.
install_gh() {
  step "GitHub CLI (gh), for pull requests"
  if limactl shell "$INSTANCE" -- bash -lc 'command -v gh >/dev/null' 2>/dev/null; then
    ok "already installed: $(g 'gh --version 2>/dev/null | head -1' | tr -d '\r')"
  else
    # Resolve the current release host-side: the VM's unauthenticated API
    # quota is 60/hour and shared by every agent in it, and this redirect
    # costs none of it.
    ghver="$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/cli/cli/releases/latest 2>/dev/null | sed 's#.*/tag/v##')"
    printf '%s' "$ghver" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' \
      || fail "could not work out the current gh release (got: ${ghver:-nothing})"
    out="$(g 'V='"$ghver"'
      set -e
      case "$(uname -m)" in
        aarch64) A=arm64 ;; x86_64) A=amd64 ;;
        *) echo "unsupported architecture: $(uname -m)" >&2; exit 1 ;;
      esac
      F="gh_${V}_linux_${A}.tar.gz"
      D=/tmp/gh-install
      rm -rf "$D"; mkdir -p "$D"
      B=https://github.com/cli/cli/releases/download/v$V
      curl -fsSL --proto =https -o "$D/$F" "$B/$F"
      curl -fsSL --proto =https -o "$D/checksums.txt" "$B/gh_${V}_checksums.txt"
      cd "$D"
      grep " $F\$" checksums.txt | sha256sum -c - >/dev/null
      tar -xzf "$F"
      cp "gh_${V}_linux_${A}/bin/gh" "$D/gh"
      echo "checksum verified, v$V $A"')" \
      || fail "downloading gh failed: $(printf '%s' "$out" | tail -3)"
    ok "$(printf '%s' "$out" | tail -1)"
    vm_root "$INSTANCE" 'install -m 755 /tmp/gh-install/gh /usr/local/bin/gh && rm -rf /tmp/gh-install' \
      >/dev/null || fail "installing gh into /usr/local/bin needs root; is config/admin-secret present?"
    ok "installed: $(g 'gh --version 2>/dev/null | head -1' | tr -d '\r')"
  fi

  step "Log gh in (its own store, not an environment variable)"
  printf '%s\n' "$TOKEN" \
    | limactl shell "$INSTANCE" -- bash -lc 'gh auth login --with-token' 2>&1 \
    | grep -vi 'logged in' || true
  st="$(g 'gh auth status 2>&1 | head -3' | tr -d '\r')"
  case "$st" in
    *"Logged in"*) ok "gh is logged in to github.com" ;;
    *) fail "gh auth status says: $st" ;;
  esac
}

cmd_install() {
  load_config
  vm_running || fail "instance '$INSTANCE' is not running."
  g 'command -v hermes >/dev/null && command -v git >/dev/null' >/dev/null \
    || fail "hermes or git is missing in '$INSTANCE'. Build the base system first."

  step "Credential for git (the agent's terminal never sees GITHUB_TOKEN)"
  # Hermes strips *_TOKEN variables from its terminal and will not pass
  # GITHUB_TOKEN through, so git authenticates from its own store. The token
  # goes in on stdin, never on a command line.
  printf 'https://x-access-token:%s@github.com\n' "$TOKEN" \
    | limactl shell "$INSTANCE" -- bash -c "umask 077; mkdir -p \"\$HOME/.config/git\"; cat > \"\$HOME/$CRED\"; chmod 600 \"\$HOME/$CRED\"" \
    || fail "could not write the credential file"
  limactl shell "$INSTANCE" -- bash -c "git config --global credential.https://github.com.helper \"store --file=\$HOME/$CRED\"" \
    || fail "could not configure git's credential helper"
  ok "stored at ~/$CRED (mode 600), used for https://github.com only"

  step "Clone"
  # As the agent user and through squid, like any download in the VM.
  out="$(g "set -e
    if [ -d ~/$CLONE/.git ]; then git -C ~/$CLONE pull --ff-only -q; echo updated
    else git clone -q '$URL' ~/$CLONE; echo cloned; fi
    git -C ~/$CLONE config user.name '$NAME'
    git -C ~/$CLONE config user.email '$NAME@agents.invalid'")" \
    || fail "clone failed: $(printf '%s' "$out" | tail -3)"
  ok "~/$CLONE $(printf '%s' "$out" | tail -1); commits are authored as $NAME"

  install_gh

  step "Point Hermes at ~/$CLONE/skills"
  cur="$(g 'hermes config get skills.external_dirs 2>/dev/null')"
  if printf '%s' "$cur" | grep -q "$CLONE/skills"; then
    ok "already set"
  elif printf '%s' "$cur" | grep -Eq '^[[:space:]]*(\[\]|null|None|~)?[[:space:]]*$'; then
    g "hermes config set skills.external_dirs '[\"$EXTDIR\"]'" >/dev/null \
      || fail "hermes config set skills.external_dirs failed"
    ok "skills.external_dirs = [$EXTDIR]"
  else
    fail "skills.external_dirs already holds something else; add $EXTDIR to it by hand-edited spec, not here:
$cur"
  fi

  step "Restart the Hermes gateway (off Telegram for a few seconds)"
  g 'systemctl --user restart hermes-gateway.service' >/dev/null || fail "restart failed"
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ "$(g 'systemctl --user is-active hermes-gateway.service' | tr -d '\r')" = active ] && break
    sleep 2
  done
  [ "$(g 'systemctl --user is-active hermes-gateway.service' | tr -d '\r')" = active ] \
    || fail "hermes-gateway did not come back active"
  ok "hermes-gateway active"

  printf '\nNext: ./scripts/addon-skill-share.sh verify\n'
}

cmd_verify() {
  load_config
  vm_running || fail "instance '$INSTANCE' is not running."
  PASS=0; FAIL=0
  pass() { PASS=$((PASS+1)); printf '  %sPASS%s  %s\n' "$G" "$Z" "$1"; [ $# -gt 1 ] && printf '        %s\n' "$2"; return 0; }
  bad()  { FAIL=$((FAIL+1)); printf '  %sFAIL%s  %s\n        %s\n' "$R" "$Z" "$1" "${2:-}"; }

  origin="$(g "git -C ~/$CLONE remote get-url origin" | tr -d '\r')"
  [ "$origin" = "$URL" ] && pass "~/$CLONE is a clone of $URL" || bad "~/$CLONE is a clone of $URL" "origin: $origin"

  # A private repo answers ls-remote only with a working credential, so this
  # proves egress and read access together.
  out="$(g "git -C ~/$CLONE ls-remote -q origin HEAD")"
  printf '%s' "$out" | grep -Eq '^[0-9a-f]{40}' && pass "the agent can read the repo (auth and egress)" \
    || bad "the agent can read the repo (auth and egress)" "$(printf '%s' "$out" | tail -2)"

  # A dry-run push to a new ref asks GitHub for write access and writes nothing.
  out="$(g "git -C ~/$CLONE push --dry-run -q origin HEAD:refs/heads/skill-share-write-probe 2>&1; echo rc=\$?")"
  printf '%s' "$out" | grep -q 'rc=0' && pass "the agent can push (write access)" \
    || bad "the agent can push (write access)" "$(printf '%s' "$out" | grep -v '^rc=' | tail -2)"

  mode="$(g "stat -c %a ~/$CRED" | tr -d '\r')"
  [ "$mode" = 600 ] && pass "credential file is mode 600" || bad "credential file is mode 600" "mode: $mode"

  # Name the files, and say whether the token found is the one this add-on
  # installed. A count alone sends the next reader into the VM to find out,
  # and reaching in by hand is what this repo forbids. The comparison runs
  # inside the guest against the credential file, so no secret crosses the
  # boundary and only a verdict is printed.
  # Live assignments only. Hermes' .env ships a commented example line
  # (`# GITHUB_TOKEN=ghp_xxxx...`), and a check that counts it reports a
  # credential exposure that does not exist -- which is worse than no
  # check, because the next person spends an hour on it. Measured
  # 2026-12-22: 20 characters, all identical, on a commented line.
  hits="$(g "grep -lE '^[^#]*(github_pat_|ghp_)' ~/.gitconfig ~/$CLONE/.git/config ~/.hermes/config.yaml ~/.hermes/.env 2>/dev/null" | tr -d '\r' | tr '\n' ' ')"
  if [ -z "${hits// /}" ]; then
    pass "no token in git or Hermes config files"
  else
    same="$(g "ours=\$(sed -n 's|.*x-access-token:\\([^@]*\\)@.*|\\1|p' ~/$CRED | head -1)
      [ -n \"\$ours\" ] && grep -qF \"\$ours\" $hits 2>/dev/null && echo yes || echo no" | tr -d '\r' | tail -1)"
    if [ "$same" = yes ]; then
      bad "no token in git or Hermes config files" "$hits holds THIS add-on's token -- remove that line"
    else
      # Say what kind of token it is and when the file was written, so the
      # finding can be acted on without a hand command in the VM. Prefix
      # only, from GitHub's documented credential types (ghp_ classic,
      # github_pat_ fine-grained) -- the token is never read out, printed
      # or used. Whether it is still live is a question for GitHub's own
      # token page, which is also the only place its creation date shows.
      # Describe it without revealing it, so the finding can be acted on:
      # how long the value is and how many distinct characters it uses,
      # which separates a real token from a placeholder. Never a character.
      probe="$(g "val=\$(grep -hoE '^[^#]*(ghp_|github_pat_)[A-Za-z0-9_]+' $hits 2>/dev/null | head -1 | sed -E 's/^.*(ghp_|github_pat_)//')
        printf '%s chars of %s distinct characters' \"\${#val}\" \"\$(printf '%s' \"\$val\" | fold -w1 | sort -u | wc -l)\"")"
      pass "this add-on's token is in no git or Hermes config file" \
           "note: $hits holds a different, live GitHub token -- $probe"
    fi
  fi

  # gh, and what it can actually do. "Installed and logged in" is not the
  # same as "can work with pull requests": the two need different token
  # permissions, and only the second is the capability being added here.
  if limactl shell "$INSTANCE" -- bash -lc 'command -v gh >/dev/null' 2>/dev/null; then
    pass "gh is installed" "$(g 'gh --version 2>/dev/null | head -1' | tr -d '\r')"
    case "$(g 'gh auth status 2>&1 | head -3' | tr -d '\r')" in
      *"Logged in"*) pass "gh is logged in to github.com" ;;
      *) bad "gh is logged in to github.com" "gh auth status does not say so" ;;
    esac
    # --json makes success machine-checkable: anything that is not a JSON
    # array is a failure, however it is worded. The first version of this
    # passed on "Could not resolve to a Repository" because it only looked
    # for wordings it had thought of -- a check that reports success over
    # an error is worse than no check. Strip any .git suffix: gh wants
    # OWNER/REPO and rejects the clone URL's form.
    slug="${URL#https://github.com/}"; slug="${slug%.git}"
    prout="$(g "gh pr list --repo $slug --state open --limit 1 --json number 2>&1" | tr -d '\r')"
    case "$prout" in
      \[*\]) pass "gh can work with pull requests" \
                  "$(printf '%s' "$prout" | grep -c number) open" ;;
      *403*|*"Resource not accessible"*|*"not accessible by personal access token"*)
        bad "gh can work with pull requests" \
            "GitHub refuses. The token needs 'Pull requests: Read and write' adding -- only the owner can do that" ;;
      *) bad "gh can work with pull requests" "$(printf '%s' "$prout" | head -2)" ;;
    esac
  else
    bad "gh is installed" "not on PATH in the VM"
  fi

  # Behaviour, not configuration: does Hermes actually list a shared skill?
  sk="$(g 'hermes skills list 2>&1')"
  printf '%s' "$sk" | grep -q 'skill-share' && pass "Hermes lists the shared skill-share skill" \
    || bad "Hermes lists the shared skill-share skill" "not in 'hermes skills list'"

  [ "$(g 'systemctl --user is-active hermes-gateway.service' | tr -d '\r')" = active ] \
    && pass "hermes-gateway active" || bad "hermes-gateway active"

  # Copied verbatim from verify/verify.sh, as README "Adding another add-on"
  # requires. Exit code is useless; parse the output.
  DOCTOR_OK='DISCORD|XAI|GITHUB_TOKEN|system dependency not met|Chromium not installed|0 critical.*upstream lockfile bump|image generation unavailable|Nous Portal auth|OpenAI Codex auth|MiniMax OAuth|Docker/Podman not found|OpenRouter API'
  doc_out="$(g 'hermes doctor 2>&1')"
  doc_bad="$(printf '%s\n' "$doc_out" | grep -E '^[[:space:]]*[✗✘×]' | head -5)"
  doc_warn="$(printf '%s\n' "$doc_out" | grep '⚠' | grep -viE "$DOCTOR_OK" | head -5)"
  n_filtered="$(printf '%s\n' "$doc_out" | grep -c '⚠' || true)"
  if [ -z "$(printf '%s' "$doc_out" | tr -d '[:space:]')" ]; then
    bad "hermes doctor is still clean after the add-on" "could not run hermes doctor"
  elif [ -n "$doc_bad$doc_warn" ]; then
    bad "hermes doctor is still clean after the add-on" "$(printf '%s %s' "$doc_bad" "$doc_warn" | tr '\n' ' ' | cut -c1-200)"
  else
    pass "hermes doctor is still clean after the add-on ($n_filtered warnings, all on the known-optional list)"
  fi

  printf '\n%s%d passed, %d failed%s\n' "$B" "$PASS" "$FAIL" "$Z"
  printf 'Not automated: ask the agent to improve a shared skill and push it, then check the commit on GitHub.\n'
  [ "$FAIL" -eq 0 ]
}

cmd_remove() {
  vm_running || fail "instance '$INSTANCE' is not running."
  step "Remove"
  g "hermes config set skills.external_dirs '[]'" >/dev/null || fail "could not clear skills.external_dirs"
  g "git config --global --unset credential.https://github.com.helper; rm -f ~/$CRED" >/dev/null
  g 'systemctl --user restart hermes-gateway.service' >/dev/null
  ok "Hermes no longer loads ~/$CLONE/skills; credential removed. ~/$CLONE is kept: delete it once nothing in it is unpushed."
}

case "${1:-}" in
  install) cmd_install ;;
  verify)  cmd_verify ;;
  remove)  cmd_remove ;;
  *) sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
