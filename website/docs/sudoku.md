---
id: sudoku
title: Sudoku
description: The example app Tide will ship to the App Store and Google Play.
---

An original Sudoku app is Tide's proving ground. It is the app spec for the
[benchmark](./prd#the-benchmark-that-decides-it) and the first thing that
ships to both stores.

:::note[State]
The game logic and the screen are written and tested in the core. It cannot
be installed on a phone until the renderers exist.
:::

## What is built

| Piece | Where | Checked by |
|---|---|---|
| Placement rules | `examples/sudoku/rules` | proofs |
| Solver and uniqueness check | `examples/sudoku/board.mbt` | tests |
| Puzzle generator, seeded | same file | tests |
| Model, update, view | `examples/sudoku/sudoku.mbt` | tests through the runtime |

## The app

```mermaid
flowchart LR
  tap["Cell tapped"] --> select["selected = cell"]
  digit["Digit tapped"] --> write["write digit unless the cell is a given"]
  erase["Erase tapped"] --> write
  fresh["New game tapped"] --> deal["generate(seed + 1)"]
  select --> view["view: board, pad, status"]
  write --> view
  deal --> view
```

Cells carry a tone so each renderer can style them: `Strong` for givens,
`Accent` for the selected cell, `Danger` for a digit that clashes.

## A generated puzzle

Seed 1 always deals this board, with 36 givens and one solution:

```text
.2...96..
1..5.294.
3.4....57
2.1.95..6
..3.2.5..
9...6.812
51..47.6.
..62...94
47.......
```

## A test that plays the whole game

```moonbit
test "entering the solution wins the game" {
  let rt = @tide.Runtime::start(@sudoku.app)
  let solution = @sudoku.solve(rt.model().puzzle).unwrap()
  for index in 0..<81 {
    if rt.model().puzzle[index] == 0 {
      rt.tap("cell-\{index}")
      rt.tap("digit-\{solution[index]}")
    }
  }
  assert_eq(rt.read("status"), "Solved")
}
```

It runs in milliseconds with no simulator.

## Before it can ship

1. A grid component, so the board is a real 9 by 9 grid and not rows of buttons.
2. Storage, so a game survives the app closing.
3. Notes, undo and a difficulty choice.
4. The Compose and SwiftUI renderers.
5. Store assets: icon, screenshots, listing text, privacy details.
