# What belongs in this repo, and what does not

**Audience: an agent doing streamlining or housekeeping here.** Read this
before moving, merging, genericising or deleting anything. It exists
because the boundary it describes was never written down, so it was
never enforced, and you would otherwise have to guess — and both obvious
guesses are wrong.

## Three homes, not one

| Home | Holds | Tracked? |
|---|---|---|
| `cecat/bootstrap` (this repo) | the generic machinery: scripts, the spec Pi builds from, add-ons, docs | yes |
| `cecat/Skill-Share` (separate repo) | the agents' shared skills and ground rules | separate on purpose |
| `config/`, `local/`, `archive/` | secrets, IDs, the owner's own files | **no** — gitignored, checked at preflight |

Skill-Share is a different repo precisely because skills are
deployment-specific. Do not propose folding it in.

## The rule that is easy to get wrong

**A real agent's name in a dated incident is not bleed. Leave it.**

Every occurrence of `LuoJi`, `Gandalf`, `puma`, `cheetah` or `tiger` in
the *code* of this repo is inside a comment explaining why that code is
shaped the way it is:

```sh
# "LuoJi" against an id of "luoji". Dev never showed it because claw1
# and claw2 are already lower case
```

No code has a functional dependency on those names — verified
2026-12-30. **Keep it that way**, and keep the comments. They are dated
evidence, and their whole value is being specific: "an agent" teaches
nobody, "LuoJi, on 2026-12-09" can be checked. Genericising
`docs/gotchas.md` would destroy the one thing it is for. It has a
deletion rule in its own header instead — entries expire; they are not
anonymised.

The same applies to `addons/discord/LIMITATIONS.md`, `PLAN.md`,
`DESIGN-REVIEW.md` and `docs/personality.md`.

## What genuinely is bleed

- **Real IDs in a `*.example` file.** A template a cloner fills in must
  not carry the owner's server, channel or user IDs. One was fixed on
  2026-12-30 in `discord.env.example`; look for others.
- **Anything that would make a clone build a different system than the
  one described.** If a value only works here, it belongs in `config/`.

## The unlabelled middle, which is the structural issue

These are tracked, and they are the operational record of **one**
deployment rather than part of the product. Nobody decided that; it
accreted:

- `STATUS.md` — the owner's two checkouts, VM names, five agents, models
- `docs/ops-split.md` — the owner's dev/prod split
- `todo.md` — generic defects and deployment state, mixed together
- `COORDINATION.md`, `REVIEW-*.md`, `STREAMLINE.md` — recent, at the repo
  root, written by agents

**This is the thing worth fixing, and it is a labelling problem before it
is a deletion problem.** A clone needs to know which of these to read as
instructions and which to replace with its own. Proposing a convention —
a directory, a header, a naming rule — is in scope. Deleting the owner's
operational files is not: he runs on them.

## Constraints that are not yours to relax

- **Do not add verification checks.** On 2026-12-29 seventy checks passed
  while four bots were offline, and a human found it with one message.
  The standing decision is that the suite shrinks: do not add a check
  without deleting one, and prefer a human test from
  `addons/discord/TESTS.md`. Checks that assert the *shape* of config the
  installer just wrote are cost, not safety.
- **Never make a checker more forgiving than the thing that consumes the
  value.** That is how an outage hid behind a green suite. If a reader
  and its consumer disagree, the reader must be the strict one.
- **`jq`'s `//` is not a null-coalesce.** `false // "x"` is `"x"`. Every
  boolean here can legitimately be `false`. Use `has()`. This has now
  caused two wrong failures.
- **Do not reach into the VM.** Fix the spec or the script and re-run.
  A VM repaired by hand looks like success while the repo still produces
  the failure for the next person.
- **Do not commit anything from `config/`**, and do not print a value
  from it. An anchored `grep` with context lines leaked a live token on
  2026-12-30; rotate rather than redact if it happens.

## If you are unsure

Ask the owner rather than guessing, and say which of the three homes you
think a thing belongs in and why. A wrong move here is cheap to make and
expensive to find.
