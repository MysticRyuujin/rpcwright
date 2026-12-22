# Per-client notes: handlers, registration, builds, and PR conventions

Use these paths and examples to locate the relevant client code. Confirm them
in the target revision before editing. Toolchain pins, CI rules, Dockerfiles,
and reported client limitations can change.

Inspect the selected Hive Dockerfile for the expected source directory and build
arguments. Use `dockerfile: local` where supported, or `dockerfile: git` with the
intended repository and revision. See [hive.md](hive.md).

## Per-client cheat sheet

| Client | Lang | RPC handlers | How a method is registered/exposed | Optional-param idiom | Build / run tests |
|---|---|---|---|---|---|
| go-ethereum | Go | `internal/ethapi/*.go` | **Automatic** — exported method on an API service struct (`eth_<method>` = lowercased name); only edit `backend.go` `GetAPIs()` for a *new service struct* | `*T` pointer trailing arg (nil = omitted) | `make geth` / `go test ./internal/ethapi/` |
| Erigon | Go | `rpc/jsonrpc/*.go` | **Add to `EthAPI` interface** (`eth_api.go`) + `APIImpl` method; exposed via `rpc.API` in `daemon.go` | `*rpc.BlockNumberOrHash` pointer | `make erigon` / `go test ./rpc/jsonrpc/...` |
| Nethermind | C# | `…/Modules/Eth/EthRpcModule.cs` | **Add to `IEthRpcModule` + `[JsonRpcMethod]`**; auto-registered; only touch `EthModuleFactory` for new ctor deps | nullable `T? x = null` | `dotnet build` / NUnit in `…JsonRpc.Test` |
| Reth | Rust | `crates/rpc/rpc-eth-api/src/core.rs` + helpers | **Add `#[method(name=…)]` to the `EthApiServer` trait** + impl; auto-registered via `into_rpc()` | `Option<BlockId>` (None→latest) | `cargo build` / `cargo test -p reth-rpc-eth-api` |
| Besu | Java | `…/jsonrpc/internal/methods/*.java` | **3 edits:** method class + `RpcMethod` enum + the methods *factory* (`EthJsonRpcMethods`) | `getOptionalParameter(i, …)` | `./gradlew installDist` / `./gradlew test` (JDK per build) |
| ethrex | Rust | `crates/networking/rpc/eth/*.rs` | **Add a `match` arm** in `rpc.rs` (`"eth_x" => XRequest::call(...)`) + an `RpcHandler` (parse/handle) | manual `params.len()` + `Option`-style default | `cargo build` / `cargo test -p ethrex-rpc` |
| Nimbus | Nim | `execution_chain/rpc/server_api.nim` | **Add a `proc`** inside the `server.rpc(EthJson):` block of `setupServerAPI`; the proc name is the method name | trailing `Opt[T]` (`blockTag.get(defaultTag)`) | `make nimbus_execution_client` / `tests/test_rpc.nim` |

**Registration takeaway:** geth/Erigon/Nethermind/Reth/Nimbus auto-expose a method once
it's on the API surface; **Besu and ethrex require an explicit registry/dispatch
entry** — forget it and the method is "method not found" even though the handler
compiles.

## Contribution checks

Read the target repository's instructions, PR template, and workflows first.
These examples identify checks to locate; they do not override current rules.

| Client | Check |
| --- | --- |
| go-ethereum | Package-prefixed title, affected tests, and any dependency on a spec proposal. |
| Erigon | RPC package tests, internal callers, and the configured rpc-tests revision. |
| Nethermind | PR template, release notes, regression tests, and module variants. |
| Reth | Conventional title, formatter, clippy, and affected crate tests. |
| Besu | DCO, current changelog sections, Spotless for Java, unit tests, and relevant BySpec scenarios. |
| ethrex | Allowed title types and scopes, Rust checks, and documentation for known test limitations. |

## go-ethereum — Go

- Handlers: `internal/ethapi/api.go` (backend: `internal/ethapi/backend.go`,
  `eth/api_backend.go`).
- Optional trailing param idiom: pointer type, default nil → latest. See
  `go-ethereum.md`.
- Build: `make geth`. Test: `go test ./internal/ethapi/`.
- hive local build: `clients/go-ethereum/Dockerfile.local` copies
  `clients/go-ethereum/go-ethereum/` and runs `make geth`. It caches `go.mod`/
  `go.sum` in a separate layer, so dependency downloads are reused across builds.

## Nethermind — C# / .NET

- Handlers: `src/Nethermind/Nethermind.JsonRpc/Modules/Eth/EthRpcModule.cs`
  (implementation) and `IEthRpcModule.cs` (interface + `[JsonRpcMethod]`
  attributes). Other namespaces follow `Modules/<Ns>/`.
- Optional param idiom: a **nullable parameter with a default** makes it
  optional, e.g. `BlockParameter? blockParameter = null`. A non-nullable
  `BlockParameter blockParameter` (no default) makes the param **mandatory**.
  The block resolution
  (`_blockFinder.SearchForHeader(blockParameter)`) already treats `null` as
  latest, so making the param nullable is usually the whole fix.
- Build: `dotnet build -c release` from `src/Nethermind/Nethermind.Runner`.
- hive local build: `clients/nethermind/Dockerfile.local` copies
  `clients/nethermind/nethermind/` and runs the dotnet build.
- Non-eth namespaces are gated by `EnabledModules` in `clients/nethermind/mkconfig.jq`
  (add `"Testing"` for `testing_*`), separate from `[JsonRpcMethod]` registration.
- **hive runs Nethermind in-memory by default** (`Init.UseMemDb: true`, hash-trie).
  Quirk: the `UseMemDb` setter *ignores its arg* and always forces `DiagnosticMode=MemDb`
  — `"UseMemDb": false` is a no-op; **remove** the key to get RocksDB. Matters for
  state-mutating methods: `testing_commitBlockV1` relies on the flat-DB snapshot bundle
  to persist committed state, which the in-mem/hash default never produces → a second
  commit fails (`MissingTrieNodeException`, or `Unable to gather snapshots` once flat is
  forced via `FlatDb.Enabled`+RocksDB). Confirm in log: `State backend: patricia|flat`.

When one client fails a single fixture in a family that otherwise passes, look
for the method whose parameter declaration differs from its siblings.

## Besu — Java

- Handlers: one class per method under
  `ethereum/api/src/main/java/org/hyperledger/besu/ethereum/api/jsonrpc/internal/methods/`
  — `EthGetBalance.java`, `EthGetCode.java`, `EthGetStorageAt.java`,
  `EthGetTransactionCount.java`, `EthGetProof.java`, `EthGetStorageValues.java`.
  Each extends `AbstractBlockParameterOrBlockHashMethod` and implements
  `blockParameterOrBlockHash(request)`.
- Besu parses parameters by index. `getRequiredParameter(i, T.class)` throws when
  the parameter is absent. `getOptionalParameter(i, T.class)` returns an
  `Optional`. For a block parameter that defaults to latest, use the base-class
  helper `blockParameterOrBlockHashWithLatestDefault(request, i)`.
- **Gotcha:** the client-visible error string is the `RpcErrorType` enum's static
  message (`INVALID_BLOCK_PARAMS` → "Invalid block param (block not found)"), not
  the `InvalidJsonRpcParameters` detail string in the method's catch block. Don't
  grep the source for the literal client-facing text — find it via `RpcErrorType`.
- Build: `./gradlew installDist` (output `build/install/besu/bin/besu`). The
  required JDK is in `gradle/gradle-daemon-jvm.properties`. An older JDK can fail
  with a toolchain error that does not name the Java version.
- Do not run two Gradle builds in one worktree at the same time. A test task can
  then report a failure with no failing test.
- hive: `clients/besu/` has `Dockerfile`, `Dockerfile.git`, `Dockerfile.local`.
  For `Dockerfile.git`, use `build_args: {github: <org/besu>, tag: <branch>}`.
  Check that its JDK matches the version that the branch requires. The upstream
  source is `besu-eth/besu`; the prebuilt image is `hyperledger/besu`.

## Erigon — Go

- Handlers: `rpc/jsonrpc/` (note: **not** `turbo/jsonrpc/` — Erigon relocated the
  RPC code). The state methods `GetBalance`, `GetTransactionCount`, `GetCode`,
  `GetStorageAt`, `GetStorageValues` are in `rpc/jsonrpc/eth_accounts.go`;
  `GetProof` is in `rpc/jsonrpc/eth_call.go`; the `EthAPI` **interface** is in
  `rpc/jsonrpc/eth_api.go`.
- Erigon has a near-identical copy of go-ethereum's `rpc` package
  (`rpc/json.go`), so the pointer rule for optional trailing parameters is the
  same as in geth.
- **Internal callers:** for a signature change, update the interface
  (`eth_api.go`), the implementation, the tests, and
  `rpc/contracts/direct_backend.go`. The compiler does not find these two:
  - `rpc/mcp/` calls methods by name over JSON-RPC and builds the arguments
    itself (`calls.go`, `resources.go`).
  - `cmd/rpcdaemon/health/interfaces.go` declares its own small `EthAPI`. A type
    assertion matches it, so a changed signature stops matching without an error.
- Build: `make erigon` (hive builds it with `BUILD_TAGS=nosqlite,noboltdb,nosilkworm`).
- hive: `clients/erigon/` has `Dockerfile`, `Dockerfile.git`, `Dockerfile.local`.
  If a source build fails on the Go version, compare the builder image with
  `go.mod`.

## Reth — Rust

- Handlers: the `EthApiServer` trait in `crates/rpc/rpc-eth-api/src/core.rs`;
  logic lives in helper traits under `crates/rpc/rpc-eth-api/src/helpers/`. A new
  method is `#[method(name = "...")]` on the trait plus an impl — jsonrpsee
  auto-registers it (`into_rpc()`), no manual wiring.
- Optional param idiom: a trailing `Option<T>` (e.g. `block_number:
  Option<BlockId>`). jsonrpsee treats a trailing `Option` as optional, so an
  omitted argument arrives as `None`, which resolves to latest via
  `block_id.unwrap_or_default()` / `state_at_block_id_or_latest` in
  `helpers/state.rs` (`BlockId::default()` is latest) — the Rust equivalent of
  geth's pointer-default and Besu's `getOptionalParameter(...).orElse(LATEST)`.
  A *required* `BlockId` is made optional by switching it to `Option<BlockId>`
  and defaulting `None` to latest.
- Build: `cargo build --release --bin reth`. Tests: `cargo test -p
  reth-rpc-eth-api` (trait-signature changes ripple to impls and tests).
- hive: `clients/reth/` (`Dockerfile`/`Dockerfile.git`/`Dockerfile.local`).
- **Behavior owned by a dependency.** EVM execution, call environment, tracers,
  and RPC types live in other repositories (for example revm, alloy-evm,
  revm-inspectors, alloy, and reth-core). When a divergence traces into one of
  them, open the fix there. To test it in reth, add a temporary
  `[patch.crates-io]` entry that points at the local checkout. Patch every crate
  of that repository that reth uses, or the build resolves two versions of one
  crate and reports confusing trait errors. Do not commit the patch entry.
- reth's build reads Git metadata for its version string (`vergen`). A copy
  from a worktree has none. If the hive `Dockerfile.local` build fails on it or
  reports a placeholder version, copy from a real clone.
- Historical surveys report pre-Byzantium raw receipts with a status byte where
  the contract requires a post-state root. Reproduce on the selected revision
  and unchanged baseline before classifying the failure. See [gotchas.md](gotchas.md).

## Nimbus — Nim

These notes match nimbus-eth1 revision 69eaa6ac.

- Handlers: `execution_chain/rpc/server_api.nim` for `eth_*`; `debug.nim` and
  `common.nim` in the same directory hold `debug_*` and `net_*`.
  `setupServerAPI` registers each method as a `proc` inside
  `server.rpc(EthJson):`. The proc name is the method name, so no separate
  registry exists.
- Optional parameter idiom: a trailing `Opt[T]`. The handler supplies the
  default, for example `blockTag.get(defaultTag)` where `defaultTag` is `latest`.
- Wire types and default JSON writers come from the `nim-web3` submodule, and
  the server from `nim-json-rpc` (both under `vendor/`). Nimbus adds its own
  writers in `execution_chain/rpc/rpc_types.nim`. For a field that serializes
  as `null` where the fixture omits it, check `rpc_types.nim` first, then the
  `nim-web3` writer.
- A handler that raises a plain exception gets the generic error envelope from
  `nim-json-rpc`, with the exception text in `data`. To return a specific code
  and no `data`, make the handler raise `ApplicationError`.
- Build: `make nimbus_execution_client`. After you change branches, run
  `git submodule update --init --recursive`; a stale nested submodule breaks the
  build.
- Tests: `tests/test_rpc.nim` calls methods through a real RPC client. It is
  part of `tests/all_tests.nim`. Read the Makefile for the current test target.
- hive: `clients/nimbus-el/` has `Dockerfile` and `Dockerfile.git` (no
  `Dockerfile.local`). To test a change, push the branch to a fork and use
  `dockerfile: git` with `build_args: {github: <you/nimbus-eth1>, tag: <branch>}`.

## ethrex — Rust

- Handlers: `crates/networking/rpc/eth/account.rs` — one struct + `RpcHandler`
  impl per method (`GetBalanceRequest`, `GetCodeRequest`, `GetStorageAtRequest`,
  `GetTransactionCountRequest`, `GetProofRequest`). Method dispatch is a
  `match` on the method name in `crates/networking/rpc/rpc.rs`
  (`"eth_getBalance" => GetBalanceRequest::call(...)`).
- **ethrex does not handle optional trailing parameters automatically.** Each
  `parse` checks `params.len()`. Accept both lengths, then parse the block with
  `params.get(idx)` and a default. Copy a sibling such as `GetBalanceRequest`.
- Build/test: cargo workspace; the RPC crate is `ethrex-rpc`. Run
  `cargo test -p ethrex-rpc --lib`.
- **Toolchain:** `rust-toolchain.toml` pins Rust, and `.tool-versions` can name a
  different version. A version-manager shim can then print an error and exit 0
  without running cargo. Confirm that `cargo --version` prints a version and that
  the test summary lists tests.
- hive: `clients/ethrex/` has `Dockerfile`, `Dockerfile.git`, and
  `Dockerfile.local`. To build from a fork, use `build_args: {github:
  <you/ethrex>, tag: <branch>}`; the `Dockerfile.git` `rust:latest` builder +
  ethrex's `rust-toolchain.toml` auto-fetches the pinned toolchain.
- ethrex does not import the standard chain. It rejects the pre-London blocks
  and stays at genesis, so `eth_blockNumber` returns `0x0` and most fixtures
  fail for that one cause. Do not count those failures as separate
  divergences. To test ethrex RPC behavior, generate a post-merge-only chain
  (see [hivechain.md](hivechain.md#a-post-merge-only-chain-for-a-client-that-cannot-import-early-forks)).
  Compare `eth_blockNumber` with the chain head first, and read the import log
  for the first rejected block; a later ethrex revision can remove this import
  failure. Omitted-block equivalence proves default selection only; it does not
  prove that the returned state is correct.

## General per-client checklist for any change

1. **Locate** the handler(s) and, for a new method, the registration point (cheat
   sheet above).
2. **Make the change** in that client's idioms — param optionality (pointer /
   nullable+default / `Option<>` / optional accessor), result type, error type,
   or a new handler + registration.
3. **Add/adjust the client's own tests** — a new test for new behavior, and fix
   any test asserting the *old* behavior. Grep for callers of a changed
   signature.
4. **Build AND run the client's tests** (definition of done) — and confirm the
   command actually ran (toolchain shims can no-op; see gotcha #10a).
5. **Point hive at your build** (`dockerfile: local` or `git` + fork branch) and
   run rpc-compat. If a value fixture fails, check whether the client fails the
   same call with an *explicit* block before assuming your change is the cause.
6. **Meet the repo's PR conventions/CI gates** (sign-off, changelog, formatting,
   conventional-commit title with required scope) before opening the PR.
