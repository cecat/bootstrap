# Shared skills for the Hermes agent

An **optional add-on**. The base build does not need it and is not
modified by it.

It gives the Hermes agent a git clone of a skills repo that other agents
share, at `~/skill-share` in the VM, loaded beside its own skills. Any
agent can improve any skill there. Which agent *runs* a skill is set by
the repo itself (in its `ASSIGNMENTS.md`), so moving a job between agents
means editing one line, not moving files.

## Scope and companion guide

This installs support for a **separate deployment-specific repository**,
not the owner's live jobs. Installing this does not load the Skill-Share
repo's root `GROUND-RULES.md`; see below for how an agent opts in. Keep account/credential
scope and human skill acceptance explicit; same-uid agents are not isolated.
See the [companion agent guide](../skill-share-openclaw/README.md). No runtime acceptance is
claimed by this documentation-only pass.

## What the user does

1. Make the repo on GitHub, private is fine.
2. Make a **fine-grained token**: Settings → Developer settings →
   Personal access tokens → Fine-grained. Repository access: only that
   repo. Repository permissions: **Contents: Read and write** and
   **Pull requests: Read and write**, nothing else. (Metadata turns
   itself on and says it is mandatory.) Make the repo *before* the
   token: a token cannot select a repository that does not exist yet,
   and the failure looks like a 403 on clone, not like a missing repo.
3. Type it into `config/github.env` with the repo's https URL. The
   coding agent creates the file from `github.env.example` the first time
   `install` runs, and stops until it is filled in.

## What the coding agent runs

```sh
./scripts/addon-skill-share.sh install   # credential, clone, Hermes setting, gateway restart
./scripts/addon-skill-share.sh verify    # read, push, no token in config, Hermes lists a shared skill, doctor
```

There is no Pi turn. The add-on does three deterministic things:

- **Stores the token for git, not for Hermes.** Hermes strips every
  `*_TOKEN` variable from its terminal and never passes `GITHUB_TOKEN`
  through (Hermes docs, "Giving a script a credential"). So the token goes
  into git's own credential store, `~/.config/git/skill-share-credentials`,
  mode 600, used for `https://github.com` only.
- **Clones the repo** as the agent user, through squid.
- **Installs `gh`** and logs it in, so the agent can work with pull
  requests. Hermes blocks a `curl` carrying an `Authorization` header
  built from a secret — `api.github.com` included — and strips
  `GH_TOKEN` and `GITHUB_TOKEN` from the terminal's children, so its
  docs point at `gh` reading the login it stores for itself. The
  binary is downloaded as the agent user, checksummed against the
  vendor's published list and only then installed as root; it is never
  piped.
- **Sets `skills.external_dirs`** to `~/skill-share/skills`. Hermes
  loads those skills like its own and edits them in place when it improves
  one. Its curator never archives or rewrites skills in external dirs,
  so shared skills do not disappear after 30 days the way agent-written
  ones do (Hermes docs, "External Skill Directories").

## Know this

- **Every agent in the VM can use the credential.** They share one uid.
  The token reaches only the shared repo, and sharing is the point, but do
  not widen its scope.
- **The repo's own `AGENTS.md` and its `meta/skill-share` skill tell the
  agent to pull first and push each change.** This add-on does not
  schedule pulls.
- **`remove`** clears the setting and the credential and keeps the clone,
  which may hold unpushed work.
- **`GROUND-RULES.md` is not loaded by installing this.** `external_dirs`
  loads *skills*; that file sits at the repo root. It reaches an agent
  only when the agent is told to read it — so after install, ask each
  agent to read `~/skill-share/GROUND-RULES.md` and copy the bullets it
  names into its own `SOUL.md`. That is also how a rule added to the file
  later reaches agents that already exist. See `docs/personality.md`.
