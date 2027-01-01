---
id: sudoku
title: Sudoku
description: The example app Tide will ship to the App Store and Google Play.
---

An original Sudoku app is Tide's proving ground. It is the app spec for the
[benchmark](./prd#the-benchmark-that-decides-it) and the first thing that
ships to both stores.

:::note[State]
Sudoku runs on the Android emulator and iOS Simulator. Use the
[framework checkout](./start#framework-checkout) and `./tide run ios sudoku`
or `./tide run android sudoku`. Follow the [Mac and TestFlight guide](./ios)
for a physical phone and signing.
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
  digit["Digit tapped"] --> write["check answer or pencil a note on an editable square"]
  erase["Erase tapped"] --> write
  undo["Undo tapped"] --> restore["restore the last snapshot"]
  restore --> view
  fresh["New game or level tapped"] --> deal["Find the next unseen solution"]
  select --> view["view: board, pad, status"]
  write --> view
  deal --> view
```

The generator keeps the completed board before it removes clues. On every
difficulty, a correct digit flashes bold on green (`Success`) with a
“✓ Correct!” message, then settles into the player's `Accent` color.
The last move shows the win record instead. A wrong guess appears briefly
in red (`Danger`) with an explanation, then disappears. It never changes
the board, notes, remaining counts or undo history. Use Notes to try
possibilities without checking them. Opening an older save keeps correct
entries and clears wrong ones.

## A generated puzzle

New and the difficulty buttons advance one shared sequence. A saved seed
marks how far you got, including games you left unfinished. The generator
rebuilds earlier completed grids without removing clues and compares all
81 digits. A match skips the candidate, even if the clues differ. Every
skipped seed already matched an earlier grid, so the seed alone records
the history. The comparison cost grows with the number of games, but the
save stays the same size. Opening an existing save resumes the current
board. Clearing app data starts the same sequence over.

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

`scripts/android-build.sh release` builds the reference host for CI. CI
runs the same device check on the minified APK as on the debug one, so
shrinking cannot quietly break the native bridge. For Play, use the
generated host below to include Sudoku's icon and offline manifest.

The upload key is never in the repository. Set `TIDE_KEYSTORE`,
`TIDE_KEYSTORE_PASSWORD` and `TIDE_KEY_ALIAS` to sign for the store. Without
them the build is signed with the debug key and says so.

| Build | State |
|---|---|
| Android release APK and bundle | [Google Play build](#google-play) requires an upload key |
| iOS Simulator build | built and checked in CI |
| iOS signed archive | [Release command](./ios#make-a-signed-archive) available in the checkout; team signing and validation pending |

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
| Icon and screenshots for each device size | Play icon, feature graphic and four Android phone screenshots prepared. Apple screenshots pending. |
| Listing text, category, age rating | draft below; age questionnaire pending |
| Privacy policy page and the stores' data forms | [Privacy policy](https://wbaxterh.github.io/tide/sudoku-privacy.html) and offline notice prepared. Console declarations pending. |
| TestFlight and Play internal testing before release | Play build 1 available internally. TestFlight pending. |
| Staged rollout on Google Play | not started |

## Google Play

Start from the [Android setup](./start#android) in a framework checkout.
Install Android SDK platform 36 or the newer platform required by the
host. Put `apksigner`, `zipalign` and `readelf` on `PATH`. Download
[Google's bundletool](https://github.com/google/bundletool/releases)
and verify the JAR against its published SHA-256.

Use the upload key registered for this app. Keep its encrypted backup and
password outside the repository. For a first release, enroll in Play App
Signing and let Google generate the app signing key. Your upload key
authenticates submissions and is distinct from Google's distribution key.

```bash
export BUNDLETOOL="$HOME/.local/share/tide/bundletool-1.18.3.jar"
export TIDE_KEYSTORE="$HOME/.local/share/tide/sudoku-play/upload.p12"
export TIDE_KEY_ALIAS=sudoku-upload
export TIDE_PLAY_CODE=1
read -rsp "Upload keystore password: " TIDE_KEYSTORE_PASSWORD
export TIDE_KEYSTORE_PASSWORD
python3 scripts/sudoku-play.py
unset TIDE_KEYSTORE_PASSWORD
```

The output is `_build/play/sudoku-1.0.0-1/`. Upload only the `.aab` to
**Testing → Internal testing**. The `.apk` is for local installation.
Keep `mapping.txt` with the build for crash reports. Increment
`TIDE_PLAY_CODE` for each subsequent upload. Never upload a debug build.

### Play Console handoff

1. Create **Sudoku by Huber Software**, English (US), Game → Puzzle.
   Confirm the developer identity, price, countries and public support
   email. Confirm `com.hubersoftware.sudoku` before the first upload.
2. Use the [English listing](https://github.com/wbaxterh/tide/tree/main/examples/sudoku/play/en-US),
   512 px icon, 1024 × 500 feature graphic and phone screenshots.
   Open the privacy URL in a private window before submitting.
3. For this offline build, the proposed declarations are no ads, no
   login requirement, no personal data collected or shared, and no
   account creation. Review them against the final build. Complete the
   target audience and IARC questionnaires in the console.
4. Share the internal test link, install from Play on a physical device,
   test a full game and restart, and review the pre-launch report.
   Complete any closed testing required by the account before requesting
   production access.

### App Store listing draft

**Sudoku by Huber Software** · Games / Puzzle

**Subtitle:** Offline puzzles, three levels

Play a quick puzzle on Easy or take your time on Hard. Every board has
one solution. Tap a square to highlight its row, column and box, then
pencil in candidates with Notes. When you place a number, Sudoku clears
matching notes from nearby squares and flags any conflicts.

Leave a puzzle halfway through and pick up where you stopped. The timer
pauses in the background. Beat your best time on each difficulty or play
at your own pace. No account or internet connection required.
