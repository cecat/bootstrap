#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Evidence for the Discord add-on.
#
#   ./scripts/addon-discord.sh verify [instance] [--probe] [--base]
#
# Same contract as verify/verify.sh: assert the limits hold, not just that
# the happy path works. Pi's summary is a claim; this is the measurement.
#
#   --probe  also ask each gateway for a LIVE connection check. Config
#            that validates proves nothing about a bot being connected,
#            and a bot that is in the server but deaf looks identical to
#            one that is working until somebody types into the room.
#   --base   also re-run the base verify/verify.sh and require it clean.
#
# What this suite deliberately does NOT do: post a message. The one test
# that matters -- an agent hearing another agent and doing the work once --
# is left to a human, because an automated version of it that passes
# teaches everyone to stop looking. See AGENTS.md.
#
# NO TOKEN IS EVER PRINTED, and neither is a Discord server, channel, user
# or application ID: this output gets pasted into chats and issues, and the
# repo deliberately commits none of them. IDs are compared inside the
# guest or reported as "matches" / "differs".
# ---------------------------------------------------------------------------
set -uo pipefail

ADDON="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$ADDON/../.." && pwd)"
cd "$REPO"

DO_PROBE=0; DO_BASE=0; VM=""
for a in "$@"; do
  case "$a" in
    --probe) DO_PROBE=1 ;;
    --base)  DO_BASE=1 ;;
    --all)   DO_PROBE=1; DO_BASE=1 ;;
    -h|--help) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "unknown option: $a (try --help)" >&2; exit 2 ;;
    *)  VM="$a" ;;
  esac
done

PASS=0; FAIL=0; SKIP=0
if [ -t 1 ]; then R=$'\033[31m'; G=$'\033[32m'; Y=$'\033[33m'; B=$'\033[1m'; Z=$'\033[0m'
else R=''; G=''; Y=''; B=''; Z=''; fi

section() { printf '\n%s== %s ==%s\n' "$B" "$1" "$Z"; }
pass() { PASS=$((PASS+1)); printf '  %sPASS%s  %s\n' "$G" "$Z" "$1"; [ $# -gt 1 ] && printf '        %s\n' "$2"; return 0; }
fail() { FAIL=$((FAIL+1)); printf '  %sFAIL%s  %s\n' "$R" "$Z" "$1"; [ $# -gt 1 ] && printf '        %s\n' "$2"; return 0; }
skip() { SKIP=$((SKIP+1)); printf '  %sSKIP%s  %s\n' "$Y" "$Z" "$1"; [ $# -gt 1 ] && printf '        %s\n' "$2"; return 0; }

# shellcheck source=scripts/lib-vm.sh
. "$REPO/scripts/lib-vm.sh"
VM="${VM:-$(vm_instance)}"   # a positional arg wins; else AGENTS_VM, config/instance, agents
g() { limactl shell "$VM" -- bash -lc "export XDG_RUNTIME_DIR=/run/user/\$(id -u); $1" 2>&1; }

# Read one config value as text, where ABSENT and `false` must not look
# the same. jq's `//` is the alternative operator, not a null-coalesce:
# `false // "unset"` is "unset", because false is one of the two values
# jq treats as empty. Every boolean this suite reads can legitimately be
# false -- `requireMention: false` IS the ambient setting -- so `//` made
# the one correct value report as missing, and the suite failed a build
# that was right. Ask whether the key is null instead.
ocv() { g "jq -r '($1) | if . == null then \"unset\" else tostring end' $OCJ" | tr -d '\r'; }

[ "$(limactl list --format '{{.Status}}' "$VM" 2>/dev/null | head -1 || true)" = "Running" ] || {
  echo "instance '$VM' is not running." >&2; exit 1; }

ENVFILE="config/discord.env"
[ -f "$ENVFILE" ] || { echo "$ENVFILE not found -- the add-on is not configured." >&2; exit 1; }
envval() {
  # Must match install.sh's reader exactly, and both must read a value the
  # way systemd's EnvironmentFile= does -- verbatim, with no inline-comment
  # stripping. A reader that is more forgiving than the consumer turns this
  # suite into a liar: on 2026-12-29 both readers stripped a trailing
  # "# agent-name", every check passed, and all four Discord bots sat dead
  # on close code 4004 because systemd had handed the gateway the comment
  # along with the token. install.sh's validate_config now refuses one.
  awk -v k="$1" -v sq="'" '
    index($0, k "=") == 1 {
      v = substr($0, length(k) + 2)
      gsub(/^[ \t]+/, "", v)
      c = substr(v, 1, 1)
      if (c == "\"" || c == sq) {
        rest = substr(v, 2); q = index(rest, c)
        v = (q > 0) ? substr(rest, 1, q - 1) : rest
      }
      gsub(/^[ \t]+|[ \t\r]+$/, "", v)
      print v; exit
    }' "$ENVFILE" 2>/dev/null
}

GUILD="$(envval DISCORD_SERVER_ID)"
LOBBY="$(envval DISCORD_CHANNEL_LOBBY_ID)"
HANDOFFS="$(envval DISCORD_CHANNEL_HANDOFFS_ID)"
LOG="$(envval DISCORD_CHANNEL_LOG_ID)"
EXTRA="$(envval DISCORD_EXTRA_CHANNELS)"
OCJ='$HOME/.openclaw/openclaw.json'

# Which agent ids have a bot, in slot order. Resolved once; every later
# check loops over this rather than re-deriving it.
AGENT_NAMES="$(g 'set -a; . "$HOME/.config/agent-sandbox/agents.env" 2>/dev/null; set +a;
  for v in "${OPENCLAW_AGENT_NAME:-}" "${OPENCLAW_AGENT_2_NAME:-}" "${OPENCLAW_AGENT_3_NAME:-}" "${OPENCLAW_AGENT_4_NAME:-}"; do printf "%s\n" "$v"; done' | tr -d '\r')"
# id<TAB>display-name. agents.env holds the DISPLAY name, which keeps the
# owner's capitalisation; the agent id is fixed at onboard and is lower
# case. On production that is "LuoJi" against an id of "luoji". Match on
# either, case-insensitively, and use the id everywhere after -- every
# jq path below is keyed on the id.
OC_IDMAP="$(g 'jq -r "(.agents.entries // {}) | to_entries[] | [.key, (.value.name // .key)] | @tsv" ~/.openclaw/openclaw.json 2>/dev/null' | tr -d '\r')"
OC_SLOTS=""   # "slotPrefix:agentId" per OpenClaw agent that has a bot
slot=1
for s in OPENCLAW_DISCORD OPENCLAW_AGENT_2_DISCORD OPENCLAW_AGENT_3_DISCORD OPENCLAW_AGENT_4_DISCORD; do
  if [ -n "$(envval "${s}_BOT_TOKEN")" ]; then
    nm="$(printf '%s\n' "$AGENT_NAMES" | sed -n "${slot}p")"
    if [ -n "$nm" ]; then
      aid="$(printf '%s\n' "$OC_IDMAP" | awk -F'\t' -v want="$(printf '%s' "$nm" | tr 'A-Z' 'a-z')" '
        (tolower($1) == want || tolower($2) == want) { print $1; exit }')"
      OC_SLOTS="$OC_SLOTS $s:${aid:-$nm}"
    fi
  fi
  slot=$((slot+1))
done
HERMES_BOT="$([ -n "$(envval HERMES_DISCORD_BOT_TOKEN)" ] && echo yes || echo no)"

# ---------------------------------------------------------------------------
section "Secrets stay where they belong"

mode="$(stat -c '%a' "$ENVFILE" 2>/dev/null || stat -f '%Lp' "$ENVFILE" 2>/dev/null)"
[ "$mode" = "600" ] && pass "$ENVFILE is 0600" || fail "$ENVFILE is 0600" "mode $mode"

git check-ignore -q "$ENVFILE" \
  && pass "$ENVFILE is invisible to git" \
  || fail "$ENVFILE is invisible to git" "it would be committed -- fix .gitignore"

# Not "is the env file ignored" but "is any Discord credential or ID in a
# tracked file". The repo is meant to be cloned, and DESIGN-REVIEW.md
# promises it carries no IDs at all.
leak="$(git grep -lIE '(MT[A-Za-z0-9_-]{22,}\.[A-Za-z0-9_-]{6}\.[A-Za-z0-9_-]{25,})' -- . 2>/dev/null)"
[ -z "$leak" ] && pass "no Discord bot token in a tracked file" \
                || fail "no Discord bot token in a tracked file" "in: $leak"
if [ -n "$GUILD" ]; then
  leak="$(git grep -lF "$GUILD" -- . 2>/dev/null)"
  [ -z "$leak" ] && pass "no Discord server ID in a tracked file" \
                  || fail "no Discord server ID in a tracked file" "in: $leak"
fi

# One plaintext copy per side, and no third. The base suite makes the same
# assertion for Telegram-shaped tokens and would not see a Discord one:
# the shapes are different, and a check that only knows the last offender
# keeps finding the last offender.
dup="$(g 'grep -rlE "MT[A-Za-z0-9_-]{22,}\.[A-Za-z0-9_-]{6}\.[A-Za-z0-9_-]{25,}" \
    $HOME/.config/agent-sandbox/ $HOME/.openclaw/ $HOME/.hermes/ 2>/dev/null \
  | grep -v "/agent-sandbox/discord.env$" \
  | grep -v "/\.hermes/\.env$" \
  | grep -v "/hermes-agent/tests/" \
  | grep -v "/\.hermes/cache/scratch/hermes-snap-" \
  | while read -r f; do [ -f "$f" ] && file -b "$f" | grep -qi text && printf "%s " "$f"; done')"
[ -z "$(printf '%s' "$dup" | tr -d '[:space:]')" ] \
  && pass "Discord tokens live in one file per gateway" \
          "nothing beside discord.env and .hermes/.env carries one" \
  || fail "Discord tokens live in one file per gateway" \
          "also in: $dup -- give the service the variable NAME, not a second copy of the value"

m="$(g 'stat -c %a "$HOME/.config/agent-sandbox/discord.env" 2>/dev/null')"
[ "$m" = "600" ] && pass "discord.env in the VM is 0600" || fail "discord.env in the VM is 0600" "mode ${m:-missing}"

# ---------------------------------------------------------------------------
# Everything from here to the Telegram section describes the OpenClaw side.
# A STAGED rollout (PLAN.md section 8: Gandalf alone, then one canary, then
# the rest) has no OpenClaw Discord account at all in its first stage, and
# every check below would then fail for the one reason that is not a fault.
# A suite that cries wolf through an entire stage is worse than no suite:
# the next real failure gets read as more of the same.
if [ -z "$OC_SLOTS" ]; then
  skip "OpenClaw Discord checks" \
       "no OpenClaw agent has a Discord bot in $ENVFILE yet -- expected during a staged rollout, wrong at the end of one"
else

# ---------------------------------------------------------------------------
section "OpenClaw: the channel"

[ "$(ocv '.channels.discord.enabled')" = "true" ] \
  && pass "channels.discord is enabled" \
  || fail "channels.discord is enabled" "absent or false"

# The one setting whose absence produces a silent, total failure. The
# vendor: "The WebSocket ignores proxy environment variables; set this key
# explicitly." Everything else in the VM reaches the net through squid
# because the environment says so, which is exactly why this is easy to
# leave out and hard to diagnose.
p="$(g "jq -r '.channels.discord.proxy // empty' $OCJ" | tr -d '\r')"
case "$p" in
  http://127.0.0.1:3128|http://localhost:3128) pass "channels.discord.proxy points at squid" "$p" ;;
  '') fail "channels.discord.proxy points at squid" "unset -- the Discord WebSocket ignores http_proxy, so the gateway cannot reach Discord at all" ;;
  *)  fail "channels.discord.proxy points at squid" "set to $p" ;;
esac

[ "$(ocv '.channels.discord.intents.messageContent')" = "true" ] \
  && pass "message content intent is on in config" \
  || fail "message content intent is on in config" "without it ambient channels see empty messages and look healthy"

d="$(ocv '.channels.discord.dmPolicy')"
case "$d" in
  disabled|allowlist) pass "Discord DMs are not open" "dmPolicy=$d" ;;
  *) fail "Discord DMs are not open" "dmPolicy=$d -- a DM reaches an agent without passing any channel allowlist" ;;
esac

# true, not "mentions": ambient #lobby needs an agent to hear a peer that
# did not mention it, and Discord has no per-channel allowBots.
a="$(ocv '.channels.discord.allowBots')"
[ "$a" = "true" ] && pass "agents may hear other bots" "allowBots=true" \
                  || fail "agents may hear other bots" "allowBots=$a -- peers cannot reach each other ambiently"

lp="$(g "jq -r '[.channels.discord.botLoopProtection.maxEventsPerWindow, .channels.discord.botLoopProtection.windowSeconds] | @tsv' $OCJ" | tr -d '\r')"
case "$lp" in
  *[0-9]*$'\t'*[0-9]*) pass "the bot loop guard is tuned, not left at the default" "$lp (events/window, seconds)" ;;
  *) fail "the bot loop guard is tuned, not left at the default" "unset -- the vendor default guards by rate over 60s and does not catch a slow two-agent loop" ;;
esac

# ---------------------------------------------------------------------------
section "OpenClaw: one bot per agent, bound to the right agent"

for e in $OC_SLOTS; do
  pfx="${e%%:*}"; aid="${e##*:}"
  acct="$(g "jq -r '(.channels.discord.accounts // {}) | to_entries[] | select(.key == \"$aid\") | .key' $OCJ" | tr -d '\r')"
  if [ "$acct" != "$aid" ]; then
    fail "$aid has a Discord account" "no channels.discord.accounts.$aid"
    continue
  fi
  pass "$aid has a Discord account"

  # plaintext=0: a SecretRef object, never a string.
  t="$(g "jq -r '(.channels.discord.accounts.\"$aid\".token | type) + \":\" + ((.channels.discord.accounts.\"$aid\".token.source) // \"-\")' $OCJ" | tr -d '\r')"
  [ "$t" = "object:env" ] \
    && pass "$aid's token is a SecretRef, not a value" \
    || fail "$aid's token is a SecretRef, not a value" "token is $t"

  # unresolved=0: the variable it names has to exist where the gateway
  # reads it. A ref to a variable nobody sets fails at connect time with
  # an error that reads like a bad token.
  ref="$(g "jq -r '.channels.discord.accounts.\"$aid\".token.id // empty' $OCJ" | tr -d '\r')"
  if [ -n "$ref" ]; then
    g "grep -q '^$ref=' \$HOME/.config/agent-sandbox/discord.env" >/dev/null 2>&1 \
      && pass "$aid's token variable is set in the VM's env file" \
      || fail "$aid's token variable is set in the VM's env file" "config names a variable the gateway cannot resolve"
  fi

  # Right bot, right agent. Compared, never printed: an application ID is
  # not secret but this repo commits none of them.
  want="$(envval "${pfx}_APP_ID")"
  got="$(g "jq -r '.channels.discord.accounts.\"$aid\".applicationId // empty' $OCJ" | tr -d '\r')"
  if [ -n "$want" ] && [ "$want" = "$got" ]; then
    pass "$aid carries the application ID config/discord.env gives it"
  else
    fail "$aid carries the application ID config/discord.env gives it" \
         "differs -- the right answer would arrive from the wrong bot"
  fi

  # The binding, explicitly on accountId. Without one, every account feeds
  # the default agent and four bots look like one.
  b="$(g "jq -r '[(.bindings // [])[] | select(.match.channel == \"discord\" and .match.accountId == \"$aid\") | .agentId] | join(\",\")' $OCJ" | tr -d '\r')"
  [ "$b" = "$aid" ] \
    && pass "discord/$aid is bound to agent $aid" \
    || fail "discord/$aid is bound to agent $aid" "binding resolves to '${b:-nothing}'"
done

wild="$(g "jq -r '[(.bindings // [])[] | select(.match.channel == \"discord\" and (.match.accountId == null or .match.accountId == \"*\"))] | length' $OCJ" | tr -dc '0-9')"
[ "${wild:-0}" = "0" ] \
  && pass "no wildcard Discord binding" \
  || fail "no wildcard Discord binding" "$wild binding(s) match every account -- one agent answers for all of them"

# ---------------------------------------------------------------------------
section "OpenClaw: who may speak, and where"

if [ -n "$GUILD" ]; then
  u="$(g "jq -r '(.channels.discord.guilds.\"$GUILD\".users // []) | length' $OCJ" | tr -dc '0-9')"
  [ "${u:-0}" -gt 0 ] \
    && pass "the guild has a sender allowlist" "$u entries" \
    || fail "the guild has a sender allowlist" "empty or missing -- a live agent has a shell and no permission prompts; silence is not a control"

  # A bot IS a sender. A human-only allowlist denies every agent-to-agent
  # message while the rest of the config looks exactly right -- the single
  # error that defeated the first version of this design.
  missing=0
  for k in HERMES_DISCORD_APP_ID OPENCLAW_DISCORD_APP_ID OPENCLAW_AGENT_2_DISCORD_APP_ID \
           OPENCLAW_AGENT_3_DISCORD_APP_ID OPENCLAW_AGENT_4_DISCORD_APP_ID; do
    v="$(envval "$k")"; [ -n "$v" ] || continue
    g "jq -e --arg v '$v' '((.channels.discord.guilds.\"$GUILD\".users // []) | index(\$v)) != null' $OCJ" >/dev/null 2>&1 \
      || missing=$((missing+1))
  done
  [ "$missing" -eq 0 ] \
    && pass "every bot's own ID is in the sender allowlist" "agents can hear each other" \
    || fail "every bot's own ID is in the sender allowlist" "$missing bot(s) missing -- a bot is a sender, so those agents are deaf to their peers"

  # Bots that are not agents of this build, if any were named. Silence
  # from one of these looks exactly like it choosing not to speak, so an
  # ID that never made it into the allowlist can go unnoticed for a long
  # time -- which is the whole reason this is asserted rather than assumed.
  extra="$(envval DISCORD_EXTRA_BOT_IDS)"
  if [ -n "$extra" ]; then
    missing=0; n=0
    for v in $(printf '%s' "$extra" | tr ',' ' '); do
      n=$((n+1))
      g "jq -e --arg v '$v' '((.channels.discord.guilds.\"$GUILD\".users // []) | index(\$v)) != null' $OCJ" >/dev/null 2>&1 \
        || missing=$((missing+1))
    done
    [ "$missing" -eq 0 ] \
      && pass "non-agent bots named in DISCORD_EXTRA_BOT_IDS are allowed" "$n listed" \
      || fail "non-agent bots named in DISCORD_EXTRA_BOT_IDS are allowed" "$missing of $n missing -- those bots are inaudible to every agent"
  fi

  for pair in "lobby:$LOBBY" "handoffs:$HANDOFFS"; do
    nm="${pair%%:*}"; cid="${pair##*:}"
    [ -n "$cid" ] || continue
    g "jq -e '(.channels.discord.guilds.\"$GUILD\".channels // {}) | has(\"$cid\")' $OCJ" >/dev/null 2>&1 \
      && pass "#$nm is in the channel map" \
      || fail "#$nm is in the channel map" "a guild channel map is an allowlist, so #$nm is denied"
  done

  # The negative, which is the whole point of #log: results are posted
  # there and nothing reacts, so a log line cannot start a cascade.
  if [ -n "$LOG" ]; then
    g "jq -e '(.channels.discord.guilds.\"$GUILD\".channels // {}) | has(\"$LOG\")' $OCJ" >/dev/null 2>&1 \
      && fail "#log is NOT listened to" "it has a channel entry -- five agents will each take a turn on every log line" \
      || pass "#log is NOT listened to"
  fi

  star="$(g "jq -r '(.channels.discord.guilds.\"$GUILD\".channels // {}) | has(\"*\")' $OCJ" | tr -d '\r')"
  [ "$star" = "false" ] \
    && pass "no wildcard channel entry" \
    || fail "no wildcard channel entry" "\"*\" readmits #log and any channel added later"

  rm_lobby="$(ocv ".channels.discord.guilds.\"$GUILD\".channels.\"$LOBBY\".requireMention")"
  [ "$rm_lobby" = "false" ] \
    && pass "#lobby is ambient" "requireMention=false" \
    || fail "#lobby is ambient" "requireMention=$rm_lobby -- with mention gating on, unmentioned messages never become room events and nothing reports an error"

  rm_h="$(ocv ".channels.discord.guilds.\"$GUILD\".channels.\"$HANDOFFS\".requireMention")"
  io_h="$(ocv ".channels.discord.guilds.\"$GUILD\".channels.\"$HANDOFFS\".ignoreOtherMentions")"
  [ "$rm_h" = "true" ] && [ "$io_h" = "true" ] \
    && pass "#handoffs is mention-directed" "requireMention and ignoreOtherMentions both true" \
    || fail "#handoffs is mention-directed" "requireMention=$rm_h ignoreOtherMentions=$io_h -- four agents will pile onto a request meant for one"
else
  skip "guild policy checks" "DISCORD_SERVER_ID is not set in $ENVFILE"
fi

# ---------------------------------------------------------------------------
section "OpenClaw: ambient listening actually works"

vr="$(ocv '.messages.groupChat.visibleReplies')"
[ "$vr" = "message_tool" ] \
  && pass "group replies go through the message tool" \
  || fail "group replies go through the message tool" "visibleReplies=$vr"

for e in $OC_SLOTS; do
  aid="${e##*:}"
  ui="$(ocv ".agents.entries.\"$aid\".groupChat.unmentionedInbound")"
  [ "$ui" = "room_event" ] \
    && pass "$aid treats unmentioned chatter as quiet context" \
    || fail "$aid treats unmentioned chatter as quiet context" "unmentionedInbound=$ui"
done

# Why this check exists (2026-12-27): Discord never resolves a typed
# "@name" into a mention, and its picker offers a same-named decoy role
# that silently goes nowhere. mentionPatterns is the only route that lets
# a human address an agent by typing. If it reverts, the room goes back to
# picker-only -- and that failure is invisible, which is how it cost a day.
# See LIMITATIONS.md.
# Ask whether the pattern MATCHES the name, not whether it contains it.
# The earlier version asked `test("<id>")` against the pattern string,
# which is a check on appearance: on 2026-12-29 every agent was configured
# with a double-escaped "\\bluoji\\b" -- a literal backslash followed by
# "b", which can never fire -- and all four passed. Matching a sentence is
# a proxy (OpenClaw evaluates these in JS, grep in ERE), but it is a proxy
# for the behaviour, and it catches the escaping class of defect outright.
for e in $OC_SLOTS; do
  aid="${e##*:}"
  pats="$(g "jq -r '(.agents.entries.\"$aid\".groupChat.mentionPatterns // [])[]' $OCJ" | tr -d '\r')"
  if [ -z "$pats" ]; then
    fail "$aid wakes on its typed name" "mentionPatterns unset -- picker-only, see LIMITATIONS.md"
    continue
  fi
  nmatch=0 ntotal=0
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    ntotal=$((ntotal + 1))
    printf '%s\n' "please ask $aid to take this" | grep -qE -- "$p" 2>/dev/null \
      && nmatch=$((nmatch + 1))
  done <<PATS
$pats
PATS
  if [ "$nmatch" -gt 0 ]; then
    pass "$aid wakes on its typed name" "$nmatch of $ntotal pattern(s) match a sentence naming '$aid'"
  else
    fail "$aid wakes on its typed name" \
      "$ntotal pattern(s), none match a sentence naming '$aid' -- a double-escaped \\\\b is a literal backslash, not a word boundary (2026-12-29)"
  fi
done

# An ambient agent on a profile without the message tool listens to
# everything and can never speak. Nothing fails; the room is just quiet.
gp="$(ocv '.tools.profile')"
for e in $OC_SLOTS; do
  aid="${e##*:}"
  ap="$(g "jq -r '.agents.entries.\"$aid\".tools.profile // empty' $OCJ" | tr -d '\r')"
  extra="$(g "jq -r '[(.agents.entries.\"$aid\".tools.alsoAllow // [])[] | select(. == \"message\")] | length' $OCJ" | tr -dc '0-9')"
  eff="${ap:-$gp}"
  case "$eff" in
    full|messaging) pass "$aid can call the message tool" "tool profile $eff" ;;
    *) [ "${extra:-0}" -gt 0 ] \
         && pass "$aid can call the message tool" "profile $eff plus alsoAllow" \
         || fail "$aid can call the message tool" "profile $eff omits it -- the agent listens and can never speak" ;;
  esac
done


fi

# ---------------------------------------------------------------------------
section "Telegram is still there"

tb="$(g "jq -r '[(.bindings // [])[] | select(.match.channel == \"telegram\")] | length' $OCJ" | tr -dc '0-9')"
[ "${tb:-0}" -gt 0 ] \
  && pass "the Telegram bindings survived" "$tb" \
  || fail "the Telegram bindings survived" "none left -- Discord config was written over them instead of merged in"

ta="$(g "jq -r '(.channels.telegram.accounts // {}) | length' $OCJ" | tr -dc '0-9')"
tf="$(g "jq -r '(.channels.telegram.allowFrom // []) | length' $OCJ" | tr -dc '0-9')"
{ [ "${ta:-0}" -gt 0 ] && [ "${tf:-0}" -gt 0 ]; } \
  && pass "Telegram still has accounts and an allowlist" "$ta account(s), $tf allowed sender(s)" \
  || fail "Telegram still has accounts and an allowlist" "$ta account(s), $tf allowed sender(s)"

for u in openclaw-gateway hermes-gateway; do
  s="$(g "systemctl --user is-active $u.service" | tr -d '\r')"
  [ "$s" = "active" ] && pass "$u is running" || fail "$u is running" "$s"
done

# The known trap: a group-writable drop-in directory makes OpenClaw's
# updater refuse to run (SERVICE_DEFINITION_UNKNOWN: [unsafe-permissions]).
# The base build has shipped exactly that, and this add-on adds a drop-in.
dm="$(g 'd=$HOME/.config/systemd/user/openclaw-gateway.service.d; [ -d "$d" ] && stat -c %a "$d" || echo none')"
case "$dm" in
  none) skip "the gateway drop-in directory is not group-writable" "no drop-in directory" ;;
  *[2367]) fail "the gateway drop-in directory is not group-writable" "mode $dm -- OpenClaw's updater refuses to run against it" ;;
  *) pass "the gateway drop-in directory is not group-writable" "mode $dm" ;;
esac

# ---------------------------------------------------------------------------
section "Hermes"

if [ "$HERMES_BOT" = "yes" ]; then
  g 'grep -q "^DISCORD_BOT_TOKEN=." $HOME/.hermes/.env' >/dev/null 2>&1 \
    && pass "Hermes has a Discord token" \
    || fail "Hermes has a Discord token" "no DISCORD_BOT_TOKEN in ~/.hermes/.env"

  hv() { g "set -a; . \$HOME/.hermes/.env 2>/dev/null; set +a; printf '%s' \"\${$1:-}\"" | tr -d '\r'; }

  au="$(hv DISCORD_ALLOWED_USERS)"
  [ -n "$au" ] && pass "Hermes has a Discord sender allowlist" \
               || fail "Hermes has a Discord sender allowlist" "DISCORD_ALLOWED_USERS is empty -- anyone in the server could address it"

  ab="$(hv DISCORD_ALLOW_BOTS)"
  case "$ab" in
    mentions|all) pass "Hermes admits peer agents" "DISCORD_ALLOW_BOTS=$ab" ;;
    *) fail "Hermes admits peer agents" "DISCORD_ALLOW_BOTS=${ab:-unset} -- the default is 'none', which blocks every peer" ;;
  esac

  ac="$(hv DISCORD_ALLOWED_CHANNELS)"
  if [ -z "$ac" ]; then
    fail "Hermes answers only in the two channels it should" "DISCORD_ALLOWED_CHANNELS is unset -- #log is in scope"
  elif [ -n "$LOG" ] && case ",$ac," in *",$LOG,"*) true ;; *) false ;; esac; then
    fail "Hermes answers only in the two channels it should" "#log is in DISCORD_ALLOWED_CHANNELS"
  else
    pass "Hermes answers only in the two channels it should" "#log excluded"
  fi

  # Read config.yaml, NOT the .env. The adapter's config hook copies
  # config.yaml's value -- '' by default -- into its settings, and the
  # reader checks settings before the environment, so config.yaml wins
  # even when empty. Pi found this on production on 2026-12-27: the
  # spec set only the env var, which would have left #lobby silently
  # non-ambient, and the earlier version of THIS check read the env and
  # would have passed anyway. A green check over a dead setting is the
  # worst outcome available.
  fry="$(g 'hermes config get discord.free_response_channels 2>/dev/null | tr -d "\r" | tail -1')"
  fre="$(hv DISCORD_FREE_RESPONSE_CHANNELS)"
  if [ -n "$LOBBY" ] && case ",$fry," in *",$LOBBY,"*) true ;; *) false ;; esac; then
    pass "Hermes is ambient in #lobby" "discord.free_response_channels in config.yaml"
  elif [ -n "$LOBBY" ] && case ",$fre," in *",$LOBBY,"*) true ;; *) false ;; esac; then
    fail "Hermes is ambient in #lobby" "#lobby is in the .env but NOT in config.yaml's discord.free_response_channels, which is the value the adapter actually reads -- the room will be mention-gated while the env says otherwise"
  else
    fail "Hermes is ambient in #lobby" "#lobby is in neither config.yaml nor the .env -- it will answer only when mentioned"
  fi

  # auto_thread defaults to TRUE and opens a thread per mention. In a
  # six-bot lobby that is unusable, and it is the default, so leaving it
  # alone is the failure.
  nt="$(hv DISCORD_NO_THREAD_CHANNELS)"
  if [ -n "$LOBBY" ] && case ",$nt," in *",$LOBBY,"*) true ;; *) false ;; esac; then
    pass "Hermes does not auto-thread #lobby"
  else
    at="$(g 'hermes config get discord.auto_thread 2>/dev/null | tr -d "\r" | tail -1')"
    [ "$at" = "false" ] \
      && pass "Hermes does not auto-thread #lobby" "auto_thread is off globally" \
      || fail "Hermes does not auto-thread #lobby" "auto_thread=$at and #lobby is not in DISCORD_NO_THREAD_CHANNELS -- every mention opens a thread"
  fi

  # Not a configuration error either way -- a number the operator has to
  # know. A long agent-to-agent exchange stops dead at max_hops and looks
  # exactly like an agent losing interest, so the value is reported rather
  # than assumed. Only a disabled guard is a failure.
  lg="$(g 'hermes config get gateway.bot_loop_guard.enabled 2>/dev/null | tr -d "\r" | tail -1')"
  mh="$(g 'hermes config get gateway.bot_loop_guard.max_hops 2>/dev/null | tr -d "\r" | tail -1')"
  rr="$(g 'hermes config get gateway.bot_loop_guard.bot_replies_expect_reply 2>/dev/null | tr -d "\r" | tail -1')"
  [ "$lg" = "false" ] \
    && fail "Hermes' bot-to-bot guard is on" "disabled -- two agents can keep each other busy indefinitely" \
    || pass "Hermes' bot-to-bot guard is on" "max_hops=$mh, bot_replies_expect_reply=$rr: a peer exchange stops after $mh bot messages following the owner's last message"

  tp="$(g 'hermes config get discord.thread_require_mention 2>/dev/null | tr -d "\r" | tail -1')"
  [ "$tp" = "true" ] \
    && pass "Hermes requires a mention inside threads" "this is a multi-bot server" \
    || skip "Hermes requires a mention inside threads" "thread_require_mention=$tp -- in a shared task thread it will answer messages meant for another agent"
else
  skip "Hermes Discord checks" "no Hermes bot in $ENVFILE"
fi

# ---------------------------------------------------------------------------
# Every channel the owner listed must have reached BOTH gateways. This is
# the one check that makes the add-on's defining failure loud: a guild
# channel map is an allowlist, so a room that was created but never
# configured is denied, not defaulted -- the agents sit in it and never
# answer, and nothing is logged anywhere the owner looks.
if [ -n "$EXTRA" ]; then
  section "Extra channels reached both gateways"
  # Not hv(): that is defined inside the Hermes branch above and does not
  # exist when there is no Hermes bot. This block must stand on its own.
  hac="$(g 'set -a; . $HOME/.hermes/.env 2>/dev/null; set +a; printf "%s" "${DISCORD_ALLOWED_CHANNELS:-}"' | tr -d '\r')"
  hfr="$(g 'hermes config get discord.free_response_channels 2>/dev/null | tr -d "\r" | tail -1')"
  oldifs="$IFS"; IFS=','
  for entry in $EXTRA; do
    IFS="$oldifs"
    entry="$(printf '%s' "$entry" | tr -d '[:space:]')"
    [ -n "$entry" ] || { IFS=','; continue; }
    cid="${entry%%:*}"; pol="${entry#*:}"

    # `has()`, not `//`: see the ocv() comment at the top of this file.
    # `false // "unset"` is "unset", so the ambient setting -- the one
    # correct value -- read as missing and failed a build that was right
    # (2026-12-30, #research).
    ocn="$(g "jq -r '(.channels.discord.guilds.\"$GUILD\".channels.\"$cid\" // empty) | if . == null then \"\" else (.enabled|tostring) + \"/\" + (if has(\"requireMention\") then (.requireMention|tostring) else \"unset\" end) end' $OCJ" | tr -d '\r')"
    inhac="$(case ",$hac," in *",$cid,"*) echo yes ;; *) echo no ;; esac)"
    infr="$(case ",$hfr," in *",$cid,"*) echo yes ;; *) echo no ;; esac)"

    case "$pol" in
      silent)
        # Correct by ABSENCE from both allowlists, so assert the absence.
        if [ -z "$ocn" ] && [ "$inhac" = "no" ]; then
          pass "extra channel $cid is silent" "absent from both allowlists, as #log is"
        else
          fail "extra channel $cid is silent" "openclaw=${ocn:-absent} hermesAllowed=$inhac -- something listens there"
        fi ;;
      mention|ambient)
        want="false"; [ "$pol" = "mention" ] && want="true"
        if [ -z "$ocn" ]; then
          fail "extra channel $cid is $pol" "absent from OpenClaw's guild channel map -- that map is an allowlist, so the agents are DENIED there and will simply never answer"
        elif [ "$ocn" != "true/$want" ]; then
          fail "extra channel $cid is $pol" "openclaw enabled/requireMention=$ocn, wanted true/$want"
        elif [ "$inhac" = "no" ]; then
          fail "extra channel $cid is $pol" "not in Hermes' DISCORD_ALLOWED_CHANNELS -- Gandalf is silent there"
        elif [ "$pol" = "ambient" ] && [ "$infr" = "no" ]; then
          fail "extra channel $cid is ambient" "not in config.yaml discord.free_response_channels -- mention-gated for Hermes whatever the env says"
        elif [ "$pol" = "mention" ] && [ "$infr" = "yes" ]; then
          fail "extra channel $cid is mention-gated" "it IS in discord.free_response_channels -- Gandalf will answer every message there"
        else
          pass "extra channel $cid is $pol" "both gateways agree"
        fi ;;
      *)
        fail "extra channel $cid has a known policy" "'$pol' is not mention, ambient or silent" ;;
    esac
    IFS=','
  done
  IFS="$oldifs"
fi

# ---------------------------------------------------------------------------
if [ "$DO_PROBE" = "1" ]; then
  section "Live: are the bots actually connected?"

  # Config that validates proves nothing. --probe reopens the token files
  # and checks the credential for real; plain `channels status` does not.
  #
  # Assert what the line SAYS IT IS, not the absence of alarming words.
  # The first version of this check scanned for error/fail/disabled and
  # was wrong in both directions: a healthy line carrying an unrelated
  # warning failed, and a line that simply never mentioned the account
  # would have passed. Each account must say "connected" and "works".
  st="$(g 'timeout 90 openclaw channels status --probe 2>&1')"
  for e in $OC_SLOTS; do
    aid="${e##*:}"
    line="$(printf '%s\n' "$st" | grep -iE "^- Discord $aid[ (]" | head -1)"
    if [ -z "$line" ]; then
      fail "discord/$aid is connected" "the probe said nothing about this account -- check the command before believing the result"
    elif printf '%s' "$line" | grep -q 'connected' && printf '%s' "$line" | grep -q 'works'; then
      pass "discord/$aid is connected" "$(printf '%s' "$line" | sed 's/token:[^,]*/token:<redacted>/')"
    else
      fail "discord/$aid is connected" "$(printf '%s' "$line" | sed 's/token:[^,]*/token:<redacted>/')"
    fi
  done

  if [ "$HERMES_BOT" = "yes" ]; then
    # NOT `hermes gateway status`: that prints the systemd unit and a tail
    # of the journal, and reports no per-adapter state at all, so asking
    # it whether Discord is up gets an answer about something else. The
    # adapter announces itself in Hermes' own gateway log.
    hc="$(g "grep -h 'discord connected' \$HOME/.hermes/logs/gateway.log 2>/dev/null | tail -1" | tr -d '\r')"
    # grep -c already prints 0 and exits 1 on no match; `|| echo 0` would
    # yield "00" and break every comparison after it (that bug shipped in
    # the Signal add-on).
    hp="$(g "grep -hiE 'circuit breaker|adapter paused|platform paused' \$HOME/.hermes/logs/gateway.log 2>/dev/null | grep -ci discord || true" | tr -dc '0-9')"
    if [ -z "$hc" ]; then
      fail "Hermes' Discord adapter connected" "no 'discord connected' line in ~/.hermes/logs/gateway.log"
    elif [ "${hp:-0}" != "0" ]; then
      fail "Hermes' Discord adapter connected" "$hp circuit-breaker/pause line(s) for Discord -- the breaker does NOT auto-resume: /platforms resume discord"
    else
      pass "Hermes' Discord adapter connected" "$hc"
    fi
  fi
fi

# ---------------------------------------------------------------------------
# ---------------------------------------------------------------------------
# The check that 2026-12-29 earned. Everything above this line reads
# config, and a bot with a rejected token has flawless config -- it is
# simply logged out. Discord closes its gateway with code 4004 and
# OpenClaw stops retrying ("terminal-disconnect"), so the only visible
# symptom is a quiet room, which this suite explicitly says it cannot
# distinguish from an agent choosing not to speak. It can now, for the
# logged-out case.
#
# Asserted on the FAILURE markers rather than on a healthy wording: the
# vendor may reword "connected", but "close code" and "terminal-disconnect"
# are the states we actually care about, and a line we cannot classify is
# reported rather than assumed good.
section "Discord is actually connected, not merely configured"

st="$(g 'timeout 90 openclaw channels status --probe 2>&1 | grep -i "^- Discord" || true' | tr -d '\r')"
if [ -z "$st" ]; then
  fail "the gateway reports a Discord connection state" \
    "'openclaw channels status --probe' listed no Discord account at all"
else
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    acct="$(printf '%s' "$line" | sed -E 's/^- Discord ([^ (]+).*/\1/')"
    case "$line" in
      *"close code"*|*terminal-disconnect*|*"gateway fatal"*)
        fail "Discord account $acct is connected" \
          "$(printf '%s' "$line" | sed -E 's/^- Discord [^:]*: //' | cut -c1-110)" ;;
      *disconnected*|*stopped*)
        fail "Discord account $acct is connected" "reports disconnected/stopped" ;;
      *connected*)
        pass "Discord account $acct is connected" ;;
      *)
        fail "Discord account $acct is connected" \
          "unrecognised status: $(printf '%s' "$line" | cut -c1-110)" ;;
    esac
  done <<ST
$st
ST
fi

if [ "$DO_BASE" = "1" ]; then
  section "Base build still verifying"
  BASELOG="$(mktemp -t discord-base-verify.XXXXXX)"
  printf '      this takes 3-6 minutes; watch it live: tail -f %s\n' "$BASELOG"
  if ./verify/verify.sh >"$BASELOG" 2>&1; then
    pass "base verify.sh passed"
  else
    fail "base verify.sh passed" "see $BASELOG"
    tail -15 "$BASELOG"
  fi
fi

# ---------------------------------------------------------------------------
printf '\n%s== Summary ==%s\n' "$B" "$Z"
printf '  %s%d passed%s, %s%d failed%s, %s%d skipped%s\n' "$G" "$PASS" "$Z" "$R" "$FAIL" "$Z" "$Y" "$SKIP" "$Z"
cat <<EOF

  ${B}What this suite cannot tell you.${Z} Every check above can pass while the
  server stays silent: a filtered, dropped, queued or failed message looks
  exactly like an agent choosing not to speak. The test that means
  something is a human one --

    1. mention one agent in #handoffs and ask it to hand a small task to
       another, then watch, without relaying anything;
    2. check the reply came from the bot you expected;
    3. send a message in #lobby that mentions nobody, and see who stirs.

EOF
[ "$FAIL" -eq 0 ] || exit 1
