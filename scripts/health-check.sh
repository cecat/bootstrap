#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Are the agents healthy right now?
#
#   ./scripts/health-check.sh              everything
#   ./scripts/health-check.sh --since 7    look back 7 days instead of 2
#
# NOT the same question as verify.sh, and the difference is the point.
#
#   verify.sh   is the build correct?      config, sandbox, 60-odd assertions
#   this        is it WORKING?             logs and telemetry, last few days
#
# The distinction is not academic. Through the whole of the compression
# failure that filled the user's Telegram with "compression aborted"
# every few hours for weeks, verify.sh read 61 passed, 0 failed -- and it
# was right to. Every setting it asserted was present and correct. The
# failure was only visible in what the agents had actually DONE, which
# nothing read.
#
# So this reads outcomes, not settings. Every section below traces to
# something that really went wrong on this deployment; none is
# hypothetical coverage. In rough order of how much it has cost:
#
#   1. liveness        a dropped tunnel makes both agents mute with no error
#   2. compression     ~52s timeouts reported as "output token cap"
#   3. context fill    the overflow the user sees before anything else does
#   4. errors          whatever breaks next, which will not be on this list
#   5. disk            vendor: "multi-GB state.db within weeks"
#   6. did they answer the one failure every automated check has passed over
#
# Read-only. Prints counts and shapes, never message contents, never a
# credential, never a phone number.
# ---------------------------------------------------------------------------
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO"
# shellcheck source=scripts/lib-vm.sh
. "$REPO/scripts/lib-vm.sh"
VM="$(vm_instance)"
SINCE_DAYS=2

while [ $# -gt 0 ]; do
  case "$1" in
    --since) SINCE_DAYS="${2:-2}"; shift 2 ;;
    *) echo "usage: $0 [--since DAYS]" >&2; exit 2 ;;
  esac
done
case "$SINCE_DAYS" in ''|*[!0-9]*) echo "--since wants a number of days" >&2; exit 2 ;; esac

if [ -t 1 ]; then B=$'\033[1m'; R=$'\033[31m'; Y=$'\033[33m'; G=$'\033[32m'; Z=$'\033[0m'
else B=''; R=''; Y=''; G=''; Z=''; fi
step() { printf '\n%s== %s ==%s\n' "$B" "$*" "$Z"; }
ok()   { printf '  %sok%s    %s\n' "$G" "$Z" "$*"; }
warn() { printf '  %swarn%s  %s\n' "$Y" "$Z" "$*"; WARNED=$((WARNED+1)); }
bad()  { printf '  %sBAD%s   %s\n' "$R" "$Z" "$*"; PROBLEMS=$((PROBLEMS+1)); }
note() { printf '        %s\n' "$*"; }

PROBLEMS=0
WARNED=0
g() { limactl shell "$VM" -- bash -lc "$1" 2>/dev/null; }

# Filter by the TIMESTAMP IN THE LINE, not by file mtime. Two reasons,
# both found the hard way:
#
#   - a rotated agent.log.1 keeps the mtime of its rotation, so
#     `find -mtime -2` matches a file whose newest entry is weeks old;
#   - the live agent.log is older than the window at its head and newer
#     at its tail, so matching the FILE pulls in everything it contains.
#     "14 attempts in the last 2 days" was really 5 days' worth.
#
# Hermes writes "YYYY-MM-DD HH:MM:SS,mmm ..." at the start of every
# line, which sorts lexically, so a string compare is a date compare.
CUTOFF="$(date -u -d "-${SINCE_DAYS} days" '+%Y-%m-%d' 2>/dev/null \
          || date -u -v-"${SINCE_DAYS}"d '+%Y-%m-%d' 2>/dev/null)"
[ -n "$CUTOFF" ] || { echo "could not compute a cutoff date" >&2; exit 1; }

# ---------------------------------------------------------------------------
step "1. Is everything up?"

# Delegated rather than duplicated -- start-agents.sh already answers
# this, and two copies of a liveness check drift apart.
if ./scripts/start-agents.sh --check >/tmp/hc-live.txt 2>&1; then
  sed -n 's/^  ok    /  ok    /p' /tmp/hc-live.txt | head -6
else
  bad "something in the startup chain is down"
  grep -E '^\s+(down|warn)' /tmp/hc-live.txt | sed 's/^/      /' | head -6
  note "./scripts/start-agents.sh brings it back"
fi
rm -f /tmp/hc-live.txt

[ "$(limactl list --format '{{.Status}}' "$VM" 2>/dev/null | head -1)" = "Running" ] || {
  printf '\n  %sThe VM is not running; nothing below can be read.%s\n' "$R" "$Z"
  exit 1
}

# ---------------------------------------------------------------------------
step "2. Context compression, last $SINCE_DAYS days"

# The one that cost weeks. Read the attempt telemetry, not the config:
# an aborted attempt means the context never shrank, so the next one is
# bigger, and the user eventually gets "the model may stop responding".
comp="$(g "grep -h 'compression_attempt' ~/.hermes/logs/agent.log 2>/dev/null \
          | awk -v c='$CUTOFF' '\$0 >= c' | tail -200")"

if [ -z "$comp" ]; then
  ok "no compression attempts in the window (a quiet agent is fine)"
else
  printf '%s\n' "$comp" | python3 -c "
import json,sys,re,collections
rows=[]
for line in sys.stdin:
    m=re.search(r'(\{.*\})\s*\$', line)
    if m:
        try: rows.append(json.loads(m.group(1)))
        except Exception: pass
if not rows:
    print('  warn  could not parse the telemetry'); raise SystemExit
tot=len(rows)
bad_=[r for r in rows if r.get('commit_status') not in ('committed',)]
cls=collections.Counter(r.get('failure_class') for r in bad_)
durs=[r.get('summary_generation_ms') or 0 for r in bad_]
print('  %d attempts, %d committed, %d not' % (tot, tot-len(bad_), len(bad_)))
# Recency matters more than the total. A window that straddles a fix is
# mostly history, and reporting old failures as current sends someone to
# debug a solved problem -- so say explicitly whether the RECENT runs are
# healthy. 'tail' here is the most recent attempts, in log order.
tail=rows[-5:]
tail_bad=[r for r in tail if r.get('commit_status') not in ('committed',)]
if bad_ and not tail_bad:
    print('        the last %d attempts ALL COMMITTED -- the failures above are older' % len(tail))
elif tail_bad:
    print('        %d of the last %d did not commit' % (len(tail_bad), len(tail)))
if bad_:
    for c,n in cls.most_common(4):
        print('        %-28s x%d' % (c, n))
    if durs and max(durs) > 0:
        lo,hi=min(d for d in durs if d),max(durs)
        print('        failed attempts took %.0f-%.0fs' % (lo/1000, hi/1000))
        if hi and (hi-lo) < 15000 and lo > 30000:
            print('        >>> durations cluster: that is a TIMEOUT, not a token cap.')
            print('        >>> check auxiliary.compression.no_progress_timeout')
# a 'successful' compaction that grew the context is still a failure
grew=[r for r in rows if (r.get('tokens_reclaimed') or 0) < 0]
if grew:
    print('        %d attempt(s) RECLAIMED NOTHING (context grew)' % len(grew))
" 2>/dev/null || warn "could not parse compression telemetry"

  # Judge on the most recent attempts, not the whole window. Otherwise a
  # fix applied an hour ago still reads BAD for days and the signal is
  # useless exactly when someone is checking whether their fix worked.
  #
  # Tolerate both spacings: Hermes writes "commit_status":"aborted" with
  # no space, and matching the pretty-printed form instead silently
  # counts zero -- which reads as "healthy" and is the worst possible
  # way for this check to be wrong.
  recent_bad="$(printf '%s\n' "$comp" | tail -5 | grep -c '"commit_status": *"aborted"' || true)"
  nbad="$(printf '%s\n' "$comp" | grep -c '"commit_status": *"aborted"' || true)"
  if [ "${recent_bad:-0}" -gt 0 ]; then
    bad "$recent_bad of the last 5 compression attempts aborted -- context is not being reclaimed"
    note "./scripts/diag-compression.sh for the full picture"
  elif [ "${nbad:-0}" -gt 0 ]; then
    ok "the recent attempts all committed (${nbad} older failure(s) in the window)"
  else
    ok "every compression attempt committed"
  fi
fi

# ---------------------------------------------------------------------------
step "3. Context window and fill"

# What the gateway RESOLVED, not what the config says. The pin is
# silently discarded when model.base_url is unset, and the config reads
# back the pinned value either way -- so the log is the only truth.
ctx="$(g "grep -h 'Model context warmed' ~/.hermes/logs/*.log 2>/dev/null | tail -1")"
case "$ctx" in
  *"(config)"*) ok "window: $(printf '%s' "$ctx" | grep -oE '[0-9]+ tokens \(config\)')" ;;
  *"(detected)"*)
    warn "window: $(printf '%s' "$ctx" | grep -oE '[0-9]+ tokens \(detected\)') -- the pin was discarded"
    note "set model.base_url as well as model.context_length" ;;
  "") warn "no 'Model context warmed' line yet" ;;
  *)  warn "$(printf '%s' "$ctx" | cut -c1-100)" ;;
esac

# The user's actual symptom arrives as this warning, so look for it.
over="$(g "awk -v c='$CUTOFF' '\$0 >= c' ~/.hermes/logs/agent.log 2>/dev/null \
          | grep -ho 'over the compression threshold[^\"]*' | tail -1")"
[ -n "$over" ] && { bad "the agent has warned the user about its own context"; note "$(printf '%s' "$over" | cut -c1-110)"; } \
               || ok "no context-overflow warnings reached the user"

# ---------------------------------------------------------------------------
step "4. Errors, last $SINCE_DAYS days"

errs="$(g "awk -v c='$CUTOFF' '\$0 >= c' ~/.hermes/logs/errors.log 2>/dev/null | wc -l")"
errs="$(printf '%s' "${errs:-0}" | tr -dc '0-9')"
if [ "${errs:-0}" -eq 0 ]; then
  ok "errors.log is empty"
else
  warn "${errs} line(s) in errors.log"
  g "awk -v c='$CUTOFF' '\$0 >= c' ~/.hermes/logs/errors.log 2>/dev/null \
     | grep -ho '[A-Za-z.]*Error[^\"]\{0,40\}' | sort | uniq -c | sort -rn | head -4" \
    | sed 's/^/        /'
fi

# Telegram dropping and reconnecting is the shape that precedes a mute
# agent, and it does not reach errors.log.
recon="$(g "awk -v c='$CUTOFF' '\$0 >= c' ~/.hermes/logs/errors.log 2>/dev/null \
           | grep -ci 'Telegram network error, scheduling reconnect'")"
recon="$(printf '%s' "${recon:-0}" | tr -dc '0-9')"
[ "${recon:-0}" -gt 20 ] && warn "${recon} Telegram reconnects -- the channel is flapping" \
                         || ok "Telegram connection is stable (${recon:-0} reconnects)"

# ---------------------------------------------------------------------------
step "5. Disk"

# Vendor's own words about auto_prune: "multi-GB files within weeks were
# reported on gateway + cron installs" -- which is exactly this setup.
db="$(g 'du -m ~/.hermes/state.db 2>/dev/null | cut -f1' | tr -dc '0-9')"
if [ -n "$db" ]; then
  [ "$db" -gt 2000 ] && bad "state.db is ${db} MB" \
    || { [ "$db" -gt 500 ] && warn "state.db is ${db} MB and growing" || ok "state.db: ${db} MB"; }
fi
free="$(g "df -Pm / 2>/dev/null | awk 'NR==2{print \$4}'" | tr -dc '0-9')"
if [ -n "$free" ]; then
  [ "$free" -lt 3000 ] && bad "${free} MB free in the VM" || ok "${free} MB free in the VM"
fi

# ---------------------------------------------------------------------------
step "6. Have the agents actually answered anyone?"

# The known false green. On 2026-11-04 verify.sh read 37 passed, 0 failed
# with one agent completely mute, which is why README's manual check is
# load-bearing. This does not replace it -- it only reports whether
# anything has happened, so silence is visible rather than assumed.
# agent.log ONLY, never agent.log*. A rotated file keeps the mtime of
# the moment it was rotated, so `find -mtime` happily matches a weeks-old
# agent.log.1 and `tail -1` reports ITS last entry as the most recent
# call. Not hypothetical: this read "last model call 2026-11-27" while
# the user was mid-conversation with the agent, because agent.log.1 had
# been rotated on the 27th. A health check that calls a live agent dead
# is worse than no check -- the user corrected it from memory.
last="$(g "grep -h 'API call #' ~/.hermes/logs/agent.log 2>/dev/null | tail -1 | grep -oE '^[0-9-]+ [0-9:]+'")"
if [ -n "$last" ]; then
  # Age, not just a timestamp. "2026-12-04 11:15" means nothing at a
  # glance; "18 min ago" is the answer to the question being asked.
  age_min="$(g "python3 -c \"
import datetime
try:
    t=datetime.datetime.strptime('$last','%Y-%m-%d %H:%M:%S')
    print(int((datetime.datetime.now()-t).total_seconds()//60))
except Exception: print(-1)
\"" | tr -dc '0-9-')"
  if [ "${age_min:--1}" -lt 0 ]; then
    ok "last model call: $last"
  elif [ "$age_min" -lt 1440 ]; then
    ok "last model call: $last (${age_min} min ago)"
  else
    warn "last model call: $last ($((age_min/1440)) days ago)"
  fi
  note "a model call is not a reply to a human -- message each bot to be sure"
else
  warn "no model calls in the live log"
fi

# ---------------------------------------------------------------------------
step "Verdict"

if [ "$PROBLEMS" -eq 0 ] && [ "$WARNED" -eq 0 ]; then
  printf '  %sHealthy.%s Nothing in the logs or telemetry needs you.\n' "$G" "$Z"
elif [ "$PROBLEMS" -eq 0 ]; then
  printf '  %s%d thing(s) worth a look%s, nothing broken.\n' "$Y" "$WARNED" "$Z"
else
  printf '  %s%d problem(s)%s and %d warning(s).\n' "$R" "$PROBLEMS" "$Z" "$WARNED"
fi

cat <<EOF

  This reads outcomes. For whether the BUILD is right -- config, sandbox,
  real completions -- that is a different question:

      ./verify/verify.sh --models

EOF
[ "$PROBLEMS" -eq 0 ]
