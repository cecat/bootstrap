# Remaining audit contract proposals — checkpoint 5

Proposal only; no staged specification, test or protected personality changes
are made by this document. These questions prevent claiming full reconciliation.

- **Retry counts:** root AGENTS limits supervisor retry to one; three add-on
  Pi specs refer to three failures. Decide whether these are separate layers
  or align them. Preserve explicit Pi guidance in the staged contract; a
  host-only link cannot change what Pi receives.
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
