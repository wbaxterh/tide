---
id: verification
title: Verification
description: Every correctness claim Tide makes, how it is checked, and how strong the check is.
---

Tide borrows its verification approach from
[Selûne](https://github.com/CharlesHoskinson/selune): state each claim, attach
evidence, and never report a check stronger than it is.

Everything on this page runs in `scripts/gate.sh`, locally and in CI.

## Obligations

| Claim | Method | Strength | Evidence |
|---|---|---|---|
| A digit that `can_place` accepts appears nowhere in its row, column or box | `moon prove` with Z3 | **proved** | `examples/sudoku/rules`, 5 goals |
| Sudoku array reads stay inside the 81 cells | `moon prove` | **proved** | same package |
| Patches rebuild the next tree | 2,000 random tree pairs per run | **tested** | `tide_test.mbt` |
| Identical trees produce no patches | same random run | **tested** | `tide_test.mbt` |
| An event never reaches a node the user did not see | Quint model, 20,000 random traces | **simulated** | `spec/protocol.qnt`, module `versioned` |
| The renderer never applies a patch to the wrong screen | same model | **simulated** | invariant `intact` |
| The core refuses an event from an older screen | unit test | **tested** | `tide_test.mbt` |
| The core behaves as the model says, step for step | 200 model traces per run, replayed on the Wasm core | **tested** | `scripts/replay.mjs` |
| Generated puzzles have exactly one solution | solver count in tests | **tested** | `examples/sudoku/sudoku_test.mbt` |
| A full game reaches "Solved" | scripted play through the runtime | **tested** | same file |

Strength words, weakest to strongest: **tested** (examples pass),
**simulated** (random traces of a model), **proved** (a solver discharged every
goal for all inputs).

## Proofs

The Sudoku rules are a proof-enabled package. Contracts sit next to the code:

```moonbit
pub fn find_in_row(board : FixedArray[Int], row : Int, digit : Int) -> Int? where {
  proof_require: is_board(board),
  proof_require: in_nine(row),
  proof_ensure: result => row_search_ok(board, row, digit, result),
} {
  ...
}
```

Predicates live in `rules.mbtp`. `moon prove` translates both to Why3 and Z3
discharges the goals in about two seconds.

The prover was checked against a deliberate bug: a loop that stops one column
early fails with a timeout on the postcondition.

## Protocol model

`spec/protocol.qnt` models the core, the renderer and the patches in flight
between them. It has two instances:

| Module | Version check | `routed` invariant |
|---|---|---|
| `versioned` | on, as built | holds |
| `unversioned` | off | fails in two steps |

The gate requires the second one to fail. A model that cannot see the bug it
guards against is not evidence.

The gate also requires three states to be reachable in `versioned`, because an
invariant that never meets its case holds for no reason:

| State | Meaning | Invariant it keeps honest |
|---|---|---|
| `lateTap` | the renderer is behind and the user can still tap | `routed` |
| `queued` | two patch batches are in flight at once | `intact` |
| `caughtUp` | the wire has drained after at least one change | `settled` |

### Replay against the code

A model says nothing about code it is not tied to. So the gate asks Quint for
200 traces of `versioned` and `scripts/replay.mjs` performs each one on the
real core: the Sudoku app built as Wasm, driven through `handle`, the same
function a native host calls. The script plays the renderer and the phone.

| Model step | What the replay does |
|---|---|
| `tap` | taps a node on the screen the renderer has drawn, with that screen's version |
| `push` | fires a stream the app is listening to |
| `deliver` | applies the oldest patch batch in flight to the renderer's tree |

After every step the core's version, the shown version, the batches in flight
and the two failure flags must equal the model's. A tap the model refuses must
come back `stale`. Whenever nothing is in flight the renderer's tree must
equal the core's, which is stronger than the model's `settled`.

Two guards keep the replay honest. It fails if the traces never produced a
refused tap, an accepted tap, a push, a delivery or a settled screen. And the
trace that breaks `unversioned` is replayed too and must be rejected: there
the model accepts a late tap and the core refuses it.

## What is not verified

- **The proofs cover the rules package only.** The core uses growable arrays,
  maps and closures, which `moon prove` does not support yet, so the core is
  tested, not proved.
- **Proof integers are unbounded.** Overflow is not modeled. Sudoku indexes
  stay under 81, so this does not bite here.
- **The model is simulated, not exhaustively checked.** Exhaustive checking
  needs Apalache and a JVM, which the gate does not install yet.
- **Calls and streams are not in the model.** The Quint model covers events and patches
  only. Calls to native modules and their answers are tested, not modeled.
- **The model is tied to the code by test, not by proof.** The replay covers
  200 random traces per run, one app and the Wasm build. It shows the runtime
  agreed with the model on those traces, not that it always will.
- **The trust base** is Z3, Why3 and MoonBit's translation to Why3.
- **Not adopted from Selûne:** the MARS obligation compiler, Lean proofs, and
  sandboxed worktree cells. The table above is kept by hand.

## Running it

```sh
scripts/gate.sh
```

Tool versions are pinned in `toolchain.lock`: MoonBit, Z3 and Quint.
