#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Skill-Share for the OpenClaw agents. OPTIONAL -- the base build neither
# needs nor knows about this.
#
# Gives every OpenClaw agent in the gateway one shared clone of a skills
# repo, loaded beside their own skills. See README.md here.
#
#   ./scripts/addon-skill-share-openclaw.sh install   credential, clone, config
#   ./scripts/addon-skill-share-openclaw.sh verify    the evidence
#   ./scripts/addon-skill-share-openclaw.sh remove    undo it (clone kept)
#
# `install` exits 2 when config/github.env is missing a value: relay that to
# the user and stop. The token is theirs to type into the file.
#
# One clone, not one per agent. OpenClaw's `skills.load.extraDirs` is
# gateway-wide -- its docs say "All agents using that config" -- so a clone
# per agent would mean listing each one and having every shared skill appear
# n times under the same name, colliding in the precedence order.
#
# Kept apart from the Hermes clone on purpose: that one does branch work for
# pull requests, and a checkout there would change the files underneath
# whoever else is reading them.
#
# This installs git credentials only, not gh -- which is not the same as
# the OpenClaw agents lacking gh. The Hermes add-on puts gh in
# /usr/local/bin, and every agent is the same OS user sharing one
# ~/.config/gh/hosts.yml, so gh speaks as the *Hermes* token for all of
# them. Revoking the OpenClaw token stops this agent pushing commits; it
# does not stop it opening pull requests. See README.md.
# ---------------------------------------------------------------------------
set -uo pipefail

ADDON="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$ADDON/../.." && pwd)"
cd "$REPO"
# shellcheck source=scripts/lib-vm.sh
. "$REPO/scripts/lib-vm.sh"
INSTANCE="$(vm_instance)"
ENVFILE="config/github.env"

# Paths inside the VM, relative to the agent user's home.
CLONE='skill-share-openclaw'
CRED='.config/git/skill-share-openclaw-credentials'

if [ -t 1 ]; then B=$'\033[1m'; R=$'\033[31m'; Y=$'\033[33m'; G=$'\033[32m'; Z=$'\033[0m'
else B=''; R=''; Y=''; G=''; Z=''; fi
step() { printf '\n%s=== %s ===%s\n' "$B" "$*" "$Z"; }
fail() { printf '%serror:%s %s\n' "$R" "$Z" "$*" >&2; exit 1; }
ok()   { printf '%s  ok%s  %s\n' "$G" "$Z" "$*"; }

# Read one value without executing the file: it holds pasted secrets, and
# one backtick in a mistyped token would otherwise run as a command here.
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

load_config() {
  [ -f "$ENVFILE" ] || fail "$ENVFILE is missing. Run the Hermes skill-share add-on first, or create it from addons/skill-share/github.env.example."
  TOKEN="$(envval OPENCLAW_GITHUB_TOKEN)"
  URL="$(envval SKILL_SHARE_REPO)"
  if ! printf '%s' "$TOKEN" | grep -Eq '^(github_pat_|ghp_)[A-Za-z0-9_]+$' \
     || ! printf '%s' "$URL" | grep -Eq '^https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+'; then
    cat >&2 <<EOF

${B}Paused: waiting on you.${Z} $ENVFILE needs:

  OPENCLAW_GITHUB_TOKEN   a fine-grained token with Contents read/write on
                          the shared repo only -- separate from the Hermes
                          agent's, so either can be revoked alone
  SKILL_SHARE_REPO        the repo's https URL (already set if the Hermes
                          add-on is installed)

Type the token into the file in an editor, never into a chat, then run again.
EOF
    exit 2
  fi
}

cmd_install() {
  load_config
  [ "$(limactl list --format '{{.Status}}' "$INSTANCE" 2>/dev/null | head -1 || true)" = Running ] \
    || fail "instance '$INSTANCE' is not running."
  g 'command -v openclaw >/dev/null && command -v git >/dev/null' >/dev/null \
    || fail "openclaw or git is missing in '$INSTANCE'. Build the base system first."

  step "Credential, separate from the Hermes agent's"
  # Repo-local, not global: the global helper already points at the Hermes
  # agent's token, and the whole point of a second token is that either can
  # be revoked without the other. The token goes in on stdin, never on a
  # command line where it would reach the process table.
  printf 'https://x-access-token:%s@github.com\n' "$TOKEN" \
    | limactl shell "$INSTANCE" -- bash -c "umask 077; mkdir -p \"\$HOME/.config/git\"; cat > \"\$HOME/$CRED\"; chmod 600 \"\$HOME/$CRED\"" \
    || fail "could not write the credential file"
  ok "stored at ~/$CRED (mode 600)"

  step "Clone, shared by every OpenClaw agent in the gateway"
  # Three traps here, each of which ends with this clone acting as the *other*
  # agent while looking correctly configured, so "revoke one" becomes fiction:
  #
  # 1. git does not expand ~ or $HOME inside a config value, it stores the
  #    characters. A helper pointing at an unresolvable path fails silently,
  #    so $home is resolved here and written in full.
  # 2. credential.helper is multi-valued and *accumulates*, global before
  #    local, so the Hermes helper answers first. gitcredentials documents the
  #    cure: "configured to the empty string ... resets the helper list to
  #    empty", hence the empty --replace-all before the --add.
  # 3. The order below is load-bearing. git does not only *read* helpers, it
  #    writes: after a successful authentication it calls `approve`, and every
  #    helper in the list stores the credential. Cloning or pulling before the
  #    local helper exists therefore fills with the Hermes token and then
  #    hands it to our store, silently overwriting this agent's token with the
  #    other one. It did exactly that on 2026-12-22, and nothing looked wrong:
  #    both files were mode 600, both held a valid token, and every push
  #    passed -- as Gandalf. So the helper is in place before any network git
  #    runs, passed with -c for the clone, which has no local config yet.
  home="$(g 'printf %s "$HOME"' | tr -d '\r')"
  [ -n "$home" ] || fail "could not read the agent user's home directory"
  out="$(g "set -e
    helper='store --file=$home/$CRED'
    setcred() {
      git -C ~/$CLONE config --local --unset-all credential.https://github.com.helper 2>/dev/null || true
      git -C ~/$CLONE config --local --replace-all credential.helper ''
      git -C ~/$CLONE config --local --add credential.helper \"\$helper\"
    }
    if [ -d ~/$CLONE/.git ]; then setcred; git -C ~/$CLONE pull --ff-only -q; echo updated
    else git -c credential.helper= -c credential.helper=\"\$helper\" clone -q '$URL' ~/$CLONE; setcred; echo cloned; fi
    git -C ~/$CLONE config user.name 'OpenClaw'
    git -C ~/$CLONE config user.email 'openclaw@agents.invalid'")" \
    || fail "clone failed: $(printf '%s' "$out" | tail -3)"
  ok "~/$CLONE $(printf '%s' "$out" | tail -1), using its own credential"

  step "Point OpenClaw at ~/$CLONE/skills"
  # skills.load.extraDirs is gateway-wide and lowest precedence (7 of 7), so
  # a same-named local skill still wins. Absolute path: OpenClaw does not
  # warn when an extraDirs path does not exist, it just loads nothing.
  cur="$(g 'openclaw config get skills.load.extraDirs 2>/dev/null' | tr -d '\r')"
  if printf '%s' "$cur" | grep -q "$CLONE/skills"; then
    ok "already set"
  else
    case "$cur" in
      ''|'[]'|null|undefined|'not set'*)
        g "openclaw config set skills.load.extraDirs '[\"$home/$CLONE/skills\"]'" >/dev/null \
          || fail "openclaw config set skills.load.extraDirs failed" ;;
      *) fail "skills.load.extraDirs already holds something else; add $home/$CLONE/skills to it deliberately rather than here:
$cur" ;;
    esac
    ok "skills.load.extraDirs = [$home/$CLONE/skills]"
  fi

  step "Restart the OpenClaw gateway (every agent is off Telegram briefly)"
  g 'systemctl --user restart openclaw-gateway.service' >/dev/null || fail "restart failed"
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ "$(g 'systemctl --user is-active openclaw-gateway.service' | tr -d '\r')" = active ] && break
    sleep 2
  done
  [ "$(g 'systemctl --user is-active openclaw-gateway.service' | tr -d '\r')" = active ] \
    || fail "openclaw-gateway.service did not come back active"
  ok "openclaw-gateway.service active"

  printf '\nNext: ./scripts/addon-skill-share-openclaw.sh verify\n'
}

cmd_verify() {
  load_config
  PASS=0; FAIL=0
  pass() { PASS=$((PASS+1)); printf '  %sPASS%s  %s\n' "$G" "$Z" "$1"; [ $# -gt 1 ] && printf '        %s\n' "$2"; return 0; }
  bad()  { FAIL=$((FAIL+1)); printf '  %sFAIL%s  %s\n        %s\n' "$R" "$Z" "$1" "${2:-}"; return 0; }

  origin="$(g "git -C ~/$CLONE remote get-url origin" | tr -d '\r')"
  [ "$origin" = "$URL" ] && pass "~/$CLONE is a clone of $URL" \
    || bad "~/$CLONE is a clone of $URL" "origin: $origin"

  # A private repo answers ls-remote only with a working credential, so this
  # proves the separate token, the repo-local config and egress together.
  out="$(g "git -C ~/$CLONE ls-remote -q origin HEAD")"
  printf '%s' "$out" | grep -Eq '^[0-9a-f]{40}' \
    && pass "the agents can read the repo with their own token" \
    || bad "the agents can read the repo with their own token" "$(printf '%s' "$out" | tail -2)"

  out="$(g "git -C ~/$CLONE push --dry-run -q origin HEAD:refs/heads/openclaw-write-probe 2>&1; echo rc=\$?")"
  printf '%s' "$out" | grep -q 'rc=0' && pass "the agents can push" \
    || bad "the agents can push" "$(printf '%s' "$out" | grep -v '^rc=' | tail -2)"

  # Ask git which credential it would actually send, rather than comparing
  # the files. Two distinct files prove nothing: a repo-local helper whose
  # path does not resolve fails silently and git falls back to the global
  # one, so the clone pushes happily as the *other* agent and "revoke one"
  # becomes a fiction. Comparison runs in the guest; only a verdict leaves.
  which="$(g "tok() { sed -n 's|.*x-access-token:\\([^@]*\\)@github.com.*|\\1|p' \"\$1\" 2>/dev/null | head -1; }
    o=\$(printf 'protocol=https\nhost=github.com\n\n' | git -C ~/$CLONE credential fill 2>/dev/null | sed -n 's/^password=//p' | head -1)
    m=\$(tok ~/$CRED); h=\$(tok ~/.config/git/skill-share-credentials)
    if [ -n \"\$m\" ] && [ \"\$m\" = \"\$h\" ]; then echo same
    elif [ -z \"\$o\" ]; then echo none
    elif [ -n \"\$m\" ] && [ \"\$o\" = \"\$m\" ]; then echo own
    elif [ -n \"\$h\" ] && [ \"\$o\" = \"\$h\" ]; then echo hermes
    else echo other; fi" | tr -d '\r' | tail -1)"
  case "$which" in
    own)    pass "the clone sends its own token, not the Hermes agent's" "either can be revoked alone" ;;
    same)   bad  "the clone sends its own token, not the Hermes agent's" \
                 "both credential files hold the same token, so there is nothing to revoke separately. fingerprints (sha256, first 12): $(g "for f in ~/$CRED ~/.config/git/skill-share-credentials; do printf '%s lines=%s %s\n' \"\$(basename \$f)\" \"\$(grep -c github.com \$f 2>/dev/null)\" \"\$(sed -n 's|.*x-access-token:\\([^@]*\\)@github.com.*|\\1|p' \$f 2>/dev/null | head -1 | tr -d '\n' | sha256sum | cut -c1-12)\"; done" | tr -d '\r' | tr '\n' ' ')" ;;
    other)  bad  "the clone sends its own token, not the Hermes agent's" \
                 "git offered a token that is in neither credential file" ;;
    hermes) bad  "the clone sends its own token, not the Hermes agent's" \
                 "git falls back to the global helper, so revoking either token breaks both. helpers git would run, in order: $(g "git -C ~/$CLONE config --get-all --show-origin credential.helper; git -C ~/$CLONE config --get-all --show-origin credential.https://github.com.helper" | tr -d '\r' | tr '\n' ' ' | cut -c1-240)" ;;
    *)      bad  "the clone sends its own token, not the Hermes agent's" "git offered no credential for github.com; cred file: $(g "ls -l ~/$CRED >/dev/null 2>&1 && echo present || echo missing" | tr -d '\r')" ;;
  esac

  # One clone serves every OpenClaw agent, so its stored identity is shared
  # state. An agent that runs `git config user.name LuoJi` to sign its own
  # work silently signs the next agent's work too. The right move for the
  # agent is `git -c user.name=... commit`, which touches nobody else.
  who="$(g "git -C ~/$CLONE config --local --get user.name" | tr -d '\r')"
  case "$who" in
    OpenClaw) pass "the shared clone's stored identity is still the neutral default" ;;
    '')       bad  "the shared clone's stored identity is still the neutral default" "unset: commits will take the global or built-in identity" ;;
    *)        bad  "the shared clone's stored identity is still the neutral default" \
                   "it is now '$who' -- one agent pinned the shared clone to itself, so every other agent's commits are signed '$who' too. Agents should commit with: git -c user.name=<agent> -c user.email=<agent>@agents.invalid commit" ;;
  esac

  mode="$(g "stat -c %a ~/$CRED" | tr -d '\r')"
  [ "$mode" = 600 ] && pass "credential file is mode 600" || bad "credential file is mode 600" "mode: $mode"

  # Behaviour, not configuration: does OpenClaw actually list a shared skill?
  sk="$(g 'openclaw skills list 2>&1')"
  if printf '%s' "$sk" | grep -q 'skill-share'; then
    pass "OpenClaw lists a skill from the shared repo"
  else
    # Say what it did list and what is on disk. extraDirs is silent about a
    # path that does not exist, so a bare "not found" sends the next reader
    # into the VM by hand, which this repo forbids.
    bad "OpenClaw lists a skill from the shared repo" \
        "extraDirs=$(g 'openclaw config get skills.load.extraDirs 2>&1' | tr -d '\r' | tr '\n' ' ' | cut -c1-80) | on disk: $(g "ls ~/$CLONE/skills/*/*/SKILL.md 2>&1 | head -2" | tr -d '\r' | tr '\n' ' ' | cut -c1-90) | it said: $(printf '%s' "$sk" | tr -d '\r' | tr '\n' ' ' | cut -c1-200)"
  fi

  [ "$(g 'systemctl --user is-active openclaw-gateway.service' | tr -d '\r')" = active ] \
    && pass "openclaw-gateway.service active" || bad "openclaw-gateway.service active"

  # An add-on that touches OpenClaw must run the full doctor, and be judged on
  # parsed output: a bare `openclaw doctor` selects 39 of 69 checks, and it
  # exits 0 even when ok:false. Exclusion list copied from verify/verify.sh.
  # Copied from verify/verify.sh, which filters on checkId, not on message
  # text. My first version used the Hermes add-on's message-text list and
  # failed on bundled skills whose binaries are absent (1password, blucli,
  # ...) -- deliberately ignored there, and none of them wanted here.
  OC_DOCTOR_OK='core/doctor/skills-readiness'
  doc="$(g 'openclaw doctor --lint --all --deep --json 2>/dev/null')"
  if [ -z "$(printf '%s' "$doc" | tr -d '[:space:]')" ]; then
    bad "openclaw doctor reports nothing actionable" "could not run openclaw doctor"
  else
    left="$(printf '%s' "$doc" | python3 -c "
import json,sys,re
try: d=json.load(sys.stdin)
except Exception: print('PARSE_FAIL'); raise SystemExit
ok=re.compile(r'''$OC_DOCTOR_OK''')
bad=[f for f in d.get('findings',[]) if not ok.search(f.get('checkId',''))]
print('CHECKS=%s' % d.get('checksRun',0))
for f in bad[:3]: print('%s: %s' % (f.get('checkId'), f.get('message','')[:90]))
" 2>/dev/null)"
    n_checks="$(printf '%s' "$left" | sed -n 's/^CHECKS=//p')"
    rest="$(printf '%s\n' "$left" | grep -v '^CHECKS=' | head -3)"
    if [ "$left" = PARSE_FAIL ] || [ -z "$left" ]; then
      bad "openclaw doctor reports nothing actionable" "could not parse its JSON"
    elif [ "${n_checks:-0}" -lt 60 ]; then
      bad "openclaw doctor reports nothing actionable" "only ${n_checks:-0} checks ran; --lint --all should be ~69"
    elif [ -n "$rest" ]; then
      bad "openclaw doctor reports nothing actionable" "$(printf '%s' "$rest" | tr '\n' ' ' | cut -c1-200)"
    else
      pass "openclaw doctor reports nothing actionable" "$n_checks checks, skills-readiness ignored as in verify.sh"
    fi
  fi

  printf '\n%s%d passed, %d failed%s\n' "$B" "$PASS" "$FAIL" "$Z"
  printf 'Not automated: ask an OpenClaw agent to use a shared skill, and watch it.\n'
  [ "$FAIL" -eq 0 ]
}

cmd_remove() {
  step "Remove"
  g "openclaw config set skills.load.extraDirs '[]'" >/dev/null || fail "could not clear skills.load.extraDirs"
  g "rm -f ~/$CRED" >/dev/null
  g 'systemctl --user restart openclaw-gateway.service' >/dev/null
  ok "OpenClaw no longer loads ~/$CLONE/skills; credential removed. ~/$CLONE is kept: delete it once nothing in it is unpushed."
}

case "${1:-}" in
  install) cmd_install ;;
  verify)  cmd_verify ;;
  remove)  cmd_remove ;;
  *) sed -n '2,28p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
