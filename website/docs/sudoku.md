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
| Difficulty levels, notes, undo | same file | tests through the runtime |

## The app

```mermaid
flowchart LR
  tap["Cell tapped"] --> select["selected = cell"]
  digit["Digit tapped"] --> write["write digit unless the cell is a given"]
  erase["Erase tapped"] --> write
  undo["Undo tapped"] --> restore["restore the last snapshot"]
  restore --> view
  fresh["New game tapped"] --> deal["generate(seed + 1)"]
  select --> view["view: board, pad, status"]
  write --> view
  deal --> view
```

Cells carry a tone so each renderer can style them: `Strong` for givens,
`Accent` for the selected cell, `Danger` for a digit that clashes, `Muted`
for a cell that only holds notes.

## A generated puzzle

Seed 1 on Easy always deals this board, with 40 givens and one solution:

```text
.2...96..
1..5.294.
3.48...57
2.1.95..6
..312.5..
9...64812
51..47.6.
..62...94
47.6.....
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

## First release

Scope follows what a store puzzle app is expected to have on day one.

| | |
|---|---|
| Store listing name | Sudoku by Huber Software |
| Name under the icon | Sudoku |
| Bundle identifier and application ID | `com.hubersoftware.sudoku` |
| Publisher | Huber Software |

### Play

| Feature | State |
|---|---|
| Three difficulty levels: 40, 34 and 28 givens | done |
| Every puzzle has exactly one solution | done |
| Notes, cleared automatically when a digit is placed nearby | done |
| Undo | done |
| Clashing digits are flagged | done |
| Given cells cannot be changed | done |
| Game survives closing the app | done; undo history is not kept |
| Timer that pauses in the background | done |
| Games won and best time at each level | done; kept across restarts |
| Real 9 by 9 grid with separated boxes | done |
| Highlight the selected row, column, box and matching digits | done |

### Release builds

```bash
scripts/android-build.sh release
```

This makes a minified APK (2.4 MB, against 23 MB for debug) and a store bundle.
CI runs the same device check on the release APK as on the debug one, so
shrinking cannot quietly break the native bridge.

The upload key is never in the repository. Set `TIDE_KEYSTORE`,
`TIDE_KEYSTORE_PASSWORD` and `TIDE_KEY_ALIAS` to sign for the store. Without
them the build is signed with the debug key and says so.

| Build | State |
|---|---|
| Android release APK and bundle | built and checked in CI; store signing needs the upload key |
| iOS Simulator build | built and checked in CI |
| iOS signed archive | not started: needs a Mac and the developer account |

### Platform

| Requirement | State |
|---|---|
| Native controls on both platforms | done on the Android emulator and the iOS Simulator |
| Screen reader labels for every cell: position, value, given, clash. Selected is a state, not a word in the label | done on Android, where Google's accessibility checks pass in three states; the iOS UI test finds every control by its label, and Apple's audit runs in CI. No TalkBack or VoiceOver listening pass yet |
| Dark mode and large text | Android follows the system theme; large text unchecked |
| Works offline, no account | by design |
| No ads, no tracking, no data collected | by design |

### Store

| Item | State |
|---|---|
| Icon and screenshots for each device size | not started |
| Listing text, category, age rating | not started |
| Privacy policy page and the stores' data forms | not started |
| TestFlight and Play internal testing before release | not started |
| Staged rollout on Google Play | not started |
