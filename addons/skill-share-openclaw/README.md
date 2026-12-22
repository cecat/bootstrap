# Shared skills for the OpenClaw agents

An **optional add-on**. The base build does not need it and is not
modified by it. It is the OpenClaw half of `addons/skill-share`, which
does the same for the Hermes agent; install either, or both.

It gives every OpenClaw agent in the gateway one clone of a shared skills
repo, at `~/skill-share-openclaw` in the VM, loaded beside their own
skills. Any agent can improve any skill there. Which agent *runs* a skill
is set by the repo itself (in its `ASSIGNMENTS.md`), so moving a job
between agents means editing one line, not moving files.

## What the user does

1. Nothing, if the Hermes add-on is already installed — the repo exists
   and `SKILL_SHARE_REPO` is already in `config/github.env`.
2. Make a **second fine-grained token** on the same repo, so either agent
   can be revoked without the other: Settings → Developer settings →
   Personal access tokens → Fine-grained. Repository access: only that
   repo. Repository permissions: **Contents: Read and write**, nothing
   else. These agents do not open or merge pull requests, so they do not
   need the Pull requests permission.
3. Type it into `config/github.env` as `OPENCLAW_GITHUB_TOKEN`, in an
   editor, never into a chat. `install` stops with exit 2 until it is
   there and says so.

## What the coding agent runs

```sh
./scripts/addon-skill-share-openclaw.sh install   # credential, clone, OpenClaw setting, gateway restart
./scripts/addon-skill-share-openclaw.sh verify    # read, push, own token, OpenClaw lists a shared skill, doctor
./scripts/addon-skill-share-openclaw.sh remove    # undo it; the clone is kept
```

There is no Pi turn. The add-on does three deterministic things:

- **Stores the token in git's own credential store**,
  `~/.config/git/skill-share-openclaw-credentials`, mode 600, and
  configures it **repo-locally** so it is the only helper this clone uses.
- **Clones the repo** as the agent user, through squid.
- **Points OpenClaw at `~/skill-share-openclaw/skills`** via
  `skills.load.extraDirs`, then restarts `openclaw-gateway.service`.

`install` is idempotent: run it again to pull.

## Three decisions, and why

**One clone, not one per agent.** `skills.load.extraDirs` is
gateway-wide — OpenClaw's docs say "All agents using that config" — so a
clone per agent would mean listing each one and having every shared skill
appear *n* times under the same name, colliding in the precedence order.
`extraDirs` is also the lowest of the seven precedence levels, so an
agent's own same-named skill still wins.

**Separate from the Hermes clone.** That one does branch work for pull
requests; a checkout there would change files underneath whoever else is
reading them.

**git only, no `gh`.** `gh` is what opens and merges pull requests, and
that stays with the Hermes agent, which already has it. These agents read
shared skills and push to skills they own. Add `gh` here when an OpenClaw
agent has a real reason for it.

## The trap this add-on exists to avoid

A second token is only worth having if revoking it affects only one
agent, and git makes that easy to get wrong in a way that looks fine:

- `credential.helper` **accumulates**, global before local, so the Hermes
  helper answers first unless the list is reset. `gitcredentials`
  documents the cure: an empty-string helper "resets the helper list to
  empty".
- git does not only read helpers, it **writes**. After a successful
  authentication it calls `approve`, and *every* helper in the list stores
  the credential. So cloning or pulling before the local helper exists
  fills with the Hermes token and then hands it to our store, overwriting
  this agent's token with the other one.

That second one happened here on 2026-12-22, and nothing looked wrong:
both credential files were mode 600, both held a valid token, and every
push passed — as the Hermes agent. The installer now configures the
helper before any network git runs, passing it with `-c` for the clone,
which has no local config yet.

`verify` therefore asks git *which credential it would actually send*
(`git credential fill`) and compares it against both files, rather than
checking that two files exist. Comparison runs in the guest; only a
verdict leaves it.

## What is not automated

Ask an OpenClaw agent to use a shared skill, and watch it. A person doing
that during setup finds the problem while they are paying attention.
