---
id: intro
title: Tide
slug: /
hide_title: true
image: /img/tide-print.jpg
sidebar_label: Overview
description: Agent-first mobile apps in MoonBit.
---

<h1 className="tide-masthead"><span className="sr-only">Tide</span><img src="/tide/img/tide-print.jpg" alt="" width="1800" height="630" /></h1>

<p className="tide-lead">Write the app in <mark>MoonBit</mark>. Render native controls with <mark>Jetpack Compose</mark> and <mark>SwiftUI</mark>. Test the same screen as text.</p>

[Create an app](./start) · [Try Sudoku in the browser](pathname:///tide/preview/) ·
[Build a collection editor](./editor) · [Fetch a list](./network) · [Browse the API](./api)

![Android screenshots of a budget form, a ledger and a dark summary](/img/tide-apps.png)

The Budget example and a generated finance tracker running on Android.
Sudoku, Budget and the Notes collection editor also run in the iOS Simulator.
See [what works on each platform](./capabilities).

**On a Mac?** [Run Sudoku on an iPhone and prepare a TestFlight archive](./ios).

## The bet

Tide aims to cut the tokens a coding agent needs to build an app in half
compared with Expo. The design gives the agent a short feedback loop:

- a whole app is three pure pieces: `init`, `update` and `view`
- a screen is tested as a few lines of text, with no simulator
- the compiler checks the messages each control can send
- the component set is small and closed, so the manual fits in a short prompt

In one finance pilot with the declarative editor, Tide used 24.8% fewer total
tokens. Both apps passed 14 functional scenarios. The [benchmark](./benchmark)
explains why shorter output alone does not meet the [target](./prd).

## What an app looks like

```moonbit
enum Msg {
  Increment
}

let counter : @tide.App[Int, Msg] = {
  init: 0,
  update: fn(count, _) { count + 1 },
  view: fn(count) {
    @tide.column([
      @tide.text("Count: \{count}"),
      @tide.button("Add", on_tap=Increment),
    ])
  },
}
```

## What a test looks like

```moonbit
test "tapping Add counts up" {
  let rt = @tide.Runtime::start(counter)
  rt.tap("Add")
  inspect(rt.element().outline(), content=(
    #|Column
    #|  Text "Count: 1"
    #|  Button "Add" on:tap
    #|
  ))
}
```

`moon test --update` records the expected text. The same example sits in the
repository README, where the toolchain compiles and runs it.

## Where things are

| Page | Holds |
|---|---|
| [PRD](./prd) | the requirements Tide must meet to beat React Native |
| [Architecture](./architecture) | layers, wire format, event versioning |
| [Capabilities](./capabilities) | React Native's native capabilities, and Tide's state on each |
| [Verification](./verification) | every claim, how it is checked, how strong the check is |
| [Sudoku](./sudoku) | the game, its proved rules and store release checklist |
| [Roadmap](./roadmap) | milestones and current state |
| [Brand](./brand) | logo and colors |
