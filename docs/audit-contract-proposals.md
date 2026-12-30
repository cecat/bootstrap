# Remaining audit contract proposals — checkpoint 5

Proposal only; no staged specification, test or protected personality changes
are made by this document. These questions prevent claiming full reconciliation.

- **Retry counts — resolved:** root AGENTS limits supervisor retry to one;
  the add-on specs' three-failure rule governs Pi inside the VM. These are
  separate layers, now explicit in AGENTS; neither changes the other's budget.
  Preserve Pi guidance in its staged contract.
- **Doctor command:** Google/OpenClaw and Signal staged specs omit `--deep`
  while AGENTS/guides require `--lint --all --deep --json`. Propose an isolated
  spec correction after source/version review; no checker assertion change.
- **Personality recovery:** protected `docs/personality.md` says rebuild for
  more than a bad paragraph, while root guidance allows rebuild only at the
  owner's request. Propose a warning that preserves named/path evidence and
  requires owner decision; do not automatically rebuild or overwrite seeds.
- **Discord acceptance roster:** TESTS says seven messages but enumerates
  ten; fixed three-agent/model examples are not the configurable roster.
  Propose correcting the count and labelling examples, repeating human
  Telegram acceptance for every configured agent. Preserve named historical
  cases; no new automated verification checks.
- **Vendor update coverage:** updating page's joint heading supplies only
  a Hermes request. Add an OpenClaw-specific documented procedure only after
  supported-version source review; never infer commands from Hermes.

These are reviewable follow-ups, not evidence of runtime defects or waived
requirements. No scheduler, credentials, other agent tree or runtime state
was inspected. Charlie approves consequential behavior/contract changes.

## Review-supported narrow proposals

Gandalf advises the supervisor and Pi retry rules are separate layers; an
AGENTS clarification and Discord example-roster mapping now make that
explicit without rewriting staged stopping rules or test rows.

The serving installation's `openclaw doctor --help` confirms `--deep`
("Scan system services for extra gateway installs"). No doctor run occurred.
Propose adding it to the two staged commands in an isolated spec-only commit
for Charlie's approval, not altering verifier assertions.

For protected personality evidence, propose appending only:
"Rebuild is the owner's decision; it destroys each agent's memory and skills."
Do not replace the existing named/path incident evidence or execute a rebuild.

## Newly confirmed unfinished draft contract

The README correction does not settle the staged Google/OpenClaw spec:
`spec.md` still demands drafting with GOOGLE_ALLOW_SEND=no, while the
installer requests readonly Gmail authorization. `verify.sh` still prints
"the agent can draft, not send". Propose correcting the spec separately and
the verifier's explanatory text in its own explicitly owner-approved commit.
Do not alter assertions or claim this discrepancy is resolved by a README edit.

Missing historical references to check-frozen.sh and spark-handoff.md need
notes/labels, not invented replacement tools or deletion of dated records.
Script commentary remains its own approved trim/help-comparison plan unit.

## Checkpoint-7 approval boundary

A separate spec-only commit proposes replacing the impossible readonly/draft
requirement with the installer-supported no-draft/no-send contract.
Two executable-file explanatory passages remain unchanged until Charlie
explicitly approves their scope and separate commits:

- `addons/google-openclaw/install.sh` help currently promises drafts with no.
- `addons/google-openclaw/verify.sh` currently prints "can draft, not send".

Proposed wording: readonly authorization permits neither drafts nor sending;
draft-capable authorization can also send. Preserve every branch, assertion,
exit status and credential operation. Compare help extraction and shell syntax
statically; do not run installation or verifier to certify a prose correction.

Merged PR #6 already applied the two doctor flags, personality warning and
OpenClaw update guidance. Earlier proposal sections are historical, not pending
authorization for those now-merged documentation changes.
