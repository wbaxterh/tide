![Tide](website/static/img/tide-print.jpg)

# Tide

Build native Android and iOS screens from one [MoonBit](https://www.moonbitlang.com)
model. Tide turns a pure `view` into Jetpack Compose and SwiftUI controls.
You can run the same app logic in a test, tap a button by key and read the
result without launching a simulator.

**Goal: build the same working app with half the total tokens of Expo, at
comparable visual quality.** In one matched finance editor trial, Tide used
**24.8% fewer total tokens** and **66.9% fewer output tokens**. Both apps
passed all 14 scenarios on the first attempt.

| Agent task | Tide tokens | Expo tokens | Total saved |
|---|---:|---:|---:|
| Build a ledger and add a category breakdown | 9,257 | 12,309 | **24.8%** |
| Evolve a finance app through ten changes | 129,656 | 147,435 | **12.1%** |

These are separate single-model pilots. Totals include input, cache,
output and reasoning. The 50% target and visual parity across store builds
remain unverified. [See the screenshots and results](https://wbaxterh.github.io/tide/benchmark)
or [run the benchmark](benchmark/README.md).

The current [benchmark manifest](benchmark/package.json) pins Expo 58.1.5.
Use the versions recorded with each trial to reproduce historical results.

[Try Sudoku](https://wbaxterh.github.io/tide/preview/) ·
[Read the docs](https://wbaxterh.github.io/tide/) ·
[Browse the API](website/docs/api.md) ·
[See the roadmap](website/docs/roadmap.md)

## Create an app

With Python 3, Bash and MoonBit `1.0.0-rc1+3c0520448`, start a separate
project using the [Mooncakes SDK](https://mooncakes.io/docs/wbaxterh/tide):

```sh
mkdir harbor && cd harbor
echo 'name = "local/harbor"' > moon.mod
moon add wbaxterh/tide@0.1.0
python3 .mooncakes/wbaxterh/tide/tide new harbor
moon test examples/harbor
./tide run web harbor --watch
```

The dependency includes the CLI, core and native renderers. See the
[changelog](https://github.com/wbaxterh/tide/blob/main/CHANGELOG.md).
From a framework checkout instead:

```sh
./tide new harbor
moon test examples/harbor
./tide run web harbor --watch
```

For Android builds from this checkout, use JDK 17 and the bundled Gradle
9.9.4 wrapper. It checks the distribution against Gradle's published SHA-256.

Edit `examples/harbor/app.mbt` and save. Both browser skins update with
the current count. Run `./tide run android harbor` with an
emulator connected, or `./tide run ios harbor` on a Mac. See the
[setup and build guide](website/docs/start.md) for prerequisites and output paths.
The current Compose libraries require Android SDK 37.1 to compile. The
emulator checks still run on Android 15 (API 35).
The Compose compiler stays on Kotlin 2.4.21 for CodeQL compatibility.
With Node 22.14 or newer, try `./tide run android harbor --watch` for
[hot reload in native controls](website/docs/start.md#native-hot-reload).

Set the display name, app ID, icon and permissions in
[`examples/harbor/tide.json`](website/docs/start.md#native-projects).
`./tide prebuild harbor` generates both native projects under `_build/tide/harbor/`.
Native `build` and `run` generate their target automatically.

Each starter includes an [agent kit](website/docs/start.md#agent-kit).
Start with `AGENTS.md`. For all signatures, load the `tide-app` skill or
read [llms.txt](website/static/agent/llms.txt).

To see what happens when you save a form, run `./tide run web budget --inspect`.
The [inspector](website/docs/preview.md#inspector) shows each MoonBit message,
the resulting model, calls and screen patches.

Use [device settings](website/docs/preview.md#device-settings) to compare
small screens, rotate both phones or try larger text and right-to-left layout.
The preview URL keeps your settings.

![Budget form, transaction ledger and dark summary on Android](website/static/img/tide-apps.png)

**Early development.** Sudoku and Budget run on the Android emulator and
iOS Simulator. The collection editor has been tested on both platforms.
Physical phones and signed store releases are still ahead.

On a Mac, follow [From a Mac to TestFlight](website/docs/ios.md) to run
Sudoku on an iPhone and prepare a signed archive from this checkout.
For Google Play, use the [Sudoku upload build](website/docs/sudoku.md#google-play).
It requires a private upload key and checks the final bundle before export.
Sudoku now checks each entry against the solution. A correct answer flashes
green. A wrong guess leaves your progress, notes and undo history intact.
New games and difficulty changes skip solutions already dealt in this save,
even when a different set of clues would hide the repeat.

## Start with an example

| To build | Start here |
|---|---|
| A themed form with validation, history and saved values | [Budget](examples/budget/budget.mbt) |
| A filtered list with create, edit and delete | [Collection editor](editor_test.mbt) |
| A network list with cached images, retry, refresh and cancellation | [Surf report](examples/reports/reports.mbt) and [image guide](website/docs/network.md#pictures-in-a-row) |
| A scrolling list with a fixed footer | [To-do](examples/todo) |
| Checking and requesting a runtime permission | [Contacts demo](examples/access/app.mbt) and [permission guide](website/docs/start.md#runtime-permissions) |
| A game with timers, storage and proved placement rules | [Sudoku](examples/sudoku) |
| Native controls, loading spinners and progress bars | [Gallery](examples/gallery) and [progress guide](website/docs/network.md#show-progress) |
| A field that keeps its identity while rows move | [Gallery](examples/gallery/gallery.mbt) and [stable keys](website/docs/architecture.md#stable-keys) |

## How Tide keeps prompts small

- a whole app is three pure pieces, so there is one way to write it
- a screen can be tested as a few lines of text, with no simulator
- typed messages catch mismatches at compile time
- the component set is small and closed, so the manual fits in a short prompt

## How it works

An app is a starting state, an `update` function and a `view` function:

```mbt check
///|
enum Msg {
  Increment
}

///|
let counter : @tide.App[Int32, Msg] = {
  init: 0,
  update: fn(count, _) { count + 1 },
  view: fn(count) {
    @tide.column([
      @tide.text("Count: \{count}"),
      @tide.button("Add", on_tap=Increment),
    ])
  },
}

///|
test "tapping Add counts up" {
  let rt = @tide.Runtime::start(counter)
  rt.tap("Add")
  inspect(
    rt.element().outline(),
    content=(
      #|Column
      #|  Text "Count: 1"
      #|  Button "Add" on:tap
      #|
    ),
  )
}
```

The block above is compiled and run by `moon test`, so this README cannot
drift from the code.

| Layer | What it does | Where |
|---|---|---|
| App code | `init`, `update`, `view` | your package |
| Core | lowers the view to plain data, diffs it, routes events | this repo |
| Renderer | draws the tree with SwiftUI or Jetpack Compose | Compose in `android/`, SwiftUI in `ios/`, and a browser one in `preview/` |

The core hands a renderer the first screen as JSON, then a list of patches
after every event. `moon run cmd/main` prints that stream for the todo
example in `examples/todo`.

## What is checked

On a running Android emulator, `scripts/android-audit.sh` uses UI Automator
2.4.1 to drive the accessibility checks. Build Sudoku first with
`scripts/android-build.sh`.

| Claim | How | Strength |
|---|---|---|
| Sudoku placement rules are sound | `moon prove` with Z3 | proved |
| Patches rebuild the next screen | 2,000 random tree pairs per run | tested |
| A tap never reaches a node the user did not see | Quint model of the renderer protocol | simulated |
| An answer is heard once, a closed stream not at all | same model | simulated |

The full list, and what is not verified, is on the
[verification page](https://wbaxterh.github.io/tide/verification).

The Android accessibility tests use Guava 33.8.0-android to read the
audit results. That dependency is scoped to the instrumentation tests.

## Working on it

Read the [contribution guide](CONTRIBUTING.md) and [code of conduct](CODE_OF_CONDUCT.md).
[Report security issues privately](SECURITY.md).

Tool versions are pinned in `toolchain.lock`. The gate needs MoonBit, Z3 on
`PATH`, and Node for Quint.

```sh
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash -s -- "1.0.0-rc1+3c0520448"
scripts/gate.sh
```

`scripts/gate.sh` is the same check CI runs. Rules for coding agents are in
`AGENTS.md`.

The [CI workflows](.github/workflows) pin actions to full commit IDs.
When upgrading an action, update the version comment beside the pin so
reviewers can match it to the upstream release.

For docs and benchmark tooling, use Node 22.14 or newer. Run `npm ci` and
`npm audit` in `website/` and `benchmark/` separately. The benchmark uses
its local TypeScript 7 compiler to check Expo answers. Each lockfile
includes security fixes for transitive dependencies.

[CodeQL](.github/workflows/codeql.yml) checks the native hosts, JavaScript,
Python and GitHub Actions. The Swift scan runs `scripts/ios-build.sh` to
generate the Xcode project before compilation. CodeQL does not scan MoonBit.

## Credits

The app shape comes from the Elm architecture. The tree, patch and event
protocol follows the idea behind React Native's renderer. The repository
conventions (pinned toolchain, one gate, protected contract tests) borrow from
[Selûne](https://github.com/CharlesHoskinson/selune).

Apache-2.0.
