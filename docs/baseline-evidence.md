# Entry-point baseline evidence — 2026-12-30

Evidence retained from `8f67677`, not current instructions or validation of
checkpoint 2. Full original text is in the immutable baseline; owner records,
gotchas and personality evidence remain in place. Sources at paragraph ends.

- **Installer model default (date unspecified):** both agents silently ran
  `argo:gpt-4o` for weeks while verification passed. Lesson: report actual
  per-agent models and apply selections from the repository configuration.
  https://github.com/cecat/bootstrap/blob/8f67677/README.md
- **2026-10-31:** every automated check passed while one agent could not fetch
  the web; a network outage also killed two SSH-host builds. Lesson: retain
  human message/web acceptance and durable host execution.
  https://github.com/cecat/bootstrap/blob/8f67677/README.md
- **2026-11-04:** verification read 37 passed, 0 failed while an agent was
  mute on Telegram. Polling/configuration is not the human round-trip.
  https://github.com/cecat/bootstrap/blob/8f67677/README.md
- **Snapshot losses (dates unspecified):** Lima twice lost snapshots it had
  confirmed. Lesson: do not offer snapshots as a rebuild safety net.
  https://github.com/cecat/bootstrap/blob/8f67677/README.md
- **2026-10-08–12-15:** WebSearch returned empty envelopes on 74 consecutive
  calls. Argo accepted server-side tool shapes but did not execute them;
  `server_tool_use: null` and capability probes exposed the silent failure.
  Lesson: two empty results require reporting/checking the tool.
  https://github.com/cecat/bootstrap/blob/8f67677/AGENTS.md
- **2026-12-18:** Claude Code 2.1.352 / newer-model retest explicitly rejected
  `web_search_20250305` with 400; which change made failure loud was not
  isolated. The earlier host's Tavily workaround is not a clone prerequisite.
  https://github.com/cecat/bootstrap/blob/8f67677/AGENTS.md
- **2026-11-06 / 12-18:** four wrong config-token guesses and eleven model
  probes respectively preceded reading decisive vendor documentation.
  Lesson: name/read documentation before experiments, not afterward.
  https://github.com/cecat/bootstrap/blob/8f67677/AGENTS.md
- **2026-10-30:** five supervisor theories were wrong before Pi found the
  cause in one turn. Pi also over-claimed unmatched guards, inactive channel
  branches and an agent never renamed. Lesson: compare claims with actions,
  and verify the checker before assuming the builder is wrong.
  https://github.com/cecat/bootstrap/blob/8f67677/AGENTS.md
- **2026-11-09:** four configuration defects survived a 41-check suite and
  surfaced as odd behavior; doctors exposed them. Lesson: post-add-on doctor
  evidence is parsed output, not merely exit status or an earlier clean run.
  https://github.com/cecat/bootstrap/blob/8f67677/AGENTS.md
- **2026-11-16 status:** Linux arm64 fresh build reported 63 passed, 0 failed,
  real completions and lockdown across reboot; another fresh build was owed.
  Earlier Linux arm64 DGX Spark/QEMU+KVM account reported 39 checks passed,
  zero failures and both human web round-trips, with no Pi retries/pushbacks.
  These are distinct dated historical tallies, not current acceptance.
  https://github.com/cecat/bootstrap/blob/8f67677/README.md
- **2026-11-04/05 macOS arm64:** Darwin 25.6.0, Lima 2.2.1 / Apple
  Virtualization.framework: 39 passed, 1 failed, 2 skipped; the baseline
  described the failure as a checker defect. Human web round-trips passed.
  Two BSD/GNU portability fixes and three Pi pushbacks were recorded. Spark
  rerun: 37 passed, 1 failed, 3 skipped, matching main then; merged `abf09e7`.
  https://github.com/cecat/bootstrap/blob/8f67677/README.md
- **Permission asymmetry (dates unspecified):** rebuild/reboot wrappers had
  been unattended while direct Lima deletion/stop was denied; the general
  VM shell was approval-gated, not denied, because a broad deny would beat
  named read-only allows. Lesson: prose and approval matcher are distinct.
  Two hand-repaired VM incidents destroyed reproducibility evidence.
  https://github.com/cecat/bootstrap/blob/8f67677/AGENTS.md
- **Before 2026-11-14:** the model exception matched every port on the host
  address rather than one fixed port. Lesson: preserve the narrow exception.
  https://github.com/cecat/bootstrap/blob/8f67677/README.md

Detailed named identity/path incidents remain in `docs/personality.md`;
expired gotchas use their own rule, not this page's selection policy.
