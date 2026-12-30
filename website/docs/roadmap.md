---
id: roadmap
title: Roadmap
description: Milestones and what is true today.
---

Last updated 2026-12-29.

```mermaid
flowchart LR
  m0["M0 Core"] --> m1["M1 Sudoku logic and proofs"]
  m1 --> m2["M2 Compose renderer"]
  m2 --> m3["M3 SwiftUI renderer"]
  m3 --> m4["M4 Effects"]
  m4 --> m5["M5 Benchmark against Expo"]
  m5 --> m6["M6 Sudoku in both stores"]
```

| Milestone | State | Notes |
|---|---|---|
| M0 Core library | done | view tree, diff, runtime, text snapshots |
| M1 Sudoku logic, proofs, protocol model | done | 5 proof goals, Quint model in the gate |
| M2 Compose renderer and Android build | upload build verified | Sudoku runs on the Android 15 emulator. The local Play build signs the APK and bundle with an upload key. |
| M3 SwiftUI renderer and iOS build | Simulator build done | Sudoku runs in the iOS Simulator in CI; a physical device and a signed archive need a Mac |
| M4 Effects: storage, timers, network | in progress | Sudoku saves and runs timers. [Surf report](./network) loads JSON, retries and cancels requests. |
| M5 Benchmark against Expo | pilot | `benchmark/` compares first attempts and a sequence of changes to a finance tracker. R1 to R4 still need the full app benchmark. |
| M6 Sudoku in both stores | preparing submissions | [Play internal testing](./sudoku#google-play) started with build 1. Build 2 passed the local Android upgrade test. [TestFlight](./ios) is pending. |

## Today

- New apps include an [agent kit](./start#agent-kit) with a short starter
  guide and a one-file reference generated from the public interface.
- The [Tide CLI](./start#independent-project) creates a working app from
  [wbaxterh/tide 0.1.0](https://mooncakes.io/docs/wbaxterh/tide) or a checkout and
  [generates native projects](./start#native-projects) from `tide.json`.
  [Preview live reload](./preview#live-reload)
  keeps the starter and Gallery models on save. [Native hot reload](./start#native-hot-reload)
  has passed on the Android emulator and iOS Simulator.
- The local [inspector](./preview#inspector) shows the last 100 steps.
  Pin an earlier message to compare its model with the running app.
- [Device settings](./preview#device-settings) let you share a preview
  layout by URL or reproduce it in a headless screenshot.

- [Stable keys](./architecture#stable-keys) let Tide reorder existing children
  without sending their contents again. The gallery moves the Name field
  on the first character and continues editing it at the new position.

- [Surf report](./network) and Budget cover the network list and form
  examples on Android and iOS Simulator. Both load bundled and remote
  pictures. The camera example is still missing for G-07.
- `remote_list` shows a spinner while waiting. The gallery pairs it with a
  [percentage bar](./network#show-progress) for work with a known total.

- The budget example uses a shared page style, summary and form cards,
  a discard confirmation and a Recent saves screen. A typed JSON snapshot
  keeps the last ten budgets. CI checks validation, reset, restart and
  navigation on Android and in the iOS Simulator.
- An app can call native code by name and get the answer back as a message.
  Sudoku uses it to keep the game across a force stop, checked on the emulator.
- The [Contacts demo](./start#runtime-permissions) checks access at launch
  and requests it on a tap. The model receives a typed permission result.
- The Sudoku core builds as a native library and is driven from C on Linux.
- 5 of 5 proof goals are discharged.
- The protocol model covers taps, patches, calls, answers and streams. It holds
  as built and breaks when any one of its three checks is removed.
- 200 traces of the model are replayed on the real core in every gate run, and
  the core must agree with the model at each step.
- Sudoku installs and plays on the Android 15 emulator (x86_64), drawn by a
  Jetpack Compose renderer. `scripts/android-build.sh` builds it.
- CI builds the APK on every push and drives it on an emulator: first screen,
  a tap, a timer that stops in the background, the saved game surviving a
  force stop, and a whole game won by touch with its record kept.
- A [live preview](./preview) runs the same core as Wasm in the browser and
  draws it in an iOS skin and an Android skin side by side.
- Sudoku runs in the iOS Simulator from the same core, drawn by a SwiftUI
  renderer. CI builds it on a macOS runner and checks the first screen, taps,
  the timer, the saved game surviving the app being killed, and a whole game
  won with its record kept.
- The preview is measured against both: within 1 dp of the Android emulator
  and of the iOS Simulator on Sudoku's first screen.
- An XCUITest presses the real buttons in the Simulator and checks the clock
  stops in the background.
- The minified Android release build passes the same device check as debug.
- `Stack` holds typed routes in the model. Budget uses it to move from
  the editor to recent saves and into one saved entry.
- [Editor](./editor) shares a typed draft between a list and its form.
  Notes on iOS and the Android finance app test edits to filtered lists across restarts.
  The [finance pilot](./benchmark) tracks generation cost and correctness.
- `Collection` keeps ordered records in the model and supports lookup,
  filtering, inserts, renames and deletes with JSON array snapshots.
- A gallery of every component in every state runs on the Android emulator
  and in the iOS Simulator, and CI reads each component back off both and
  runs each platform's accessibility audit over it.
- One command drives the preview with no window: it taps by key, prints the
  screen as text and saves a picture of each skin, so an agent can check its
  work without an emulator.
- The [iPhone and TestFlight guide](./ios) covers running Sudoku and making
  an archive. Physical devices, team signing and store uploads still need
  verification.

| Android emulator | iOS Simulator |
|---|---|
| ![Sudoku running on the Android emulator](/img/sudoku-android.png) | ![Sudoku running in the iOS Simulator](/img/sudoku-ios.png) |

## Releases

The milestones above got the project to a running app. From here work is
planned by release, and every item is a row in the
[functional spec](./spec) with its own GitHub issue.

| Release | Means |
|---|---|
| 0.1 Sudoku ships | one real app in both stores, built only from Tide |
| 0.2 Real apps | navigation, lists, network, forms, the `tide` command, hot reload |
| 0.3 Device parity | every device feature React Native apps commonly use |
| 1.0 Stable | the app API and the bridge protocol are frozen |

Progress is the [milestone view on GitHub](https://github.com/wbaxterh/tide/milestones).

Requirements and their status are in the [PRD](./prd#requirements).
