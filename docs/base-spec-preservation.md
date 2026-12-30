# Base-spec preservation mapping — step 5

Baseline: merged PR #8 `aa9d0c7`. This maps prose edits, not runtime acceptance.
The spec remains staged in place; scripts/verifier and owner records unchanged.

## Rules pass

- Rule 1: public/private boundary, block reporting, unlock/iptables/allowlist
  prohibition preserved; root exemption and build/runtime sudo paragraphs unchanged.
- Rule 2: sender restriction preserved; enable-last and Hermes pre-start order
  unchanged, including adapter differences.
- Rule 3: hard prohibition heading restored after review, including killed-turn/
  lost-work consequence; all forbidden commands and timeout/log method retained.
- Rules 4–5: saved installers/SHA256 and exact secret paths/modes unchanged.
- Rules 6–7: exit/output evidence, negative-claim proof, explicit unverified
  status and stop-on-unresolved behavior retained.

Remaining sections require their own old-to-new comparison before completion.
No version/schema question is settled by prose shortening.

## OpenClaw first pass

Identity/id/workspace derivation, extra-agent naming, onboard-once guard and
auth cleanup commands retained. Secrets audit, token names, mode and heap
requirements unchanged. Memory provider/base URL/credential and installed-
schema lookup preserved; 2026-11-12 model/dimension evidence retained.
Dreaming schedule/promotion, silent-delivery caveat, list/remove/run sequence,
recreation timing and exact retired-authorization error preserved.
Compaction/schema and model-window questions untouched pending reconciliation.

## Hermes first pass

Credential precedence/path and completion without API-key flag retained.
Main pin/base-url and v0.23 argo-gateway/custom mechanism retained; dated
logs/measurements, warning contradictions, compression settings and all
output-budget incidents unchanged. Lifecycle prose retains auto_prune true,
retention 90, ended-only scope, multi-GB evidence; cron missed-slot false and
per-job exception; unauthorized DM ignore versus pair; curator 30-day/bundled
exemption; idle compaction 1800 and clock-refresh inference limitation.
Model/window/schema questions remain unresolved, not waived by these cuts.

## Service and identity pass

Service proxy requirements and exact config commands unchanged. Identity
path table, state-directory exclusions, workspace bootstrap files and
nondefault naming retained in a combined paragraph. Seed template unchanged;
write-once/content guard and injected-count evidence untouched. Hermes and
OpenClaw decoy paths, full-read restriction, four absolute substitutions,
swapped trees and 0600/same-uid noncontainment explanation retained.
Telegram/fallback and their unresolved validation questions unchanged.

## Hermes compression evidence pass

Threshold removal command/readback and legacy 60000 are retained, with
window-based formula and rejected 4096 threshold theory. Output block retains
Hermes source omission rationale, Argo default4096, all 2026-12-22 measurements
(4096 reasoning/zero output, two calls56s, cooldown60/300/900,640k session,
522 messages,21115/4392 tokens,16000 failure,32000/90s success, observed10000
ceiling), exact fallback symptom, extra_body/_forwards_max_tokens mechanism,
Opus5.5 HTTP400 and contrary8000 explicit-cap distinction. Config blocks unchanged.

## Review corrections

Gandalf reviewed `87ca13a` against `aa9d0c7`: settings/values/dates preserved.
Restored Rule 3 hard heading and killed-turn/work-loss consequence, Rule 2
reachable wording, silent forgetting symptom for unsearchable memory, and
pairing sender-access-only statement. Compatibility questions remain open.
This is a scoped first pass, not completion of step 5.

## Second pass — model routing and ownership

Baseline PR9 merge `7a9e19b`. Retained both API shapes, Pi/agent split,
openai-completions adapter, shell direct/fixed-port versus service routing,
proxy3128, both exact /v1 keys and dated405/200 measurement. Ownership
retains ownerAllowFrom versus ordinary allowFrom, provenance/quarantine
semantics, LuoJi 2026-12-09/2026.12.6 incident, exact untrusted-write rule,
untracked recovery alternatives and owner-review-first requirement.
No model/window/fallback/schema question resolved by these prose cuts.

## Second-pass review and further consolidation

Read-only helper reviewed c836b14 against7a9e19b. Restored VM_BASE_URL
bare-host definition, showing curl command/every-completion scope, exact
USER.md/MEMORY.md names, every-turn non-owner consequence, month-earlier
and silent incident details. Heap consolidation retains installer persistence,
status recommendation, unit/argv precedence, reload/restart/proc evidence,
2026-12-15 8→32GiB/3959/8192 and owner ceiling/no-swap. Stale-timeout
consolidation retains both90 keys, v0.23/custom-only block, runtime lookup,
120→1800/180→900/off defaults,192.168 applicability and30min/90s consequence.

## Section-by-section coverage supplement — step 9

Compared original ffdeb985 spec with the current in-place staged spec.
This is a coverage map, not consuming-version validation.

| Original section | Current retained home / obligations | Disposition |
|---|---|---|
| Opening | Same opening: setup.sh deliverable, fresh VM, all changes scripted, no ad hoc config, documentation and follow-software discrepancy report | Retained |
| Rules | Same seven rules: sandbox/root exception, sender ordering, finite commands, saved/checksummed installers, secrets, evidence and unresolved stop | Retained; hard headings restored |
| Preconditions | Same three-check table: bootstrap lockdown, direct models route, agents.env existence/0600; stop/not yours to fix | Unchanged |
| Model access | Same variable/default/override table, blank inheritance, shared aux, aliases, strict strings, /v1 routes and completion proof | Retained; selected-model/window/fallback contradictions open |
| Clock | Same IANA/timezone requirements and once-per-session stale-clock caveat, no workaround | Retained |
| OpenClaw | Same installer/onboard/identity, auth cleanup, SecretRefs/audit, permissions, heap, wizard corrections, compaction, memory/dreaming, Active Memory tests and final doctor | Retained; explicit dreaming runs-clean criterion restored; schema/test-scope questions open |
| More OpenClaw | Same creation/agentDir guards, effective per-agent settings/model, account SecretRefs/default migration/bindings, restrictive root policy, seeds and human tests | Unchanged |
| Hermes | Same route/credentials/adapter readiness, main/aux windows, compression budgets and evidence, task providers/background review, retention/timeouts/cron/DM/curator/idle rules | Retained; negative timeout findings and failed main-model fallback restored; contradictions open |
| Pi provider | Same leave-alone supervision file/id and destructive-rename evidence | Unchanged |
| Systemd proxy | Same env/drop-in/Node and managed config proxy, adapter-specific proxied proof | Unchanged |
| Personality | Same vendor-path table, content/write-once guard, injected proof, seed template/four substitutions and same-uid noncontainment | Retained; rename/seed ownership ambiguity open |
| Telegram | Same token behavior/validation, Hermes home/settings, SecretRefs/enable-last, ownership/quarantine incident and adapter account variables | Retained; argv-safe validation/fresh-build skip scope open |
| Fallback | Same conditional vars/primary preserved, narrow endpoint, per-vendor configuration and versioned evidence alternatives, oversized-session documentation requirement | Unchanged; effective inheritance/oversize behavior unresolved |
| Idempotence | Same guards/two runs/exit0/no changes/restarts/reinstalls and jq-e requirement | Unchanged |
| Completion | Same stop/no bot chat, versions/output/both runs/checksums/skips/policies/audit/getMe/discrepancies and rule6 claim check | Unchanged; automated Active Memory test scope unresolved |

Independent coverage review found no wholesale missing mandatory section.
The three literal evidence/acceptance losses identified above are restored.
Full coverage acceptance still cannot pass while inherited contracts disagree:
Hermes window/warning semantics; OpenClaw window/schema;
strict-model fallback; central secret-store versus vendor credentials; token
argv exposure; automated private tests versus no-agent-chat; fresh-build token
skip; seed rename
versus write-once ownership. Preserve these as open, not implied green results.

Hermes override/default and the background-review/vision task wording now
match their existing selection/exception rules. Independent source-consistency
review found no lost obligation; consuming-version/runtime validity remains untested.
