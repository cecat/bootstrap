#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Discord for the agents. OPTIONAL -- the base build neither needs nor
# knows about this. It puts the Hermes agent and each OpenClaw agent into
# one private Discord server as separate bots, so that they can work with
# each other and with the owner without the owner relaying messages.
#
# RUN EVERY COMMAND HERE ON THE MACHINE THAT HOSTS THE VM.
#
#   ./scripts/addon-discord.sh inventory   read-only: what is installed now
#   ./scripts/addon-discord.sh install     preconditions, push, stage the spec
#   ./scripts/addon-discord.sh build       drive Pi
#   ./scripts/addon-discord.sh verify      the evidence
#   ./scripts/addon-discord.sh off         kill switch: Discord off, Telegram on
#   ./scripts/addon-discord.sh on          undo the kill switch (NOT `build`)
#   ./scripts/addon-discord.sh remove      undo it
#
# The design is addons/discord/PLAN.md; why it looks like that is
# DESIGN-REVIEW.md beside it. What Pi builds is spec.md.
#
# The owner's part is Discord-side and cannot be automated: create one
# application per agent, turn on Message Content and Server Members
# intents, turn Public Bot off, invite each bot to the server, and type
# the IDs and tokens into config/discord.env. Everything after that is
# this script's.
# ---------------------------------------------------------------------------
set -uo pipefail

ADDON="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$ADDON/../.." && pwd)"
cd "$REPO"
ENVFILE="config/discord.env"

# shellcheck source=scripts/lib-vm.sh
. "$REPO/scripts/lib-vm.sh"
INSTANCE="$(vm_instance)"   # AGENTS_VM, else config/instance, else agents
ACCEPT_BASE=0               # --accept-base-failures: proceed over a KNOWN red base

if [ -t 1 ]; then B=$'\033[1m'; R=$'\033[31m'; Y=$'\033[33m'; G=$'\033[32m'; Z=$'\033[0m'
else B=''; R=''; Y=''; G=''; Z=''; fi
step() { printf '\n%s=== %s ===%s\n' "$B" "$*" "$Z"; }
warn() { printf '%swarning:%s %s\n' "$Y" "$Z" "$*" >&2; }
fail() { printf '%serror:%s %s\n' "$R" "$Z" "$*" >&2; exit 1; }
ok()   { printf '%s  ok%s  %s\n' "$G" "$Z" "$*"; }

# Read one value WITHOUT executing the file: it holds values a user types
# and pastes, and one backtick in a mistyped entry would otherwise run as
# a command on the host. Same reasoning as the Google add-ons.
envval() {
  # Read a value the way systemd's EnvironmentFile= does, because that is
  # what actually consumes this file (openclaw-gateway.service). systemd
  # treats "#" as a comment ONLY at the start of a line, and "interior
  # whitespace within the line is preserved verbatim" (systemd.exec), so a
  # trailing "# agent-name" label becomes part of the value.
  #
  # This reader must therefore NOT strip one. An earlier version did, on
  # the false premise that agents.env already used inline labels, and the
  # result on 2026-12-29 was four Discord bots dead with gateway close
  # code 4004 while a 70-check suite reported all green: every host-side
  # check read a clean token, and the gateway authenticated with a comment
  # glued to it. Label a value on its OWN line above it; validate_config
  # refuses an inline one outright.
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

vm_running() {
  [ "$(limactl list --format '{{.Status}}' "$INSTANCE" 2>/dev/null | head -1 || true)" = "Running" ]
}

# Run in the guest as the agent user, through a login shell so it sees the
# same PATH and proxy variables the agents see. XDG_RUNTIME_DIR is set
# explicitly because pam_systemd has been seen not to -- see verify.sh.
g() { limactl shell "$INSTANCE" -- bash -lc "export XDG_RUNTIME_DIR=/run/user/\$(id -u); $1" 2>&1; }

# ===========================================================================
# inventory -- build-order step 1 of PLAN.md. Read-only, mutates nothing,
# and writes a baseline to logs/ so a later change can be compared against
# what was there before. No token is printed: the OpenClaw config is
# filtered through jq walk() that blanks anything whose key looks like a
# credential, and Hermes' .env is reduced to key names.
# ===========================================================================
cmd_inventory() {
  vm_running || fail "instance '$INSTANCE' is not running."

  local out="logs/discord-inventory-$INSTANCE-$(date +%Y%m%d-%H%M%S).txt"
  mkdir -p logs

  {
    printf '# Discord add-on inventory -- %s -- instance %s\n' "$(date -Is)" "$INSTANCE"
    printf '# Read-only. Nothing in the VM was changed by this.\n'

    printf '\n## Versions\n'
    g 'openclaw --version 2>&1 | head -3; echo "--"; hermes --version 2>&1 | head -3; echo "--"; node --version 2>&1'

    printf '\n## Services\n'
    g 'for u in openclaw-gateway hermes-gateway; do printf "%s: %s\n" "$u" "$(systemctl --user is-active $u.service 2>&1)"; done'

    printf '\n## openclaw.json -- top-level keys\n'
    g 'jq -r "keys[]" ~/.openclaw/openclaw.json 2>&1'

    printf '\n## openclaw.json -- agents.entries (id, name, model, toolProfile-ish)\n'
    g 'jq -r "(.agents.entries // {}) | to_entries[] | [.key, (.value.name // \"-\"), ((.value.model.primary? // .value.model) // \"-\"), ((.value.tools // .value.toolProfile // \"-\") | tostring)] | @tsv" ~/.openclaw/openclaw.json 2>&1'

    # Why this block exists (2026-12-27): OpenClaw derives text mention
    # patterns from identity.name/identity.emoji when mentionPatterns is unset,
    # so a typed name can wake an agent with no native @mention. Typed names
    # did NOT work here, and the question "is identity.name set?" was
    # unanswerable from the rest of this dump. See docs/gotchas.md.
    printf '\n## openclaw.json -- per-agent identity and groupChat (drives typed-name wake)\n'
    g 'jq -r "(.agents.entries // {}) | to_entries[] | [.key, ((.value.identity.name // \"UNSET\")), ((.value.identity.emoji // \"UNSET\")), ((.value.groupChat.mentionPatterns // \"UNSET\") | tostring), ((.value.groupChat.unmentionedInbound // \"UNSET\"))] | @tsv" ~/.openclaw/openclaw.json 2>&1'

    printf '\n## openclaw.json -- messages.groupChat.mentionPatterns (global fallback)\n'
    g 'jq -r "(.messages.groupChat.mentionPatterns // \"UNSET\") | tostring" ~/.openclaw/openclaw.json 2>&1'

    printf '\n## openclaw.json -- bindings (top-level, verbatim)\n'
    g 'jq -r ".bindings // \"ABSENT\"" ~/.openclaw/openclaw.json 2>&1'

    printf '\n## openclaw.json -- agents.bindings (should be ABSENT; PLAN says top-level is right)\n'
    g 'jq -r ".agents.bindings // \"ABSENT\"" ~/.openclaw/openclaw.json 2>&1'

    printf '\n## openclaw.json -- channels (secret-looking values blanked)\n'
    g 'jq "(.channels // {}) | walk(if type == \"object\" then with_entries(if (.key | test(\"token|secret|password|apiKey|key$\"; \"i\")) then .value = \"<redacted>\" else . end) else . end)" ~/.openclaw/openclaw.json 2>&1'

    printf '\n## openclaw.json -- messages subtree (groupChat lives here)\n'
    g 'jq ".messages // \"ABSENT\"" ~/.openclaw/openclaw.json 2>&1'

    printf '\n## openclaw -- what the installed binary says it can do\n'
    g 'openclaw --help 2>&1 | head -40'
    printf '\n### openclaw config subcommands\n'
    g 'openclaw config --help 2>&1 | head -40'

    printf '\n## openclaw -- the installed schema, which outranks any document\n'
    printf '# `openclaw config schema` is the binary describing itself. A key that\n'
    printf '# is not in here does not exist in THIS version, whatever a plan says.\n'
    g 'openclaw config schema 2>/dev/null \
         | jq -r "[paths(scalars) + paths(objects)] | map(join(\".\")) | map(select(test(\"discord|groupChat|unmentionedInbound|visibleReplies|requireMention|ignoreOtherMentions|botLoopProtection|allowBots\"; \"i\"))) | unique | .[]" 2>&1 | head -120'

    printf '\n### openclaw schema -- the channels.discord object in full\n'
    g 'openclaw config schema 2>/dev/null | jq ".properties.channels.properties.discord // \"ABSENT\"" 2>&1 | head -200'

    printf '\n### openclaw schema -- channels.discord property names\n'
    g 'openclaw config schema 2>/dev/null | jq -r "(.properties.channels.properties.discord.properties // {}) | keys[]" 2>&1'

    printf '\n### openclaw schema -- channels.discord.allowBots and botLoopProtection\n'
    g 'openclaw config schema 2>/dev/null | jq "{allowBots: .properties.channels.properties.discord.properties.allowBots, botLoopProtection: .properties.channels.properties.discord.properties.botLoopProtection, intents: .properties.channels.properties.discord.properties.intents}" 2>&1 | head -80'

    printf '\n### openclaw schema -- a guild entry, and a channel entry inside it\n'
    g 'openclaw config schema 2>/dev/null | jq -r "(.properties.channels.properties.discord.properties.guilds.additionalProperties.properties // {}) | keys[]" 2>&1'
    g 'openclaw config schema 2>/dev/null | jq -r "(.properties.channels.properties.discord.properties.guilds.additionalProperties.properties.channels.additionalProperties.properties // {}) | keys[]" 2>&1'

    printf '\n### openclaw schema -- a discord ACCOUNT entry (one bot per agent)\n'
    g 'openclaw config schema 2>/dev/null | jq -r "(.properties.channels.properties.discord.properties.accounts.additionalProperties.properties // {}) | keys[]" 2>&1'

    printf '\n### openclaw schema -- messages.groupChat in full\n'
    g 'openclaw config schema 2>/dev/null | jq ".properties.messages.properties.groupChat // \"ABSENT\"" 2>&1 | head -120'

    printf '\n### openclaw schema -- per-agent groupChat override (scopes ambient to one agent)\n'
    g 'openclaw config schema 2>/dev/null | jq "(.properties.agents.properties.entries.additionalProperties.properties.groupChat // \"ABSENT\")" 2>&1 | head -60'

    printf '\n### openclaw schema -- per-agent tools (the message tool must be in profile)\n'
    g 'openclaw config schema 2>/dev/null | jq "(.properties.agents.properties.entries.additionalProperties.properties.tools // \"ABSENT\")" 2>&1 | head -60'

    printf '\n### openclaw -- tool profile in effect for each agent\n'
    g 'jq -r "{global: (.tools // \"unset\"), defaults: (.agents.defaults.tools // \"unset\"), entries: [(.agents.entries // {}) | to_entries[] | {id: .key, tools: (.value.tools // \"unset\")}]}" ~/.openclaw/openclaw.json 2>&1'
    printf '\n### openclaw -- is the message tool actually enabled right now?\n'
    g 'openclaw config get tools.profile 2>&1 | tail -2; openclaw tools list 2>/dev/null | grep -iE "^|message" | head -20'

    printf '\n### openclaw -- how an existing secret is referenced (the ref, not the value)\n'
    printf '# id/provider/source are variable NAMES and are not secret. This is the\n'
    printf '# shape a Discord token has to copy.\n'
    g 'jq -c "(.channels.telegram.accounts // {}) | to_entries[] | {account: .key, ref: .value.botToken}" ~/.openclaw/openclaw.json 2>&1'
    g 'jq -c ".secrets // \"ABSENT\"" ~/.openclaw/openclaw.json 2>&1'

    printf '\n### Where each gateway gets its environment (the file a new token must join)\n'
    g 'systemctl --user cat openclaw-gateway.service 2>&1 | grep -iE "EnvironmentFile|^Environment=|ExecStart" | sed -E "s/(=.*(TOKEN|KEY|SECRET)=)[^ ]+/\1<redacted>/I"'
    g 'systemctl --user cat hermes-gateway.service 2>&1 | grep -iE "EnvironmentFile|^Environment=|ExecStart" | sed -E "s/(=.*(TOKEN|KEY|SECRET)=)[^ ]+/\1<redacted>/I"'
    g 'for f in ~/.config/agent-sandbox/*.env ~/.openclaw/*.env; do [ -f "$f" ] && printf "%s (mode %s): %s\n" "$f" "$(stat -c %a "$f")" "$(grep -oE "^[A-Z_0-9]+=" "$f" | tr -d "=" | tr "\n" " ")"; done 2>&1'

    printf '\n## The discord plugin: version, and why doctor calls its APIs old\n'
    printf '# `openclaw doctor` reports "Plugin discord uses older OpenClaw APIs".\n'
    printf '# The docs send you to the plugin inventory for the detail.\n'
    g 'openclaw plugins list 2>&1 | grep -iE "discord|name|version|compat|api" | head -20'
    g 'openclaw plugins inspect discord --json 2>/dev/null | jq "{id, version, source, enabled, apiVersion, compatibility, warnings, diagnostics}" 2>&1 | head -40'
    g 'openclaw doctor --lint --only core/doctor/workspace-status --json 2>/dev/null | jq "." 2>&1 | head -40'

    printf '\n## Hermes -- discord-related config as installed\n'
    g 'for k in discord.allow_bots discord.bots_require_inline_mention discord.require_mention discord.auto_thread discord.no_thread_channels discord.home_channel discord.allow_silence discord.max_hops; do
         printf "%-40s %s\n" "$k" "$(hermes config get $k 2>&1 | tr -d "\r" | tail -1)"
       done'

    printf '\n### Hermes -- the bot-to-bot hop guard (ends an agent exchange early)\n'
    g 'for k in gateway.bot_loop_guard.enabled gateway.bot_loop_guard.max_hops gateway.bot_loop_guard.bot_replies_expect_reply gateway.trust_env discord.thread_require_mention group_sessions_per_user; do
         printf "%-50s %s\n" "$k" "$(hermes config get $k 2>&1 | tr -d "\r" | tail -1)"
       done'
    g 'grep -rhoE "max_hops|bot_replies_expect_reply|bot_loop_guard" ~/.hermes/hermes-agent --include="*.py" 2>/dev/null | sort | uniq -c'

    printf '\n## Hermes -- ~/.hermes/.env KEY NAMES only (no values)\n'
    g 'grep -oE "^[A-Z_0-9]+=" ~/.hermes/.env 2>/dev/null | tr -d "=" | sort'

    printf '\n## Hermes -- what the installed binary says about discord\n'
    g 'hermes --help 2>&1 | head -40'
    printf '\n### hermes gateway --help\n'
    g 'hermes gateway --help 2>&1 | head -60'
    printf '\n### Discord settings the installed Hermes tree actually reads\n'
    printf '# grep of the installed source, since `config get` only reports keys\n'
    printf '# that are set. An env var named here is one this version honours.\n'
    g 'grep -rhoE "DISCORD_[A-Z_0-9]+" ~/.hermes/hermes-agent --include="*.py" 2>/dev/null | sort -u'
    g 'grep -rhoE "\"discord\\.[a-z_0-9.]+\"|discord\\.[a-z_0-9]+" ~/.hermes/hermes-agent --include="*.py" 2>/dev/null | tr -d "\"" | sort -u | head -60'

    printf '\n## Telegram, before anything changes (the thing that must not break)\n'
    g 'jq -r "{dmPolicy: (.channels.telegram.dmPolicy // \"unset\"), allowFromCount: ((.channels.telegram.allowFrom // []) | length)}" ~/.openclaw/openclaw.json 2>&1'
    g 'grep -c "^TELEGRAM_BOT_TOKEN=" ~/.hermes/.env 2>/dev/null || true'

    printf '\n## Are the channels actually connected? (what a status matcher has to parse)\n'
    g 'timeout 90 openclaw channels status --probe 2>&1 | head -40'
    printf '\n### hermes gateway status\n'
    g 'timeout 90 hermes gateway status 2>&1 | head -60'

    printf '\n### What does "intents:content=limited" mean? (the binary documenting itself)\n'
    printf '# The string appears in `channels status --probe` output and in neither\n'
    printf '# vendor document. The installed source is the only remaining source.\n'
    g 'for D in $HOME/.local/lib/node_modules/openclaw $HOME/.openclaw/plugins $HOME/.local/share/openclaw; do
         [ -d "$D" ] || continue
         grep -rhoE ".{0,200}intents:content.{0,300}" "$D" 2>/dev/null | head -4
       done
       echo "-- how the value is chosen --"
       for D in $HOME/.local/lib/node_modules/openclaw $HOME/.openclaw/plugins; do
         [ -d "$D" ] || continue
         grep -rhoE "(\"|.)limited(\"|.).{0,160}" "$D" 2>/dev/null | grep -iE "intent|content|privileg" | head -6
       done'

    printf '\n## Proxy, which a Discord gateway WebSocket has to go through\n'
    g 'jq -r "{proxyUrl: (.proxy.proxyUrl // \"unset\"), perChannelProxies: [(.channels // {}) | to_entries[] | select(.value.proxy != null) | .key]}" ~/.openclaw/openclaw.json 2>&1'
    g 'grep -oE "^(HTTPS?_PROXY|NO_PROXY)=" ~/.hermes/.env 2>/dev/null | tr -d "=" | sort -u'
    # Why this exists (2026-12-27): the base suite reports only
    # "unresolved=N", and that bare number blocked a production install
    # with no way to see which ref it meant. Variable NAMES are not
    # secret; values are not printed here, and the token-shaped grep
    # below is the backstop if that ever stops being true.
    printf '\n## openclaw secrets audit -- which refs do not resolve (names, not values)\n'
    g 'openclaw secrets audit 2>&1 | head -40'

    # Why this exists (2026-12-27): the audit above resolved every
    # env-sourced Telegram token (agents.env) and failed on the one
    # Discord token (discord.env). Both are EnvironmentFile= on the
    # units, so the GATEWAY sees both -- the bot works. The audit is a
    # plain CLI process, so whatever loads agents.env for a shell is what
    # discord.env has to join. This prints that, names only.
    printf '\n## Which env files a NON-service process picks up (the audit runs as one)\n'
    g 'for f in ~/.profile ~/.bash_profile ~/.bashrc ~/.zshrc /etc/profile; do
         [ -f "$f" ] || continue
         m=$(grep -nE "agent-sandbox|agents\.env|discord\.env" "$f" 2>/dev/null | head -4)
         [ -n "$m" ] && printf "%s:\n%s\n" "$f" "$m"
       done
       echo "-- /etc/profile.d --"
       grep -lE "agent-sandbox" /etc/profile.d/*.sh 2>/dev/null || echo "(none)"
       echo "-- systemd user environment.d --"
       ls -1 ~/.config/environment.d/ 2>/dev/null || echo "(none)"
       echo "-- does a login shell actually have them? (names only) --"
       bash -lc "for v in OPENCLAW_TELEGRAM_BOT_TOKEN OPENCLAW_DISCORD_BOT_TOKEN HERMES_DISCORD_BOT_TOKEN; do
                   if [ -n \"\${!v:-}\" ]; then echo \"\$v=SET\"; else echo \"\$v=EMPTY\"; fi
                 done" 2>&1'

    printf '\n## END OF INVENTORY\n'
  } > "$out" 2>&1

  # Fail loudly rather than leaving a near-empty file that reads as "there
  # was nothing to find" -- an empty result is a broken probe until proven
  # otherwise (AGENTS.md).
  local lines; lines="$(wc -l < "$out" | tr -d ' ')"
  [ "${lines:-0}" -gt 40 ] || fail "the inventory came back nearly empty ($lines lines) -- the probe is
broken, not the VM. Look at $out before believing anything in it."

  # A line count cannot tell a finished dump from one still being written.
  # On 2026-12-27 a supervisor read this file while the probe was mid-run,
  # saw 274 lines, and reported the probe as broken; it was fine and
  # finished at 1307. The marker is written last, so its presence is the
  # only honest signal that the dump is complete. Read it, not the size.
  grep -q '^## END OF INVENTORY$' "$out" || fail "the inventory stopped partway ($lines lines, no end
marker) -- the probe died mid-run, or is still running. Read the tail of
$out to see which, and do not read anything missing from it as absent."

  # Last defence: if a probe ever widens and catches a credential, say so
  # rather than leaving it in a file somebody will paste.
  if grep -qE '(MT[A-Za-z0-9]{20,}\.[A-Za-z0-9_-]{6}\.[A-Za-z0-9_-]{25,}|[0-9]{8,}:[A-Za-z0-9_-]{30,})' "$out"; then
    chmod 600 "$out"
    fail "the inventory file contains something shaped like a bot token: $out
It has been left at mode 600. Fix the probe that leaked it before reading on."
  fi

  chmod 600 "$out"
  ok "inventory written to $out"
  printf '\n'
  cat "$out"
}

# ===========================================================================
# The config handshake. Same shape as bootstrap.sh: create the file, say
# plainly what is needed, exit 2, and wait to be run again. Checking the
# VALUES, not the file -- a check for the file alone fires once per clone
# and never again, which is the bug bootstrap.sh had.
# ===========================================================================
ensure_config() {
  if [ ! -f "$ENVFILE" ]; then
    install -m 600 "$ADDON/discord.env.example" "$ENVFILE" \
      || fail "could not create $ENVFILE"
  fi
  chmod 600 "$ENVFILE" 2>/dev/null || true

  local missing=0
  for k in DISCORD_SERVER_ID DISCORD_CHANNEL_LOBBY_ID DISCORD_CHANNEL_HANDOFFS_ID \
           DISCORD_CHANNEL_LOG_ID DISCORD_ALLOWED_USERS; do
    [ -n "$(envval "$k")" ] || missing=1
  done
  # At least one agent needs a bot, or there is nothing to install.
  [ -n "$(envval HERMES_DISCORD_BOT_TOKEN)$(envval OPENCLAW_DISCORD_BOT_TOKEN)" ] || missing=1

  [ "$missing" -eq 0 ] && return 0

  cat >&2 <<EOF

${B}The Discord add-on is waiting on you.${Z} This is the part no script can do:
it needs a browser, a Discord account, and secrets that must not pass
through a chat transcript.

In the Discord Developer Portal, one application per agent:
  * Bot -> Message Content Intent ON, Server Members Intent ON,
    Public Bot OFF
  * invite it to your server with permissions 309237763136
  * copy the Application ID, and reset the token to see it once

Then, in an editor, fill in:  ${B}$ENVFILE${Z}
  the server ID, the three channel IDs, your own user ID, and an
  application ID and token for each agent that gets a bot.

Type the tokens into the file. Do not paste one into a chat with your
coding agent -- a token in a transcript is a token to rotate.

Then run this again:  ./scripts/addon-discord.sh install

EOF
  exit 2
}

# Shape checks only. Nothing here prints a value; a bad ID surfaces much
# later as "the bot is in the server but says nothing", which is the most
# expensive failure in this add-on to diagnose.
validate_config() {
  local bad=0 k v inline

  # systemd's EnvironmentFile= is not a shell. "#" starts a comment ONLY at
  # the beginning of a line; a trailing "# label" stays IN the value. That
  # turns a bot token into an invalid one, and Discord answers with gateway
  # close code 4004 and a terminal disconnect -- no error in any log a
  # check reads, and `verify.sh` green throughout. It cost four bots a
  # silent afternoon on 2026-12-29. Refuse it here, loudly.
  #
  # Key names only below: never print the value of a line in this file.
  inline="$(grep -E '^[A-Za-z_][A-Za-z0-9_]*=[^"]*[[:space:]]#' "$ENVFILE" 2>/dev/null \
            | sed -E 's/=.*//' | tr '\n' ' ')"
  if [ -n "${inline%% }" ] && [ -n "$inline" ]; then
    warn "inline '# comment' after a value in $ENVFILE: ${inline% }"
    warn "systemd keeps that comment inside the value -- the gateway would"
    warn "authenticate with it attached. Put each label on its OWN line above."
    bad=1
  fi

  for k in DISCORD_SERVER_ID DISCORD_CHANNEL_LOBBY_ID DISCORD_CHANNEL_HANDOFFS_ID \
           DISCORD_CHANNEL_LOG_ID; do
    v="$(envval "$k")"
    case "$v" in
      ''|*[!0-9]*) warn "$k is not a numeric Discord ID (turn on Developer Mode, then Copy ID)"; bad=1 ;;
      *) [ "${#v}" -ge 17 ] || { warn "$k is too short to be a Discord ID"; bad=1; } ;;
    esac
  done

  v="$(envval DISCORD_ALLOWED_USERS)"
  case "$v" in
    ''|*[!0-9,]*) warn "DISCORD_ALLOWED_USERS must be comma-separated numeric user IDs"; bad=1 ;;
  esac

  # Optional, so blank is fine -- but a malformed value here would be
  # dropped silently and the bot it names would simply never be heard.
  v="$(envval DISCORD_EXTRA_BOT_IDS)"
  case "$v" in
    '') ;;
    *[!0-9,]*) warn "DISCORD_EXTRA_BOT_IDS must be comma-separated numeric application IDs"; bad=1 ;;
  esac

  # The three channels must be three different channels. Pointing lobby
  # and log at the same one makes #log ambient, which is the one thing the
  # design is careful not to do.
  if [ "$(envval DISCORD_CHANNEL_LOBBY_ID)" = "$(envval DISCORD_CHANNEL_LOG_ID)" ] \
  || [ "$(envval DISCORD_CHANNEL_HANDOFFS_ID)" = "$(envval DISCORD_CHANNEL_LOG_ID)" ] \
  || [ "$(envval DISCORD_CHANNEL_LOBBY_ID)" = "$(envval DISCORD_CHANNEL_HANDOFFS_ID)" ]; then
    warn "two of the three channel IDs are the same -- #log must be its own channel"
    bad=1
  fi

  # Extra channels: "<id>:<policy>", comma separated. Optional. A typo here
  # would otherwise be dropped silently and the channel would simply never
  # answer -- the add-on's main failure mode, so it is checked, not trusted.
  v="$(envval DISCORD_EXTRA_CHANNELS)"
  if [ -n "$v" ]; then
    local entry eid epol seen=""
    local base="$(envval DISCORD_CHANNEL_LOBBY_ID) $(envval DISCORD_CHANNEL_HANDOFFS_ID) $(envval DISCORD_CHANNEL_LOG_ID)"
    local oldifs="$IFS"; IFS=','
    for entry in $v; do
      IFS="$oldifs"
      entry="$(printf '%s' "$entry" | tr -d '[:space:]')"
      [ -n "$entry" ] || continue
      eid="${entry%%:*}"; epol="${entry#*:}"
      case "$eid" in
        ''|*[!0-9]*) warn "DISCORD_EXTRA_CHANNELS: '$entry' does not start with a numeric channel ID"; bad=1; IFS=','; continue ;;
      esac
      [ "${#eid}" -ge 17 ] || { warn "DISCORD_EXTRA_CHANNELS: '$eid' is too short to be a channel ID"; bad=1; }
      case "$epol" in
        mention|ambient|silent) ;;
        "$entry") warn "DISCORD_EXTRA_CHANNELS: '$entry' has no ':<policy>' -- use mention, ambient or silent"; bad=1 ;;
        *) warn "DISCORD_EXTRA_CHANNELS: '$epol' is not a policy -- use mention, ambient or silent"; bad=1 ;;
      esac
      case " $base " in
        *" $eid "*) warn "DISCORD_EXTRA_CHANNELS: $eid is already one of the three named channels"; bad=1 ;;
      esac
      case " $seen " in
        *" $eid "*) warn "DISCORD_EXTRA_CHANNELS: $eid is listed twice"; bad=1 ;;
      esac
      seen="$seen $eid"
      IFS=','
    done
    IFS="$oldifs"
  fi

  # Every agent slot: an app ID and a token travel together, and no two
  # agents may share a bot. One gateway connection per token -- two agents
  # on one token fight over it and both look healthy while one goes deaf.
  local slots="HERMES_DISCORD OPENCLAW_DISCORD OPENCLAW_AGENT_2_DISCORD OPENCLAW_AGENT_3_DISCORD OPENCLAW_AGENT_4_DISCORD"
  local ids="" toks="" n=0 s id tok
  for s in $slots; do
    id="$(envval "${s}_APP_ID")"; tok="$(envval "${s}_BOT_TOKEN")"
    if [ -z "$id" ] && [ -z "$tok" ]; then continue; fi
    if [ -z "$id" ] || [ -z "$tok" ]; then
      warn "${s}_APP_ID and ${s}_BOT_TOKEN must both be set, or both be blank"; bad=1; continue
    fi
    case "$id" in *[!0-9]*) warn "${s}_APP_ID is not numeric"; bad=1 ;; esac
    # Compared by hash, so a duplicate is caught without the value ever
    # being held in a variable that might get echoed.
    tok="$(printf '%s' "$tok" | openssl dgst -sha256 | awk '{print $NF}')"
    case " $ids " in *" $id "*) warn "two agents share an application ID"; bad=1 ;; esac
    case " $toks " in *" $tok "*) warn "two agents share a bot token"; bad=1 ;; esac
    ids="$ids $id"; toks="$toks $tok"; n=$((n+1))
  done
  [ "$n" -gt 0 ] || { warn "no agent has a Discord bot"; bad=1; }

  [ "$bad" -eq 0 ] || fail "fix $ENVFILE and run this again."
  ok "config looks well-formed ($n bot$([ "$n" = 1 ] || echo s))"
}

push_env() {
  limactl copy "$ENVFILE" "$INSTANCE:/tmp/discord.env" \
    || fail "could not copy $ENVFILE into the VM."
  limactl shell "$INSTANCE" -- bash -eo pipefail -c '
    install -d -m 0700 "$HOME/.config/agent-sandbox"
    install -m 0600 /tmp/discord.env "$HOME/.config/agent-sandbox/discord.env"
    rm -f /tmp/discord.env

    # The units get discord.env as EnvironmentFile=, so the gateways see
    # these tokens and the bots work. Nothing else did. `openclaw secrets
    # audit` runs from a plain login shell, which the base build points
    # at agents.env and model-access.env but not at ours -- so the
    # Discord ref read as unresolved and verify.sh failed its secrets
    # assertion on a healthy system.
    #
    # Join the same block rather than teaching the check to pre-source:
    # verify.sh:1005 says sourcing first "hides a missing export, which
    # is the failure this catches". The design expects every SecretRef to
    # resolve in a login shell, and agents.env already exports the
    # gateway token and both Telegram bot tokens there. `set -a` because
    # a child process needs these exported, not merely set.
    #
    # The cost, decided deliberately on 2026-12-27: the Discord bot
    # tokens become readable by anything running as the agent user, the
    # agents included. `remove` takes the block back out.
    p="$HOME/.profile"
    if ! grep -q "agent-sandbox/discord.env" "$p" 2>/dev/null; then
      cat >> "$p" <<-"PROFILE"

	# >>> agent-sandbox discord env >>>
	if [ -r "$HOME/.config/agent-sandbox/discord.env" ]; then
	  set -a
	  . "$HOME/.config/agent-sandbox/discord.env"
	  set +a
	fi
	# <<< agent-sandbox discord env <<<
	PROFILE
    fi
  ' || fail "could not install the env file in the VM."
}

# ===========================================================================
cmd_install() {
  local a
  for a in "$@"; do
    case "$a" in
      --accept-base-failures) ACCEPT_BASE=1 ;;
      *) fail "unknown option: $a" ;;
    esac
  done

  ensure_config
  validate_config

  step "Preconditions"
  vm_running || fail "instance '$INSTANCE' is not running. Build the base system first."

  limactl shell "$INSTANCE" -- bash -lc 'test -x "$HOME/agent-bootstrap/setup.sh"' 2>/dev/null \
    || fail "the base build is not finished -- ~/agent-bootstrap/setup.sh is missing.
Run ./bootstrap.sh and ./scripts/pi-session.sh build first."
  ok "base build present"

  # Who may message an agent is the only control on what it does. A live
  # agent has shell access and no permission prompts, and can reach the
  # public web -- so an empty allowlist is a stranger with a shell.
  local alw
  alw="$(g 'jq -r "(.channels.telegram.allowFrom // []) | length" ~/.openclaw/openclaw.json 2>/dev/null' | tr -dc '0-9')"
  [ "${alw:-0}" -gt 0 ] \
    || fail "the OpenClaw agent has an empty Telegram allowFrom. Fix the base build's
channel allowlist before adding a second way to reach these agents."
  ok "the existing channel allowlist is not empty"

  # Each bot slot must name an agent that exists. Getting this wrong gives
  # you a server where the right answer arrives from the wrong agent.
  local names ids
  names="$(g 'set -a; . "$HOME/.config/agent-sandbox/agents.env" 2>/dev/null; set +a;
    for v in "$OPENCLAW_AGENT_NAME" "${OPENCLAW_AGENT_2_NAME:-}" "${OPENCLAW_AGENT_3_NAME:-}" "${OPENCLAW_AGENT_4_NAME:-}"; do printf "%s\n" "$v"; done' | tr -d '\r')"
  # id<TAB>display-name. An OpenClaw agent id is fixed at onboard and is
  # lower case; the display identity keeps whatever capitalisation the
  # owner chose, and agents.env holds the latter. On production that is
  # "LuoJi" against an id of "luoji". Dev never showed it because claw1
  # and claw2 are already lower case -- so match on either, without
  # regard to case, and then use the ID for everything downstream.
  idmap="$(g 'jq -r "(.agents.entries // {}) | to_entries[] | [.key, (.value.name // .key)] | @tsv" ~/.openclaw/openclaw.json 2>/dev/null' | tr -d '\r')"
  ids="$(printf '%s\n' "$idmap" | cut -f1)"
  local slot=1 s nm aid
  for s in OPENCLAW_DISCORD OPENCLAW_AGENT_2_DISCORD OPENCLAW_AGENT_3_DISCORD OPENCLAW_AGENT_4_DISCORD; do
    if [ -n "$(envval "${s}_BOT_TOKEN")" ]; then
      nm="$(printf '%s\n' "$names" | sed -n "${slot}p")"
      [ -n "$nm" ] || fail "$ENVFILE gives slot $slot a bot, but agents.env has no agent in that slot."
      aid="$(printf '%s\n' "$idmap" | awk -F'\t' -v want="$(printf '%s' "$nm" | tr 'A-Z' 'a-z')" '
        (tolower($1) == want || tolower($2) == want) { print $1; exit }')"
      [ -n "$aid" ] || fail "$ENVFILE gives '$nm' (slot $slot) a bot, but no agent in openclaw.json
has that id or display name.
Agents in the VM: $(printf '%s' "$ids" | tr '\n' ' ')"
      if [ "$aid" = "$nm" ]; then ok "slot $slot -> agent '$aid'"
      else ok "slot $slot -> agent '$aid' (agents.env calls it '$nm')"; fi
    fi
    slot=$((slot+1))
  done
  if [ -n "$(envval HERMES_DISCORD_BOT_TOKEN)" ]; then
    g 'test -f "$HOME/.hermes/.env"' >/dev/null 2>&1 \
      && ok "slot hermes -> the Hermes agent" \
      || fail "a Hermes bot is configured but ~/.hermes/.env does not exist in the VM."
  fi

  step "Base system still verifying"
  local BASELOG; BASELOG="$(mktemp -t discord-base-verify.XXXXXX)"
  printf '      %sthis takes 3-6 minutes and prints nothing until it finishes%s\n' "$Y" "$Z"
  printf '      watch it live:  tail -f %s\n' "$BASELOG"
  if ./verify/verify.sh >"$BASELOG" 2>&1; then
    ok "base verify.sh passed"
  else
    # Name the failures rather than printing the last fifteen lines of a
    # summary. An add-on layered on a broken base produces failures that
    # look like the add-on's fault, and the reader has to be able to tell
    # a regression from a standing one without opening the log.
    warn "base verify.sh reported failures (full log: $BASELOG):"
    grep 'FAIL' "$BASELOG" | sed 's/^/      /' >&2
    if [ "$ACCEPT_BASE" = "1" ]; then
      warn "continuing anyway: --accept-base-failures was passed."
      warn "Every one of those is now yours to explain if this add-on misbehaves."
    else
      cat >&2 <<EOF

  Refusing to install onto a failing base build.

  If those failures are known and unrelated -- the dev VM's wedged
  loginctl and uninitialised Skills Hub are both standing, documented
  ones -- say so explicitly:

      ./scripts/addon-discord.sh install --accept-base-failures

  Do not pass that flag to make a red suite go away. It is how a real
  regression gets inherited by the next add-on and blamed on it.

EOF
      exit 1
    fi
  fi

  step "Pushing the add-on into $INSTANCE"
  push_env
  ok "config installed at ~/.config/agent-sandbox/discord.env (0600)"

  step "Staging the spec for Pi"
  limactl copy "$ADDON/spec.md" "$INSTANCE:agent-bootstrap/DISCORD-ADDON.md" \
    || fail "could not copy the add-on spec into the VM."
  ok "spec placed at ~/agent-bootstrap/DISCORD-ADDON.md"

  step "Staged -- next is the build"
  cat <<EOF

  Pi has its spec and the tokens. Next:

      ./scripts/addon-discord.sh build
      ./scripts/addon-discord.sh verify

  Then the part no script can do: ${B}message an agent in #lobby and watch it
  answer${Z}. Every check in verify.sh can pass while the room stays silent --
  a filtered, dropped or queued message looks exactly like an agent
  choosing not to speak.

EOF
}

# ===========================================================================
cmd_build() {
  vm_running || fail "instance '$INSTANCE' is not running."

  limactl shell "$INSTANCE" -- bash -lc 'test -f "$HOME/agent-bootstrap/DISCORD-ADDON.md"' 2>/dev/null \
    || fail "the add-on spec is not in the VM, so the setup half has not run:
./scripts/addon-discord.sh install"

  step "Pi builds the add-on"
  printf '      %sthis takes 10-20 minutes.%s Long gaps between lines are normal --\n' "$Y" "$Z"
  printf '      it is thinking, not stuck. From another shell:\n'
  printf '      ./scripts/pi-session.sh steps\n\n'

  # Short on purpose: fifty-line supervision prompts have hung this setup.
  # It must still name the file, because `say` re-copies the base spec to
  # AGENTS.md every turn, so Pi is looking at two specs.
  ./scripts/pi-session.sh say \
    "New task, from ~/agent-bootstrap/DISCORD-ADDON.md -- not AGENTS.md. Build what it describes, leaving setup.sh and the rest of the base build untouched. Telegram must still work when you are done." \
    || warn "the Pi turn returned non-zero -- read ./scripts/pi-session.sh summary before concluding anything."

  step "Next"
  cat <<EOF
  Read what Pi claims:   ./scripts/pi-session.sh summary
  What it actually did:  ./scripts/pi-session.sh steps
  Then check it:         ./scripts/addon-discord.sh verify

  A summary is a claim; verify.sh is evidence. Push back with
  ./scripts/pi-session.sh say "..." rather than fixing the VM by hand.
EOF
}

# ===========================================================================
cmd_verify() {
  exec "$ADDON/verify.sh" "$INSTANCE" "$@"
}

# ===========================================================================
# The kill switch, as a command rather than a paragraph someone has to
# find. PLAN.md requires one written down before go-live; a switch you
# have to compose under pressure is not one.
cmd_off() {
  vm_running || fail "instance '$INSTANCE' is not running."
  step "Turning Discord off in $INSTANCE"

  g 'openclaw config set channels.discord.enabled false 2>&1 | tail -3' \
    && ok "channels.discord.enabled = false"
  g 'systemctl --user restart openclaw-gateway.service && sleep 3 && systemctl --user is-active openclaw-gateway.service' \
    | tail -1
  # DELETE the line; do not comment it out. Commenting leaves a live
  # secret under a name nothing reads, and on 2026-12-28 that is exactly
  # what leaked: Pi redacted on the anchor "DISCORD_BOT_TOKEN=", this
  # kill switch had rewritten it to "#DISCORD_BOT_TOKEN_DISABLED=", the
  # filter sailed past it and printed Gandalf's token in full. The value
  # is not lost -- `on` restores it from discord.env, which is the file
  # that owns it. Legacy commented copies are cleaned up here too.
  g 'if grep -qE "^#?DISCORD_BOT_TOKEN(_DISABLED)?=" "$HOME/.hermes/.env" 2>/dev/null; then
       sed -i -E "/^#?DISCORD_BOT_TOKEN(_DISABLED)?=/d" "$HOME/.hermes/.env" && echo "hermes token line deleted"
     else echo "no Hermes Discord token to remove"; fi'
  g 'systemctl --user restart hermes-gateway.service && sleep 3 && systemctl --user is-active hermes-gateway.service' \
    | tail -1

  cat <<EOF

  Discord is off. Telegram is untouched.

  ${B}This is a hand edit inside the VM${Z} -- deliberate, because it is an
  emergency stop.

  Undo it with:  ./scripts/addon-discord.sh on

  ${B}Not with \`build\`.${Z} That used to be the advice here and it was wrong:
  on 2026-12-28 Pi read the disabled config, judged that someone had
  pulled a kill switch for a reason it did not know, and refused to run
  the script -- which was the right call and should stay that way. An
  emergency stop that any later build silently reverses is not a stop.

EOF
}

# ===========================================================================
# The other half of the kill switch. Deliberately separate from `build`:
# turning five bots back on is a decision, not a side effect of the next
# routine run.
cmd_on() {
  vm_running || fail "instance '$INSTANCE' is not running."
  step "Turning Discord back on in $INSTANCE"

  g 'openclaw config set channels.discord.enabled true 2>&1 | tail -3' \
    && ok "channels.discord.enabled = true"
  g 'systemctl --user restart openclaw-gateway.service && sleep 3 && systemctl --user is-active openclaw-gateway.service' \
    | tail -1

  # Read the token inside the VM from the file that owns it, so it never
  # reaches argv, this host's shell history, or a log on either side.
  g 'set -a; . "$HOME/.config/agent-sandbox/discord.env" 2>/dev/null; set +a
     sed -i -E "/^#?DISCORD_BOT_TOKEN(_DISABLED)?=/d" "$HOME/.hermes/.env" 2>/dev/null
     if [ -n "${HERMES_DISCORD_BOT_TOKEN:-}" ]; then
       printf "DISCORD_BOT_TOKEN=%s\n" "$HERMES_DISCORD_BOT_TOKEN" >> "$HOME/.hermes/.env"
       echo "hermes token restored from discord.env"
     else
       echo "no HERMES_DISCORD_BOT_TOKEN in discord.env -- Hermes stays off"
     fi'
  g 'systemctl --user restart hermes-gateway.service && sleep 3 && systemctl --user is-active hermes-gateway.service' \
    | tail -1

  cat <<EOF

  Discord is back on. Check it, do not assume it:

      ./scripts/addon-discord.sh verify

  If the token was rotated while Discord was off, run \`install\` first so
  the new value reaches the VM -- this command restores what is already
  there.

EOF
}

# ===========================================================================
cmd_remove() {
  vm_running || fail "instance '$INSTANCE' is not running."
  step "Removing the add-on from $INSTANCE"

  if g 'grep -qi "discord" "$HOME/agent-bootstrap/setup.sh" 2>/dev/null'; then
    warn "~/agent-bootstrap/setup.sh mentions discord -- Pi put add-on work in the"
    warn "base deliverable, against its spec. Removing files will not stick."
  fi

  g '
    set -u
    openclaw config unset channels.discord >/dev/null 2>&1 || true
    rm -f "$HOME/.config/agent-sandbox/discord.env"
    rm -f "$HOME/agent-bootstrap/setup-discord.sh"
    rm -f "$HOME/agent-bootstrap/DISCORD-ADDON.md"
    rm -f "$HOME/.config/systemd/user/openclaw-gateway.service.d/discord.conf"
    sed -i "/^DISCORD_/d" "$HOME/.hermes/.env" 2>/dev/null || true
    # Take back the .profile block push_env added, so uninstall really
    # does stop exporting Discord tokens into every shell.
    sed -i "/^# >>> agent-sandbox discord env >>>$/,/^# <<< agent-sandbox discord env <<<$/d" \
      "$HOME/.profile" 2>/dev/null || true
    systemctl --user daemon-reload 2>/dev/null || true
    systemctl --user restart openclaw-gateway.service hermes-gateway.service 2>/dev/null || true
  ' || warn "some of the removal failed; check by hand."

  warn "The bindings Pi appended to openclaw.json are NOT removed here -- a
  binding for a channel that no longer exists is inert, and editing that
  array blind is how the Telegram routing gets destroyed. Check it:
  ./scripts/addon-discord.sh inventory"
  ok "removed"
}

# ===========================================================================
# trace -- what the gateways did with the last few minutes of Discord
# traffic. PLAN.md: "Tests must check the logs, not just the room."
#
# This exists because silence is ambiguous. An ambient agent is ALLOWED to
# read a message and not speak, so a quiet room proves nothing on its own:
# a filtered, denied, dropped, queued or failed message looks exactly the
# same from a chair in front of Discord. Run it right after a hand test.
# ===========================================================================
cmd_trace() {
  vm_running || fail "instance '$INSTANCE' is not running."
  local mins="${1:-15}"
  case "$mins" in ''|*[!0-9]*) fail "usage: trace [minutes]" ;; esac

  step "OpenClaw, last $mins minutes"
  # Name the file and the match count before printing anything. The first
  # version of this silently produced nothing, which reads as "the agents
  # saw no traffic" when it actually meant the pipeline was wrong -- the
  # exact failure AGENTS.md has a counter for. Say which file was read and
  # how many lines matched, so empty is distinguishable from broken.
  #
  # The newest log is found by mtime, not by composing today's date into a
  # filename: a VM in another timezone, or one that has not rolled its log
  # yet, makes that guess wrong and the guess fails silently.
  g "set -- \$(ls -t \$HOME/.openclaw/logs/openclaw-*.log 2>/dev/null | head -2)
     if [ -z \"\$1\" ]; then echo 'NO LOG FILE under ~/.openclaw/logs -- the trace is broken, not the system.'; exit 0; fi
     printf 'reading: %s\n' \"\$*\"
     n=\$(cat \"\$@\" 2>/dev/null | grep -icE 'discord' || true)
     printf 'lines mentioning discord: %s\n\n' \"\${n:-0}\"
     cat \"\$@\" 2>/dev/null \
       | grep -iE 'discord' \
       | tail -40 \
       | jq -Rr '(fromjson? // null) as \$j | if (\$j | type) == \"object\" then ((\$j.time // \$j.timestamp // \"\") + \" \" + (\$j.level // \"\") + \" \" + ((\$j.msg // \$j.message // \"\") | tostring)) else . end' 2>/dev/null \
       | sed -E 's/(token|Authorization)[\"=: ]+[A-Za-z0-9._-]+/\1=<redacted>/Ig'"

  # "skipping guild message" is the single most important line this tool
  # can show and the summary form throws its reason away. A dropped
  # message is the design's main failure mode, so dump these whole.
  step "OpenClaw: messages that were DROPPED, in full"
  g "set -- \$(ls -t \$HOME/.openclaw/logs/openclaw-*.log 2>/dev/null | head -2)
     [ -n \"\$1\" ] || exit 0
     cat \"\$@\" 2>/dev/null \
       | grep -iE 'skipping|skipped|ignored|denied|not allowed|blocked|loop' \
       | grep -iE 'discord|guild|mention' \
       | tail -12 \
       | sed -E 's/(token|Authorization)[\"=: ]+[A-Za-z0-9._-]+/\1=<redacted>/Ig'"

  step "Hermes, last $mins minutes"
  g "tail -400 \$HOME/.hermes/logs/gateway.log 2>/dev/null \
     | grep -iE 'discord' \
     | sed -E 's/(token|Authorization)[\"=: ]+[A-Za-z0-9._-]+/\1=<redacted>/Ig' \
     | tail -30"

  cat <<EOF

  ${B}Reading this:${Z} an inbound message that reached an agent and was answered
  leaves a trail on both sides. A message that was never admitted leaves a
  denial or nothing at all -- and nothing at all is the interesting case,
  because that is what a wrong allowlist, a wrong channel map or a missing
  intent looks like. A loop-guard mute names itself.

EOF
}

# ===========================================================================
case "${1:-}" in
  inventory) cmd_inventory ;;
  trace)     shift; cmd_trace "$@" ;;
  install)   shift; cmd_install "$@" ;;
  build)     cmd_build ;;
  verify)    shift; cmd_verify "$@" ;;
  off)       cmd_off ;;
  on)        cmd_on ;;
  remove)    cmd_remove ;;
  *)
    awk 'NR>2 && /^# -----/{exit} NR>2 && /^# /{sub(/^# ?/,""); print; next} NR>2 && /^#$/{print ""; next} NR>2 && !/^#/{exit}' "${BASH_SOURCE[0]}"
    exit 2 ;;
esac
