# Tide

An agent-first way to build iOS and Android apps, written in
[MoonBit](https://www.moonbitlang.com).

**Status: early.** The core library runs and is tested. The native renderers
do not exist yet, so nothing here produces an app you can install.

## Why

React Native was designed for people. Coding agents pay for that in tokens:
errors that only show up on a device, hook rules a type checker cannot see, a
build surface spread over Metro, CocoaPods and Gradle, and several competing
ways to do everything.

Tide bets that an agent is cheaper to run when:

- a whole app is three pure pieces, so there is one way to write it
- a screen can be tested as a few lines of text, with no simulator
- mistakes are compile errors, found in milliseconds
- the component set is small and closed, so the manual fits in a short prompt

That bet is not proven. Measuring it against Expo is on the roadmap below.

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
| Renderer | draws the tree with SwiftUI or Jetpack Compose | not built yet |

The core hands a renderer the first screen as JSON, then a list of patches
after every event. `moon run cmd/main` prints that stream for the todo
example in `examples/todo`.

## Roadmap

1. Core library: view tree, diff, runtime, text snapshots. **Done.**
2. Jetpack Compose renderer on an Android emulator.
3. SwiftUI renderer.
4. Benchmark: one app spec, built by an agent in Tide and in Expo, tokens
   compared.

Known gaps in the core: children are diffed by position (no keyed moves), and
there is no way yet to run effects such as network calls or storage.

## Working on it

The toolchain version is pinned in `toolchain.lock`.

```sh
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash -s -- "1.0.0-rc1+3c0520448"
scripts/gate.sh
```

`scripts/gate.sh` is the same check CI runs. Rules for coding agents are in
`AGENTS.md`.

## Credits

The app shape comes from the Elm architecture. The tree, patch and event
protocol follows the idea behind React Native's renderer. The repository
conventions (pinned toolchain, one gate, protected contract tests) borrow from
[Selûne](https://github.com/CharlesHoskinson/selune).

Apache-2.0.
