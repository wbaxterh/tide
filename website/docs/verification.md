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
- **The model is not tied to the code.** Nothing proves the MoonBit runtime
  implements the Quint protocol; a unit test covers the `Stale` path.
- **The trust base** is Z3, Why3 and MoonBit's translation to Why3.
- **Not adopted from Selûne:** the MARS obligation compiler, Lean proofs, and
  sandboxed worktree cells. The table above is kept by hand.

## Running it

```sh
scripts/gate.sh
```

Tool versions are pinned in `toolchain.lock`: MoonBit, Z3 and Quint.
