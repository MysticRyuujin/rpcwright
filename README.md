# rpcwright 🔧

> A *wright* is a maker — a shipwright builds ships, a playwright builds plays.
> A **rpcwright** builds (and proves) Ethereum JSON-RPC.

**rpcwright** is an [agent skill](https://agentskills.io) that teaches an AI agent
how to implement and conformance-test a change to the **Ethereum execution-layer
JSON-RPC API** — across the four repos that have to agree:

| repo | role |
| --- | --- |
| **the client** (go-ethereum, Nethermind, Besu, Erigon, Reth, ethrex, Nimbus) | implements the method |
| **execution-apis** | the OpenRPC spec (the contract) |
| **testgen / rpctestgen** | generates `.io` fixtures from a real client |
| **hive** (`rpc-compat`) | replays fixtures against every client |

The one-line behavior change is easy. The hard part is the build/test plumbing
and the dozen places a *silent* failure hides — a green hive run that executed
zero tests, a fixture that passes validation only because the param was still
"required", a harness quietly testing the upstream image instead of your change.
This skill encodes the exact commands and those gotchas so future sessions don't
rediscover them the slow way.

## What's inside

- [`SKILL.md`](SKILL.md): scope, reference selection, workflow, and validation requirements.
- [`references/go-ethereum.md`](references/go-ethereum.md) — build, test, RPC
  method & optional-parameter patterns, in-process RPC test harness.
- [`references/execution-apis.md`](references/execution-apis.md) — OpenRPC YAML,
  `specgen`/`openrpc.json`, `speccheck`, and the `required` semantics.
- [`references/testgen.md`](references/testgen.md) — `rpctestgen`, `make fill`,
  the `.io` format, generating fixtures with a *local* client, determinism.
- [`references/hive.md`](references/hive.md) — the `rpc-compat` simulator,
  local fixtures, building clients from source, client-files, the `--sim.limit`
  trap, reading results.
- [`references/clients.md`](references/clients.md): handler locations, registration,
  build examples, and contribution checks for seven clients.
- [`references/hivechain.md`](references/hivechain.md): chain generation, fork
  configuration, and special-purpose chains.
- [`references/tracers.md`](references/tracers.md): named-tracer schemas and validation.
- [`references/trace-namespace.md`](references/trace-namespace.md): the `trace_*`
  draft spec, decision ledger, and cross-client evidence (work in progress).
- [`references/review-and-merge.md`](references/review-and-merge.md): PR review,
  readiness checks, and merge steps.
- [`references/execution-specs.md`](references/execution-specs.md): how to get a
  reference result from the execution specs.
- [`references/gotchas.md`](references/gotchas.md) — the full catalog.

## Install

Claude Code and Codex can share one copy of `SKILL.md` and its references.
Each tool scans its own skill directories.

### Claude Code plugin (no clone)

```text
/plugin marketplace add MysticRyuujin/rpcwright
/plugin install rpcwright@rpcwright
```

Use `/rpcwright:rpcwright` for the plugin. Claude Code prefixes the skill
name with the plugin name.

### Manual installation

| tool | personal scope | repo scope | explicit call |
| --- | --- | --- | --- |
| Claude Code | `~/.claude/skills/` | `.claude/skills/` | `/rpcwright` |
| Codex | `~/.agents/skills/` | `.agents/skills/` | `$rpcwright` |

For a personal installation, clone the repository once and link it to each tool you use.
Run `git pull` in that checkout to update both tools.

```sh
git clone https://github.com/MysticRyuujin/rpcwright.git
mkdir -p ~/.claude/skills ~/.agents/skills
ln -s "$PWD/rpcwright" ~/.claude/skills/rpcwright   # Claude Code
ln -s "$PWD/rpcwright" ~/.agents/skills/rpcwright   # Codex
```

In this repository, `AGENTS.md`, `CLAUDE.md`, and `llms.txt` link to `SKILL.md`.
These links also let tools read the skill as project instructions.

### Select the skill in Codex

Choose `rpcwright` from `/skills` or include `$rpcwright` in your prompt.

```text
$rpcwright Review the new .io fixtures for eth_call.
```

By default, [Codex CLI](https://developers.openai.com/codex/skills/) lists
skill names and paths without descriptions. It can miss tasks that only match
the description.

For automatic selection, add this rule to the project's `AGENTS.md`.
Use `~/.codex/AGENTS.md` to apply it across projects.

```md
Load the `rpcwright` skill for changes, reviews, and tests of Ethereum
execution-layer JSON-RPC behavior. This includes execution-apis, Hive
`rpc-compat`, and `.io` fixtures. Do not load the skill for routine RPC calls
or Beacon API tasks.
```

## Scope

The skill covers changes and reviews across seven execution clients, execution-apis,
testgen, and Hive. Use only the stages required by the task.
Confirm paths, toolchain pins, and historical observations against the selected revisions.

## License

MIT — see [LICENSE](LICENSE).
