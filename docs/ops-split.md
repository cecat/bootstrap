# The live system and the dev repo, kept apart

*Planned 2026-11-18, done by 2026-12-04, written down as done 2026-12-07.*

## Why

The same checkout used to be both the repo that evolves and the tool that
drives the VM the owner depends on. A `git pull` there changed
`verify.sh`, `install-config.sh` and the add-on installers under live
agents with months of memory, before anything had tested the new versions.

## How it is laid out now (on the Spark)

| Checkout | Pinned to | `config/instance` | VM | Config |
|---|---|---|---|---|
| `~/agents` | a tag (`v0.11.5`) | `agents` | `agents`, LuoJi, puma, cheetah, tiger (OpenClaw) and Gandalf (Hermes) | the real one: live bot tokens, Google, `admin-secret` |
| `~/code/bootstrap` | `main` | `agents-dev` | `agents-dev`, built per test and deleted after | its own, with `admin-secret-agents-dev` |

The live checkout is never on `main`. Changes are built and verified on
`agents-dev` first.

## Which VM a script acts on

Every script resolves the instance through `vm_instance()` in
`scripts/lib-vm.sh`, in this order:

1. an explicit instance argument, where the script takes one;
2. `AGENTS_VM`, for a one-off;
3. `config/instance`, the durable answer for this checkout;
4. `agents`, so a fresh clone behaves as it always did.

`config/instance` is gitignored, so it never travels with a clone. A
malformed value falls back to `agents` rather than guessing.

This used to be `AGENTS_VM` alone, and that was dangerous.
`bootstrap.sh --rebuild` deletes the instance it resolves and that
instance's admin secret, so one shell in the dev checkout without the
variable would have destroyed production and the only key back into it.
`--rebuild` now also prints what it is about to destroy and makes you
type the instance name to confirm.

## Admin secrets

The secret for each instance is `config/admin-secret-<instance>`. There is
one exception, and it matters: a VM built before the split holds the hash
of the plain `config/admin-secret`, and a locked VM cannot have that hash
replaced. So an existing `config/admin-secret` is adopted as is, and never
renamed or regenerated. That is why `~/agents` still has the plain name.
Back that file up. Losing it means a rebuild.

## Promoting a change

1. In `~/code/bootstrap`, build and verify the change against `agents-dev`.
2. Tag the commit that passed (`v0.10`, …) and push the tag. The Spark
   cannot reach GitHub itself, so this goes through the Mac.
3. In `~/agents`: `git fetch --tags && git checkout <tag>`, run whatever
   installer the change needs, then `./verify/verify.sh`.

The live system only ever moves to a commit that has passed somewhere
else first.

## The sharp edges

- **Dev needs its own Telegram bots.** Telegram allows one long-poll per
  bot token. A dev `agents.env` carrying LuoJi's or Gandalf's token
  silently takes over their connection, and `verify.sh` can read green on
  both VMs while it happens. Use two @BotFather bots that only dev ever
  uses.
- **`agents` is 32 GiB (`VM_MEMORY`) and vLLM is retired**, so a dev VM
  fits beside it. Still treat `agents-dev` as spin-up-per-test.
- **`docs/` and `todo.md` in `~/agents` describe its tag, not `main`.**
  That is correct; read the current ones in the dev checkout.

## Current state (2026-12-15)

- `agents-dev` was built from scratch on 2026-12-07, passed, proved
  `setup.sh` idempotent, and was deleted on 2026-12-11 once `v0.10` was
  promoted. There is no standing dev VM. `~/code/bootstrap` keeps its
  `config/` so the next test build needs only `./bootstrap.sh`.
- `~/agents` is at `v0.11.5` (2026-12-15): fallback removed and vLLM
  stopped (`docs/failover.md`, spark-ops `substrate/vllm/RETIRED.md`),
  VM grown to 32 GiB with `upgrade-vm.sh`, OpenClaw heap 8192, and three
  more OpenClaw agents (puma, cheetah, tiger) in LuoJi's gateway, all
  four answering on Telegram. Puma and Cheetah reuse the old dev bots,
  so a dev VM needs new ones. Suite 72/1/4; the one failure is the
  upstream Hermes npm advisory.
- Deleting the VM by hand: `limactl delete` is denied to the coding
  agent, so the owner runs it. Over ssh, quote the path
  (`ssh spark-ts '~/.local/bin/limactl delete -f agents-dev'`): a plain
  ssh command lacks the login PATH, and an unquoted `~` expands on the Mac.
