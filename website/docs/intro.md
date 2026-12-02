---
id: intro
title: Tide
slug: /
sidebar_label: Overview
description: Agent-first mobile apps in MoonBit.
---

![Tide](/img/banner.svg)

Tide is an agent-first way to build iOS and Android apps, written in
[MoonBit](https://www.moonbitlang.com).

:::warning[Status: early]
The core library, the Sudoku example and the verification gate work today.
The native renderers do not exist yet, so nothing here produces an app you
can install. The [roadmap](./roadmap) says what comes next.
:::

## The bet

React Native was designed for people. Coding agents pay for that in tokens.
Tide bets an agent is cheaper to run when:

- a whole app is three pure pieces: `init`, `update` and `view`
- a screen is tested as a few lines of text, with no simulator
- mistakes are compile errors, found in about two seconds
- the component set is small and closed, so the manual fits in a short prompt

The bet is not proven. The [PRD](./prd) defines how it gets measured.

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
| [Sudoku](./sudoku) | the example app that ships to the stores |
| [Roadmap](./roadmap) | milestones and current state |
| [Brand](./brand) | logo and colors |
