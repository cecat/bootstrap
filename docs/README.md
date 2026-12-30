# Documentation authority map

**Checkpoint proposal — 2026-12-30, baseline `ffdeb985`.** This index labels
existing material; it does not move, delete or replace the owner's records.
Read [repo-boundaries.md](repo-boundaries.md) before housekeeping.

## A cloner's reading path

1. [README](../README.md): prerequisites, choices and human handoffs.
2. [AGENTS](../AGENTS.md): coding-agent supervision, permissions and build workflow.
   `CLAUDE.md` is the existing tracked symlink to this same file.
3. [Base specification](../spec/pi-target-state.md): the requirements Pi builds.
   The supervisor stages this file as Pi's `AGENTS.md`; host documentation
   links are not automatically delivered inside the VM.
4. The chosen add-on's README and spec: its installation, acceptance and recovery.
5. Existing [updating](updating.md), [Linux](linux.md), [personality](personality.md),
   [snapshots](snapshots.md), [tmux](tmux.md) and [gotchas](gotchas.md) pages as needed.

These documents are being reconciled. An older result or an owner's deployment
state is not evidence that a fresh clone of the current revision works.

## Classes and authority

| Class | Existing files | Audience and treatment |
|---|---|---|
| Product entry points | README, AGENTS / CLAUDE | Cloner and supervising coding agent; concise current workflow |
| Build contracts | `spec/pi-target-state.md`, add-on `spec.md` | Pi; preserve required settings, ordering and staged delivery |
| Optional integration instructions | add-on README files, Discord TESTS | Installer/supervisor and human tester; preserve separate credentials and acceptance paths |
| Reusable operations/support | updating, Linux, personality, snapshots, tmux, gotchas | Operator; retain applicable constraints and dated diagnostic evidence; personality/gotchas named evidence retained, do not genericise |
| Owner deployment records, mixed with reusable guidance | STATUS, ops-split, todo | Charlie's operational record; preserve in place, propose classification before editing content |
| This deployment's streamlining coordination and reviews | COORDINATION, STREAMLINE, REVIEW-* and streamline-ledger | Participants in this exercise; not instructions to a cloner or permission for other editors |
| Dated design/test evidence | original-brief, config-audit, MACOS-RESULT, MACOS-TEST, add-on PLAN / DESIGN-REVIEW / LIMITATIONS | Maintainer; inspect applicability, preserve specific evidence, do not read a dated rollout as current state |
| Experimental integration | Signal, failover | Consult their stated limitations; no claim of current runtime acceptance |

Some files contain more than one class. A proposed header or directory convention
must identify those sections without destroying the owner's runbook. No relocation
or deletion of live records is approved by this index. Gotchas retain their own
retirement rule; named incidents and explanatory code comments are not contamination.

## Three distinct homes

- **Bootstrap:** reusable machinery, specs, optional integration support and docs.
- **Skill-Share:** separate repository for deployment-specific shared skills and
  ground rules. Installing skill support does not automatically adopt root ground rules.
- **Owner-local state:** secrets, IDs and owner files in ignored `config/`, `local/`
  and `archive/`, plus agent-managed runtime state. Only documented examples and
  the existing config README belong in tracked config material. Never inspect or
  print local credential values during streamlining. The five add-on env examples
  and three config examples have a [named bleed-audit home](streamline-ledger.md#named-template-bleed-audit--pending); that audit is pending, not a checkpoint result.

Schedules need classification too. Generic scheduler configuration and credential
preflight guidance can be reusable integration requirements. The owner's actual
jobs, timing, delivery routes and run history are deployment state, not a base-build
roster. Tracked references include STATUS and Google/Discord documentation;
`scripts/diag-jobs.sh` is a diagnostic, not permission to inspect or change live jobs.
The documentation inventory does not establish the location of every installed job.

## Optional skill support

Both [Hermes Skill-Share](../addons/skill-share/README.md) and
[OpenClaw Skill-Share](../addons/skill-share-openclaw/README.md) are discoverable
here. Neither makes the separate Skill-Share content part of this bootstrap repo.

## Current review material

[Streamlining plan](../STREAMLINE.md), [coordination](../COORDINATION.md) and
[preservation ledger](streamline-ledger.md). Charlie owns consequential changes
and checkpoint approval. LuoJi alone edits this repository; Gandalf advises.
No runtime builds, scheduler/config changes or merge follow from this index.

## Retained entry-point evidence

[README baseline evidence](readme-baseline-evidence.md) and
[supervisor baseline evidence](agents-baseline-evidence.md) retain pre-edit
named incidents and dated results from `8f67677`. They are not the current
build instructions, and do not validate this revision.
