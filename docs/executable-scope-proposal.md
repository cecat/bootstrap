# Remaining executable-work scope — proposal only

Baseline: merged PR24, origin/main 39ee43b. No script edits or executions authorized by this proposal.

## Proposed approval bundle

1. Comment/help-only corrections in scripts/pi-session.sh, scripts/finish-build.sh and verifier header. Preserve dated mechanism evidence, no-VM-shell boundary, root/legacy-secret/portability caveats and physical fixed-line help extraction. Compare emitted help statically before and after; use bash -n, not executing these scripts. Clarify real verifier mode side effects; do not call them free or non-mutating when source shows model requests or setup.
2. scripts/check-telegram-tokens.sh diagnostic output: retain stdin transport, timeout, variable labels and exit statuses. Preserve the literal `REJECTED` and `UNREACHABLE` markers byte-identically: bootstrap.sh greps them to stop or warn. Preserve the complete `OK -- @username` success-line format byte-identically. Telegram rejection descriptions such as `Unauthorized` and `Not Found` are useful; print descriptions only from that short exact allowlist, otherwise print `rejected`. The exposure is raw curl output in the UNREACHABLE branch: print only its exit code or a bounded error class, never raw output. Output sanitization is executable behavior requiring explicit approval. Use synthetic fixtures with mocked curl and disposable env, not real credentials, requests or VM operations. Check exact marker/success-format preservation and bootstrap stop/warn behavior before implementation acceptance.
3. Fixed-1M verifier warming assertion and install-config Pi catalog: exclude from wording bundle. A message change cannot make alternate windows supported. Requires a separate model/window contract and implementation decision with evidence; do not weaken the assertion to manufacture a pass or infer Haiku capacity.

Unresolved PyPI-only rationale and broad delete-before-investigation advice need source-backed documentation clarification without sequencing, egress-policy or scheduler changes. No live jobs are inspected or removed.

Gandalf reviews the exact proposed scope before Charlie's approval. Each executable category gets its own commit; no runtime acceptance, capacity probe, fallback change or new verification checks implied.

## Goal assessment at merged PR24

Tracked Markdown: original ffdeb985, 41 files/10,356 lines; merged main, 50 files/10,761 lines. Net +405 lines (3.9%), not a total-size reduction. Symlink representation is counted as stored Git content, not duplicate target reading.
README/AGENTS: 797 -> 354 lines (-55.6%). Base spec: 940 -> 884 (-6.0%); intermediate 817 is not the current count. Three large add-on guides: 1,399 -> 1,267 (-9.4%). Six principal pages combined: 3,136 -> 2,505 (-20.1%). These are line-count reading proxies, not measured usability or runtime acceptance.
Consolidation PR24: -215 against ~1,000 lines of process material; about 21% there, about 2% of all tracked Markdown. Current seven retained process/evidence files total 829 lines; scopes differ from earlier inventory snapshots.

Assessment: strong entry-point and authority/contract improvement; modest spec/add-on compression; insufficient overall paperwork reduction. Unnecessary history was removed from the mandatory path, but reviewer material still creates distracting alternate status narratives. Preservation is defensible; readability is not established by static preservation alone. Further work should prioritize a single current disposition, concise authority/navigation and removing resolved review chatter—not additional status-only PRs or line quotas. Full semantic and runtime acceptance remains incomplete.
