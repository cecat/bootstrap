# Shared skills for the Hermes agent

An **optional add-on**. The base build does not need it and is not
modified by it.

It gives the Hermes agent a git clone of a skills repo that other agents
share, at `~/skill-share` in the VM, loaded beside its own skills. Any
agent can improve any skill there. Which agent *runs* a skill is set by
the repo itself (in its `ASSIGNMENTS.md`), so moving a job between agents
means editing one line, not moving files.

## What the user does

1. Make the repo on GitHub, private is fine.
2. Make a **fine-grained token**: Settings → Developer settings →
   Personal access tokens → Fine-grained. Repository access: only that
   repo. Repository permissions: **Contents: Read and write**, nothing
   else.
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
