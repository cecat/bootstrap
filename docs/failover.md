# Local model fallback

> **Off on the live VM since 2026-12-15.** vLLM held about 98 of the
> Spark's 121 GB for a fallback that had never been needed, and that
> memory is wanted for more agents. vLLM is stopped (restart policy
> `no`), the bridge unit disabled, both agents' fallback entries removed
> and `VLLM_*` blanked, which closes the sandbox route. Everything below
> still works if those values are set again; the suite skips the
> fallback checks while they are blank.

Remote models (Argo, through the host's tunnel) are primary. A local vLLM
model on the VM's host is the fallback, used only when the primary fails --
the tunnel down, Argo erroring. Without it, an Argo outage means both
agents stop answering: that is what happened on 2026-12-04/05, when the
fallback had never been wired up at all.

## The route

```
agent (VM) --> 192.168.5.2:8000 --> host 127.0.0.1:8000 --> socat --> vLLM container :8000
              (host loopback,       agents-vllm-bridge       (Docker network only,
               user-mode network)   in spark-ops             never published)
```

- **vLLM** runs from `spark-ops/substrate/vllm/docker-compose.yml`, which
  deliberately publishes no port.
- **The bridge** is `spark-ops/ops/bridges/agents-vllm-bridge.service`,
  running `vllm-bridge.sh`: it binds the host's loopback only, resolves
  the container's address at start, and restarts when it moves.
- **The sandbox** allows that one address and port beside the model
  gateway, in iptables (direct clients) and squid (Node proxies
  everything), from `/etc/agent-sandbox/model-fallback*`, which
  `install-config.sh` derives from `VLLM_BASE_URL`. No other host port
  opens; `verify.sh` still asserts :80 and :22 on the host are refused.
- **The agents** each use their own fallback setting -- Hermes
  `fallback_providers`, OpenClaw `agents.defaults.model.fallbacks` -- so
  a switch is reported as a switch. A router on the gateway port that
  quietly answered with another model would need no sandbox change, and
  would hide which model is answering; that is how both agents once ran
  on `gpt-4o` unnoticed.

## Setting it up

1. On the Spark: `systemctl --user enable --now agents-vllm-bridge`
   (unit symlinked from spark-ops, per its C-27).
2. In `config/agents.env`:
   `VLLM_BASE_URL="http://192.168.5.2:8000/v1"`,
   `VLLM_MODEL="Qwen/Qwen3-Coder-Next-FP8"`.
3. A VM created before this change needs `./scripts/upgrade-vm.sh` for
   the sandbox rules (it restarts the VM); a new one gets them at build.
4. `./bootstrap.sh` (or `install-config.sh`) pushes the route; Pi applies
   the agents' fallback settings (`spec/pi-target-state.md`, Fallback).
5. `./verify/verify.sh`: "local fallback model answers", "Hermes falls
   back to ...", "OpenClaw falls back to ...".

## Limits

- **Context.** The local model is served at 131,072 tokens; the primary
  takes 1,000,000. A long session that fails over may not fit.
- **Capability.** It is a smaller coding model. It keeps the agents
  answering; it is not Opus.
- **Memory.** vLLM takes ~98 GB of the Spark's 121 at
  `--gpu-memory-utilization 0.8`; a second VM does not fit beside it.

## Not yet proven

A real failover -- Argo unreachable, each agent answering on the local
model and completing a task that uses tools -- has not been run. Until it
has, the checks above prove the route and the configuration, not the
switch.
