---
id: prd
title: Product requirements
sidebar_label: PRD
description: What Tide must do to beat React Native for agent-built mobile apps, and how that is measured.
---

**Version 0.4, 2026-12-02.** The headline target, the benchmark models and
the first release scope are decided. Targets still marked *proposed* are open.

## One sentence

A coding agent ships a store-quality iOS and Android app in Tide for half the
tokens it needs in React Native, with no loss in quality.

## Who it is for

| User | Needs |
|---|---|
| A developer directing agents | an app in both stores without reading two native codebases |
| The agent doing the work | fast, exact feedback and one way to do each thing |

## Why React Native costs agents tokens

| Cost | Cause in React Native | Tide's answer |
|---|---|---|
| Device round trips | errors show up at runtime on a simulator | screens are text snapshots, checked in `moon test` |
| Invisible rules | hook ordering and dependency arrays pass the type checker | no hooks: `update` and `view` are pure functions |
| Build surface | Metro, Babel, CocoaPods, Gradle, version matrices | the CLI [generates native projects](./start#native-projects) from `tide.json` |
| Choice | several navigation, state and styling libraries | one app shape, one closed component set |
| Reading | large projects must be read before they can be changed | the API is one generated interface file |

## The benchmark that decides it

One app spec, built twice by each model: once in Tide, once in Expo (React
Native). The spec is the [Sudoku app](./sudoku).

```mermaid
flowchart LR
  spec["App spec and hidden acceptance tests"] --> tide["Agent builds in Tide"]
  spec --> expo["Agent builds in Expo"]
  tide --> score["Tokens, cost, time, quality"]
  expo --> score
  score --> verdict["Requirements R1 to R4"]
```

- **Start:** an empty repository plus the framework's primer.
- **Done:** hidden acceptance tests pass and both store builds are accepted by a test track.
- **Models:** the current flagship coding model from each major vendor, plus
  one open-weight model. The exact list is fixed on the day the benchmark runs
  and recorded with the results.
- **Harness:** each model runs in its own vendor's coding agent, since that is
  how it is used in practice. The harness and version are recorded.
- **Trials:** at least three per stack and model, medians compared.
- **Verdict:** R1 must hold on a majority of the models, and results for every
  model are published.
- **Counted:** every input and output token, including the primer on every session.

The design follows the published MoonBit versus Rust agent benchmark, where
input tokens outweighed output about 25 to 1. That is why the requirements
target reading and retries, not syntax.

## Requirements

### Agent cost

| ID | Requirement | Target | Status |
|---|---|---|---|
| R1 | Total tokens to done, against the Expo median | at most 50% | Full benchmark pending. One [finance pilot](./benchmark) with the editor used 75.2% of Expo's tokens. |
| R2 | Dollar cost to done, against the Expo median | at most 60% *(proposed)* | not measured |
| R3 | Simulator or device launches needed to get logic and layout right | zero | met for logic with tests and the [inspector](./preview#inspector); [live reload](./preview#live-reload) checks both skins. [Native watch mode](./start#native-hot-reload) checks Android and iOS layout after one launch. |
| R4 | Hidden acceptance tests passed | at least the Expo arm's rate | not measured |
| R5 | Primer size: `AGENTS.md` plus the generated interface | at most 3,000 tokens | [2,861 tokens](./verification#agent-kit-g-03) including the complete generated skill, measured with `o200k_base` |
| R6 | Type check of the example app | under 3 seconds | about 2 seconds |
| R7 | Full gate, including proofs and the protocol model | under 60 seconds | about 43 seconds locally, with the preview build and the trace replay |

### App quality

| ID | Requirement | Target | Status |
|---|---|---|---|
| R8 | Controls are the platform's own (SwiftUI, Jetpack Compose) | every component | Gallery, Budget and the collection editor have run on both renderers. |
| R9 | Accessibility labels, dynamic type, dark mode | on by default | The Android budget audit checks heading and validation semantics, light and dark themes. [Preview settings](./preview#device-settings) simulate text up to 200%. Native enlarged text checks are pending. |
| R10 | Cold start and install size | no worse than the Expo build of the same app | not measured |
| R11 | Scrolling and input | no dropped frames on a mid-range phone | [Keyed moves](./architecture#stable-keys) tested for identity and input routing. Frame drops not measured. |

### Shipping

| ID | Requirement | Target | Status |
|---|---|---|---|
| R12 | Signed Android bundle and iOS archive | one command each | [Android upload signature verified](./sudoku#google-play); [Apple team signing](./ios#make-a-signed-archive) pending |
| R13 | Sudoku live on Google Play and the App Store | both | Play internal testing started. Public releases pending. |
| R14 | Calling a native API the core does not cover | one file per platform | Android and iOS hosts expose `TideModule` |
| R20 | The core runs as a native library behind a two-function C interface | same JSON in and out on every platform | met on Linux (`scripts/native-smoke.sh`) and on Android arm64 and x86_64 (`scripts/android-build.sh`) |

### Capability parity

| ID | Requirement | Target | Status |
|---|---|---|---|
| R18 | Every native capability React Native has: its core components and APIs, plus the device features apps add through Expo | every row on the [capabilities page](./capabilities) is done | 29 of 57 rows demonstrated in part on both platforms, 2 more on Android only |
| R19 | A capability Tide lacks never blocks an app | reachable through R14 in one file per platform | true on Android for anything that is a call; native views are not built |

### Correctness

| ID | Requirement | Target | Status |
|---|---|---|---|
| R15 | Proof goals in proof-enabled packages | all discharged, gate fails otherwise | met: 5 of 5 |
| R16 | Renderer protocol model | invariants hold; each variant with a check removed must fail; the core agrees with replayed traces | met in simulation, calls and streams included, and the replay is in the gate |
| R17 | `apply(prev, diff(prev, next)) == next` | holds for random trees | met: 2,000 cases per run |

The [verification page](./verification) lists the evidence for each.

## Not in scope

- Web and desktop targets.
- Games that draw their own pixels.
- Over-the-air code updates.
- Matching React Native's third-party library ecosystem package for package.
  Capabilities are in scope (R18); individual community packages are not.

## Milestones

| ID | Milestone | Proves | State |
|---|---|---|---|
| M0 | Core library | the app shape and text snapshots work | done |
| M1 | Sudoku logic, proofs, protocol model | verification fits in the gate | done |
| M2 | Compose renderer, Android build | R8, R12 on Android | signed bundle validated and device splits tested on Android 16 |
| M3 | SwiftUI renderer, iOS build | R8, R12 on iOS | Sudoku runs in the Simulator; signed archive pending |
| M4 | Effects: storage, timers, network | a real app can persist and fetch | storage, timers, images and the [surf report](./network) GET flow tested on both platforms |
| M5 | Benchmark against Expo | R1 to R4 | First attempts, feature changes and repairs, no store builds |
| M6 | Sudoku in both stores | R13 | |

## Related work

| Project | What it does | What Tide takes from it |
|---|---|---|
| [Dactyl](https://x.com/rough__sea/status/2091755677974983025) | Closed product from the Deno team. Agents write SwiftUI; a SwiftUI renderer compiled to Wasm previews the app in the browser; the same code is mapped to Android. | The in-browser preview ([T-05](./spec)). Nothing to fork: no source is published. |
| [Vibestack](https://vibestack.fun) | MIT-licensed. Web apps built from plain-English rules, each backed by a Quint model, with Dafny proofs of generated code. | Replaying model traces against the code (V-08), rules as locked sentences with sign-off (V-09), exploration testing (V-10), and "never weaken a rule to pass checks". |
| [Selûne](./verification) | The verification conventions this repo started from. | One gate, pinned tools, and naming the strength of every claim. |

The difference in bets: Dactyl keeps a large human language (SwiftUI) and
translates it. Vibestack verifies web apps. Tide gives agents a small
closed language for native apps and verifies the framework itself.

## Risks

| Risk | Why it matters | Mitigation |
|---|---|---|
| Models know little MoonBit | more failed builds than in React | short primer, fast checks, `moon fix` |
| MoonBit on phones is unofficial | no supported iOS or Android target | C backend plus the platform toolchains; proved on Android in M2 (minimum Android 9, because the runtime needs `getentropy`); iOS unproved |
| The benchmark goes against Tide | the thesis is wrong | publish the result either way; R1 is the product |
| Closed component set is too small | real apps need more | R14, and grow the set only with both renderers |

## Decisions

| Date | Decision |
|---|---|
| 2026-12-02 | R1 is half the tokens of the Expo median. |
| 2026-12-02 | The benchmark runs on every popular coding model, not one. |
| 2026-12-02 | The store listing is "Sudoku by Huber Software". The name under the icon is "Sudoku". |
| 2026-12-02 | The bundle identifier and Android application ID are `com.hubersoftware.sudoku`, published under Huber Software. |
| 2026-12-02 | Work is planned as four releases (0.1, 0.2, 0.3, 1.0). Every feature is a row in the [functional spec](./spec) and a GitHub issue. |
| 2026-12-02 | Capability parity with React Native is a requirement (R18), tracked on a public scoreboard. |
| 2026-12-02 | The first release follows standard practice for a store puzzle app. The scope is on the [Sudoku page](./sudoku#first-release). |

## Open questions

1. Is 60% the right bar for dollar cost (R2)?
