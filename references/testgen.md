# testgen / rpctestgen: generating and validating .io fixtures

testgen is the bridge between a running client and the committed test corpus. It
lives at `execution-apis/tools/testgen` (Go). The `rpctestgen` binary runs the
test cases against a real client and records `.io` fixtures into
`execution-apis/tests/`.

> Historical note: there was a standalone `lightclient/rpctestgen` repo. It is
> superseded — the copy inside `execution-apis/tools` is the one wired to the
> committed `tests/` corpus and to hive. Use only that one.

## Layout

```
execution-apis/tools/
  go.mod                 # Go module; depends on go-ethereum (the reference client)
  Makefile               # build / fill / test targets
  cmd/rpctestgen/        # the generator binary
  cmd/speccheck/         # the validator binary
  cmd/specgen/           # the spec compiler
  testgen/
    generators.go        # ALL test cases live here (MethodTests / Test structs)
    chain.go, utils.go   # chain helpers used by the cases
  chain/                 # the FIXED chain the fixtures are generated against (generated
                         # by hivechain in the hive repo — see hivechain.md)
    chain.rlp genesis.json accounts.json forkenv.json headfcu.json txinfo.json
```

## The Makefile targets

```sh
cd $EXECapis/tools
make build     # build rpctestgen, speccheck, specgen
make geth      # go build -o geth github.com/ethereum/go-ethereum/cmd/geth  (uses go.mod)
make fill      # = build geth, then: ./rpctestgen --bin ./geth -chain ./chain --out ../tests
```

`make fill` is the canonical way to (re)generate fixtures. It builds the geth
binary from whatever the module resolves, starts it on the fixed chain, runs
every test case, and writes `../tests/<method>/<case>.io`.

`rpctestgen` flags: `--bin <client>` `--chain <dir>` `--out <dir>`
`--tests <regex>` (generate only the methods whose name matches; it does not
match case names) `--client <type>`.

## Generate fixtures with YOUR modified client

`make fill` builds geth from the module's pinned version, which does **not**
contain your change. Point it at your local checkout with a `replace`:

```sh
cd $EXECapis/tools
go mod edit -replace github.com/ethereum/go-ethereum=$GETH
go mod tidy
make fill              # now builds YOUR geth and records its responses
```

- This `replace` uses an absolute local path — it is a **local dev artifact**.
  Do **not** commit it to the spec PR. (When the client change is merged, the
  proper change is a version bump of the go-ethereum dependency, not a replace.)
- If your local client is newer than the pinned one, `make fill` will also
  rewrite **unrelated** fixtures whose output drifted (classic example:
  `eth_simulateV1` error codes like `-32602` → `-38012`). Keep the diff focused:

  ```sh
  cd $EXECapis
  git status --short tests/                 # see what changed
  git diff -- tests/eth_simulateV1/         # inspect unrelated drift
  ```

  Remove only drift introduced by this fill. Preserve pre-existing edits.
  Restore a whole directory only when it was clean before the fill.

- A fill does not delete files. When you rename or remove a case, delete its
  `.io` file. Otherwise speccheck and Hive still run it.
- To regenerate just your method and avoid touching others, filter:
  `./tools/rpctestgen --bin ./tools/geth -chain ./tools/chain --out ./tests --tests 'eth_getStorageValues'`

## Determinism

Fixtures use the fixed chain in `tools/chain`. Reproducibility also depends on
the generator, reference client, and launch configuration. Record these inputs
and inspect output differences. `SpecOnly` cases can vary by client or configuration;
do not classify every changed byte as a regression.

The RPC gas cap is part of the launch configuration. When a request omits
`gas`, `eth_simulateV1` gives a call min(remaining block gas, remaining
request budget), where the budget is the cap; `eth_estimateGas` searches up to
the smallest of the block gas limit, the cap, and the transaction gas cap
(2^24, EIP-7825) where the fork applies it. `eth_call`,
`eth_createAccessList` and `debug_traceCall` use the cap in some clients and
min(cap, block gas limit) in others. With
ethereum/execution-apis#1073, `rpctestgen` sets one cap above the block gas limit
and passes it to Hive (see [hive.md](hive.md)). A case whose result
depends on the gas allowance, for example one that reads `GAS`, records the
gas of a trace, or compares a balance with gas × price, must set `gas`.

**Caveat — a fixture is only as correct as the client that generated it.** `make
fill` records whatever the reference client (go-ethereum) returns, so a geth bug
becomes the fixture's "expected" value and then every other client is graded
against it. The fixture is a *proxy* for the spec, not the spec. When authoring or
trusting a fixture, sanity-check the recorded value against the OpenRPC spec; if
geth produced something non-conformant, fix geth and regenerate rather than
canonizing the bug (see gotcha #0d).

## Adding a test case

Cases are Go in `tools/testgen/generators.go`. Each method has a `MethodTests`
var (e.g. `EthGetBalance`) holding a slice of `Test{Name, About, Run}`. The
`Run` func gets a `*T` with `t.rpc` (raw `*rpc.Client`), `t.eth`
(`*ethclient.Client`), `t.geth` (`*gethclient.Client`), and `t.chain`.

To test an **omitted** parameter, call the raw client with fewer args (the typed
clients always send the block, so use `t.rpc.CallContext`):

```go
{
    Name:  "get-balance-default-block",
    About: "retrieves an account balance with the block parameter omitted, which defaults to latest",
    Run: func(ctx context.Context, t *T) error {
        var got hexutil.Big
        if err := t.rpc.CallContext(ctx, &got, "eth_getBalance", emitContract); err != nil {
            return err   // note: NO block arg
        }
        want := t.chain.Balance(emitContract)
        if got.ToInt().Cmp(want) != 0 {
            return fmt.Errorf("unexpected balance (got %d want %d)", got.ToInt(), want)
        }
        return nil
    },
},
```

Build-check the package after editing (note: single-file LSP analysis may report
false "undefined: Chain/TxInfo" errors because helpers live in sibling files —
trust `go build`):

```sh
cd $EXECapis/tools && go build ./testgen/ && gofmt -w testgen/generators.go && go vet ./testgen/
```

## Adding a NEW method's tests from scratch

For a brand-new method (not just a case on an existing one):

1. Declare a new `MethodTests` var in `generators.go`:
   ```go
   var EthGetThing = MethodTests{
       "eth_getThing",
       []Test{{
           Name:  "get-thing",
           About: "returns the thing for an account",
           Run: func(ctx context.Context, t *T) error { /* ... */ return nil },
       }},
   }
   ```
2. **Register it in the `AllMethods` slice** (top of `generators.go`:
   `var AllMethods = []MethodTests{ EthBlockNumber, … }`). rpctestgen only
   discovers methods listed there — omit this and your tests silently never run
   and `tests/<method>/` is never created.
3. `make fill` then creates `tests/eth_getThing/<case>.io` automatically — the
   `--out` dir + the method name + each `Test.Name`. No `mkdir` needed; the
   `About` text becomes the `.io` comment header (hive's test description).
4. Set `SpecOnly: true` on a `Test` only when the spec lets the value vary by
   client or configuration (a gas estimate, a fee suggestion, free-text error
   text). A client that differs on a defined value has a bug; it is not a reason
   for `SpecOnly`. A `speconly` response skips the exact comparison and gets
   schema validation plus the test's validation script, if any. The recorded
   `<<` value becomes the reference that the script compares against.

   Generate committed `speconly` fixtures through testgen. The recorded response
   must be a real, schema-valid example. The generator can assert stable
   properties at fill time, but those assertions run only against the reference
   client. Put the checks that every client must pass in a validation script.
   Temporary survey or negative-test fixtures are separate from the committed corpus.

## Fixtures that change client state

A fixture that sends a transaction or commits a block changes what later
fixtures see. rpctestgen runs methods in `AllMethods` order and cases in slice
order. The runner replays files in directory-walk order (`filepath.Walk` in
`tools/iofile/load.go`: lexical by path). For a fixture that reads state which
another fixture changes, the two orders must agree, or the recorded response
depends on state that the replay has not produced yet. The method directory
name is fixed, so set the position in `AllMethods` and choose the case name to
make the lexical order equal the fill order. Check the neighbors that read
shared state such as the transaction pool.

## The .io fixture format

```
// free-text comment becomes the hive test description
// speconly:   <- marker: no exact comparison; schema validation plus the script, if any
>> {"jsonrpc":"2.0","id":1,"method":"eth_getBalance","params":["0x7dcd...df"]}
<< {"jsonrpc":"2.0","id":1,"result":"0x56"}
```

`>>` is a request, `<<` the recorded response. An omitted-param fixture simply
has fewer entries in `params`. hive replays these verbatim.

A line with only `--` starts an optional validation script. The rest of the
file is JavaScript.

## Validation scripts

Set `ValidationScript` on a `Test`, or call `t.SetValidationScript(src)` from
`Run` when the script needs values known only at fill time. rpctestgen writes it
after the `--` line. Keep the source in one Go constant or builder when several
tests share it, so every fixture gets the same check.

The script runs after the message exchange, in speccheck and in Hive. A thrown
exception fails the test. It sees:

- `messages[i].send`: the parsed request, for `>>` lines.
- `messages[i].expected`: the recorded response, for `<<` lines.
- `messages[i].response`: the server response, for `<<` lines. speccheck has no
  server, so it passes the recorded response here too.
- `openrpc.validate(pointer, value)` throws when `value` does not match the
  schema at `pointer` in `refs-openrpc.json`, e.g.
  `#/components/schemas/CallFrame`. `openrpc.isValid` returns a boolean.
- `console.log` output goes to the test log.

Patterns, strongest first:

- **Masked comparison:** for a `speconly` test, compare the full response with
  `expected`. Before the comparison, clear only the values that the spec leaves to
  the client. The script stays the same size as the fixture grows. Compare
  objects key by key, not with `JSON.stringify`, because key order varies by client.
- **Property check:** assert a bound when no exact value exists, e.g. a gas
  estimate above the intrinsic cost.
- **Schema branch:** when a result schema is an `anyOf` with a permissive
  branch, validate the specific component. Exact fixtures can use this too. It
  makes speccheck catch a fixture that no longer matches the schema.

Skip the result check when the recorded response is an error. `openrpc.validate`
throws on an undefined `result`. A script that loops over `messages` must
validate only the responses to the method it targets. A fixture can include a
helper call, such as a receipt lookup.

Test a comparison script in Go: load the fixture with `iofile.Load`, change one
value in the response, and call `RunScript`. A stub spec from `spec.LoadString`
with permissive components is enough when the test covers the comparison only.
Check that values the spec defines fail and that masked values pass.
