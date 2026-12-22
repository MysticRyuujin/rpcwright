# execution-specs: get a reference result

The execution specs (EELS) are the first authority for EVM behavior, gas, and
fork rules. Use them when clients disagree or a rule is unclear. They do not
implement JSON-RPC. They cannot decide a default parameter, an error code, or an
output format.

## Read the rule

Clone `ethereum/execution-specs`. Each fork is a complete copy under
`src/ethereum/forks/<fork>/`. The default branch is the fork in development, so
record the commit. To find what a fork changed, compare two fork directories:

```sh
git diff --no-index src/ethereum/forks/osaka/vm/gas.py src/ethereum/forks/amsterdam/vm/gas.py
```

## Run one transaction with a trace

These commands match revision 1921418. Check `--help` in the selected revision.

```sh
uv sync
mkdir -p out
uv run ethereum-spec-evm t8n --state.fork Osaka --state.chainid 1 \
  --input.alloc alloc.json --input.env env.json --input.txs txs.json \
  --trace --output.basedir out --output.result result.json --output.alloc alloc.json
```

`alloc.json` is the state before the transaction:

```json
{"0xa94f5374fce5edbc8e2a8697c15331677e6ebf0b": {"balance": "0x3635c9adc5dea00000", "nonce": "0x0"},
 "0x00000000000000000000000000000000000000aa": {"balance": "0x0", "nonce": "0x1", "code": "0x6001600055600054fe"}}
```

`txs.json` holds unsigned transactions. The key below is a public test key for the
funded account above:

```json
[{"type": "0x0", "chainId": "0x1", "nonce": "0x0", "gasPrice": "0x7", "gas": "0x186a0",
  "to": "0x00000000000000000000000000000000000000aa", "value": "0x0", "input": "0x",
  "secretKey": "0x45a915e4d060149eb4365960e6a7a45f334393093061116b197e3240065ff2d8"}]
```

`env.json` is the block context. `slotNumber` is an Amsterdam field; Osaka accepts
the same file:

```json
{"currentCoinbase": "0x0000000000000000000000000000000000000000", "currentGasLimit": "0x3938700",
 "currentNumber": "0x1", "currentTimestamp": "0x3e8", "currentRandom": "0x0", "currentDifficulty": "0x0",
 "currentBaseFee": "0x7", "currentExcessBlobGas": "0x0", "slotNumber": "0x1",
 "parentBeaconBlockRoot": "0x0000000000000000000000000000000000000000000000000000000000000000",
 "blockHashes": {"0": "0x0000000000000000000000000000000000000000000000000000000000000000"},
 "withdrawals": [], "ommers": []}
```

- Omit `v`, `r`, and `s`. If they are present, the tool ignores `secretKey` and
  validates the given signature. Placeholder zeros fail with `bad v`.
- The command can exit 0 when a transaction is rejected. Read `rejected` in
  `result.json` first. A rejected transaction has no trace file.
- The trace is `out/trace-<index>-<hash>.jsonl`, one step on each line.
- Use a new output directory for each run. The tool deletes the earlier results
  and traces in the directory before it starts.
- Run the same input on both sides of a fork. With this input, `SSTORE` succeeds
  on Osaka and runs out of gas on Amsterdam.

## Use the result

- Compare the behavior, not the format. EELS trace labels such as `InvalidOpcode`
  are not the names that the RPC spec requires.
- Report the commit, the fork, and the input with the result.
- Confirm that a valid chain can reach the state before you call a difference a
  consensus bug.
