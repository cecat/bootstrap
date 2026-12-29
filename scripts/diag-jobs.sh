#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# What scheduled work exists, where does its output go, and where could a
# standing instruction live that both vendors would honour?
#
#   ./scripts/diag-jobs.sh [instance]
#
# Asked because on 2026-12-28 four of Gandalf's morning jobs failed on an
# unreachable Google and the owner heard nothing. Gandalf had the error --
# it quoted "No route to host" when asked hours later -- and wrote its
# output to disk, where only it could see it. The question is not whether
# the agent knew. It is why knowing reached nobody.
#
# Two things have to be established before anything is changed:
#   1. what the jobs actually are, and what delivery target each has;
#   2. where a standing rule ("tell someone when you are blocked") can be
#      written so that it survives a rebuild and applies to BOTH vendors.
#
# (2) is the hard half. spec/pi-target-state.md is explicit that SOUL.md,
# AGENTS.md and the rest of the bootstrap set are SEEDS -- "once written,
# the file belongs to the agent and its user, and your script must never
# touch it again". So the obvious home is closed, and a rule copied into
# every skill is N copies that drift. This dumps the config surfaces that
# might hold it instead.
#
# READ-ONLY, and deliberately NEVER root -- same reasoning as diag-node.sh.
# Safe to point at the live instance. Do not "improve" this with vm_root.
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

printf '%sScheduled work and standing-instruction surfaces: %s%s\n' "$B" "$VM" "$Z"

# ---------------------------------------------------------------------------
section "Hermes -- the jobs themselves"
g 'hermes cron list 2>&1 | head -40'

section "Hermes -- delivery target per job (text list above is authoritative)"
# `deliver: local` is the answer to "why did nobody hear": output is
# written under ~/.hermes/cron/output/ and goes nowhere else.
g 'hermes cron list --json 2>/dev/null \
   | jq -r "(.jobs // .) | if type==\"array\" then .[] else . end
            | [(.id // .name // \"?\"), (.schedule // \"?\"),
               (.deliver // \"UNSET\"), (.failure_deliver // \"UNSET\"),
               (.last_status // \"?\"), ((.failure_streak // 0)|tostring)]
            | @tsv" 2>&1 | head -40'
printf '\n(id / schedule / deliver / failure_deliver / last_status / streak)\n'

section "Hermes -- did yesterday's runs record as FAILED or as OK?"
# The crux. An agent that finishes its turn explaining it could not reach
# Google is recorded as a SUCCESSFUL run unless it led with
# [CRON_FAILURE]. A successful run raises no alert, which is exactly the
# silence being investigated.
g 'hermes cron runs --limit 20 2>&1 | head -30'

section "Hermes -- open incidents and fleet health"
g 'hermes cron incidents 2>&1 | head -20'
g 'hermes cron doctor 2>&1 | tail -15'

# ---------------------------------------------------------------------------
section "OpenClaw -- does it schedule anything, and how"
# The protocol has to cover four OpenClaw agents too. Find the surface
# before designing against it.
g 'openclaw --help 2>&1 | grep -iE "cron|schedul|job|task|timer" | head -20
   echo "-- subcommand help, if one exists --"
   for c in cron schedule jobs task; do
     openclaw "$c" --help >/dev/null 2>&1 && { echo "### openclaw $c"; openclaw "$c" --help 2>&1 | head -25; }
   done'

section "OpenClaw -- any scheduled entries in config"
g 'jq -r "{cron: (.cron // \"unset\"), schedules: (.schedules // \"unset\"), jobs: (.jobs // \"unset\")} | tostring" ~/.openclaw/openclaw.json 2>&1'

# ---------------------------------------------------------------------------
section "Where a standing instruction could live -- Hermes"
# Looking for a config-level prompt surface, i.e. one this repo may write
# and rewrite, as opposed to SOUL.md which it may only seed once.
g 'for k in system_prompt instructions agent.instructions agent.system_prompt \
            prompt.append prompt.extra discord.channel_prompts; do
     v="$(hermes config get "$k" 2>/dev/null | tr -d "\r" | tail -1)"
     printf "%-28s %s\n" "$k" "${v:-<not a key / unset>}"
   done'
printf '\nSeeded-once files (NOT ours to maintain -- listed to rule them out):\n'
g 'ls -l --time-style=long-iso ~/.hermes/SOUL.md ~/.hermes/AGENTS.md 2>&1 | head -4'

section "Where a standing instruction could live -- OpenClaw"
g 'openclaw config schema 2>/dev/null \
   | jq -r "[paths(scalars) | join(\".\")] | map(select(test(\"systemPrompt|instructions|prompt\";\"i\"))) | unique | .[]" 2>&1 | head -25'
printf '\nPer-agent workspace files (seeded once, agent-owned):\n'
g 'for d in $(jq -r "(.agents.entries // {}) | to_entries[] | .key" ~/.openclaw/openclaw.json 2>/dev/null); do
     w="$(openclaw config get agents.entries.$d.workspace 2>/dev/null | tr -d "\r" | tail -1)"
     [ -n "$w" ] || w="$HOME/.openclaw/workspace-$d"
     printf "%-10s %s  %s\n" "$d" "$w" "$(ls "$w"/AGENTS.md "$w"/SOUL.md 2>/dev/null | tr "\n" " ")"
   done'

printf '\n## END OF DIAG\n'
