#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Why is Hermes failing to compress its context?
#
#   ./scripts/diag-compression.sh [instance]      (default instance: agents)
#
# The symptom the user sees is three Telegram messages in a row:
#
#   "Compressing context -- your message is queued..."
#   "Compression aborted: ... summary was truncated (finish_reason=length)
#    ... (provider=custom model=argo:claude-5.5-opus)"
#   "Compression refused: the generated summary would have GROWN the
#    conversation instead of shrinking it."
#
# All three are one failure. The gateway caps generation at 4096 output
# tokens when the client sends no max_tokens, and Hermes sends none to a
# custom OpenAI-compatible endpoint. A summary that does not fit in 4096
# is truncated, so compression aborts, the context keeps growing, and the
# next attempt is larger still. The third message is the same summary
# arriving incomplete-but-long.
#
# verify.sh already asserts the two settings that prevent this
# (compression.threshold_tokens and auxiliary.compression.model) and they
# PASS. So the interesting question is not what the config says -- it is
# why the failure names the MAIN model when the config names the cheap
# one. The vendor documents exactly that divergence:
#
#   "When a routed auxiliary.<task> block cannot be resolved (unknown
#    provider, missing endpoint or credentials), the task runs on the main
#    model and Hermes says so ... hermes doctor resolves every routed
#    auxiliary.<task> block through the same resolver and reports the ones
#    that fail."
#
# A model with no provider beside it is the documented way to get an
# unresolvable block -- the default is `auto`, not the gateway. That is
# a setting verify.sh never checks, because it only reads the model.
#
# So this script reads BOTH halves of every auxiliary block, asks the
# vendor's own resolver what it thinks, and -- most importantly -- reads
# the compression telemetry, which records what actually ran rather than
# what was configured. Telemetry beat inference here once before
# (docs/config-audit-2026-11-09.md): the audit's arithmetic was right and
# its premise was wrong.
#
# Read-only. Prints no message contents, no credentials, and no tokens.
# ---------------------------------------------------------------------------
set -uo pipefail

# shellcheck source=scripts/lib-vm.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib-vm.sh"
VM="${1:-$(vm_instance)}"
g() { limactl shell "$VM" -- bash -lc "$1" 2>&1; }

if [ -t 1 ]; then B=$'\033[1m'; Y=$'\033[33m'; Z=$'\033[0m'
else B=''; Y=''; Z=''; fi
say() { printf '\n%s== %s ==%s\n' "$B" "$*" "$Z"; }

[ "$(limactl list --format '{{.Status}}' "$VM" 2>/dev/null | head -1 || true)" = "Running" ] \
  || { echo "instance '$VM' is not running." >&2; exit 1; }

# ---------------------------------------------------------------------------
say "What the config says"

# Both halves of each block. A model with no provider resolves through
# `auto`, which is the documented route to a silent fallback.
for k in compression title_generation approval background_review vision; do
  m="$(g "hermes config get auxiliary.$k.model 2>/dev/null | tr -d '\r' | tail -1")"
  p="$(g "hermes config get auxiliary.$k.provider 2>/dev/null | tr -d '\r' | tail -1")"
  case "$m" in *rror*|*nknown*|"") m="(unset)" ;; esac
  case "$p" in *rror*|*nknown*|"") p="${Y}(unset -> auto)${Z}" ;; esac
  printf '  %-20s model=%-28s provider=%s\n' "$k" "$m" "$p"
done

printf '\n'
for k in model.default model.provider compression.threshold_tokens \
         compression.idle_compact_after_seconds; do
  v="$(g "hermes config get $k 2>/dev/null | tr -d '\r' | tail -1")"
  case "$v" in *rror*|*nknown*|"") v="(unset)" ;; esac
  printf '  %-42s %s\n' "$k" "$v"
done

# ---------------------------------------------------------------------------
say "What the vendor's own resolver says"

# Per the docs, `hermes doctor` resolves every routed auxiliary block and
# reports the ones that fail. That is the authoritative answer to "will
# this actually run where I told it to", and it is NOT what verify.sh
# asks. Its exit code is useless (1 whenever any optional integration is
# absent), so the output is what counts.
doc="$(g 'hermes doctor 2>&1')"
printf '%s\n' "$doc" | grep -iE 'auxiliar|compress|resolv|fell back|falling back|main model' \
  | head -20 || true
printf '%s\n' "$doc" | grep -iE 'auxiliar|compress|resolv|main model' >/dev/null 2>&1 \
  || printf '  (doctor said nothing about auxiliary routing)\n'

# ---------------------------------------------------------------------------
say "What actually ran -- compression telemetry"

# The record of real attempts. main_context_limit is the field that
# decided the 2026-11-09 investigation: the calculation everyone trusted
# assumed a 128K window and the real value was 200K.
g 'ls -t ~/.hermes/logs/*.log ~/.hermes/*.log 2>/dev/null | head -3' \
  | sed 's/^/  log: /'

printf '\n  last 12 compression events:\n'
g "grep -hiE 'compress|compaction' \$(ls -t ~/.hermes/logs/*.log 2>/dev/null | head -3) 2>/dev/null \
   | grep -oE '[0-9-]{10}[T ][0-9:]{8}|summary_truncated|finish_reason=length|aborted|refused|committed|would have grown|main_context_limit[=: ]*[0-9]+|effective_threshold[=: ]*[0-9]+|provider=[a-z]+|model=[A-Za-z0-9.:_-]+' \
   | tail -40" | sed 's/^/    /'

printf '\n  every attempt, one row each -- the fields that decide the outcome:\n'
g "grep -h 'compression_attempt' ~/.hermes/logs/agent.log 2>/dev/null | tail -30" \
  | python3 -c "
import json,sys,re
rows=[]
for line in sys.stdin:
    m=re.search(r'(\{.*\})\s*\$', line)
    if not m: continue
    try: rows.append(json.loads(m.group(1)))
    except Exception: pass
if not rows:
    print('    (no compression_attempt telemetry found)')
else:
    h='%-9s %-26s %-22s %9s %9s %8s %9s'
    print('    '+h % ('status','failure_class','method','in_chars','aux_promp','gen_ms','reclaimed'))
    for d in rows:
        print('    '+h % (
            str(d.get('commit_status')), str(d.get('failure_class'))[:26],
            str(d.get('method'))[:22], str(d.get('summary_input_chars')),
            str(d.get('aux_prompt_tokens')), str(d.get('summary_generation_ms')),
            str(d.get('tokens_reclaimed'))))
" 2>/dev/null || printf '    (could not parse telemetry)\n'

printf '\n  failure classes seen, with counts:\n'
g "grep -hoiE 'summary_truncated[a-z_]*|summary_would_grow[a-z_]*|compression_[a-z_]+|compaction_[a-z_]+' \
   \$(ls -t ~/.hermes/logs/*.log 2>/dev/null | head -5) 2>/dev/null | sort | uniq -c | sort -rn | head" \
  | sed 's/^/    /'

# ---------------------------------------------------------------------------
say "Session size -- is anything being pruned?"

# A session that never ends is never pruned, and compression that never
# succeeds means the context only grows. Both show up here.
for k in sessions.auto_prune sessions.retention_days; do
  v="$(g "hermes config get $k 2>/dev/null | tr -d '\r' | tail -1")"
  case "$v" in *rror*|*nknown*|"") v="${Y}(unset)${Z}" ;; esac
  printf '  %-30s %s\n' "$k" "$v"
done
printf '  %-30s %s\n' "state.db size" \
  "$(g 'du -h ~/.hermes/state.db 2>/dev/null | cut -f1' | tr -d '\r')"

printf '\n  sessions, newest first (message counts only, no contents):\n'
g 'hermes sessions list --json 2>/dev/null \
   | jq -r "(.sessions // .)[:8][] | \"    \(.id // .session_id // \"?\")  msgs=\(.message_count // .messages // \"?\")  ended=\(.ended_at // .ended // \"no\")\"" 2>/dev/null' \
  || printf '    (could not read the session list)\n'

# ---------------------------------------------------------------------------
say "The cap itself"

cat <<EOF
  The 4096 ceiling is the root constraint and no Hermes setting changes
  it: the gateway applies it whenever the client sends no max_tokens,
  and Hermes deliberately sends none to a custom OpenAI-compatible
  endpoint ("their server defaults apply").

  So the fix is always to make the summary SMALLER, never to ask for a
  bigger output:
    - compression.threshold_tokens low enough that each summary fits
    - auxiliary.compression.model on a cheap model that is actually
      REACHED -- which needs auxiliary.compression.provider set too

  If the telemetry above names the main model while the config names the
  cheap one, the provider is the thing to fix, not the model.
EOF
