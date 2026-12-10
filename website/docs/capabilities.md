---
id: capabilities
title: Capabilities
description: What React Native can do on a phone, and where Tide stands on each.
---

Tide's goal is every native capability React Native has. This page is the
scoreboard for [requirement R18](./prd#capability-parity). The left column is
React Native's own core, plus the device features most apps add through Expo.

States: **both** (drawn by both renderers and seen working on the Android
emulator and in the iOS Simulator), **Android** (seen on the emulator only),
**core only** (in the core and tested, not yet seen on a device), **planned**,
**none**. **Both** is not the same as a spec item being done: an item may ask
for more than is drawn today, and no physical phone has run any of this.

The work list behind this page, one issue per feature, is the
[functional spec](./spec).

## Summary

| Area | React Native items | Both | Android only | Core only | Not yet |
|---|---|---|---|---|---|
| Components | 14 | 8 | 2 | 0 | 4 |
| Layout and style | 6 | 4 | 0 | 0 | 2 |
| Interaction | 6 | 3 | 0 | 0 | 3 |
| Platform APIs | 14 | 3 | 0 | 0 | 11 |
| Device features | 12 | 1 | 0 | 0 | 11 |

Sudoku uses text, buttons and grids only. The rest were seen through the
[gallery](./verification#the-gallery), an example that shows every component
in every state and is read back off both devices in CI. A list that fills
was seen through the to-do example, on the Android emulator so far. `image`
shows its label only: there is no loader.

## Components

| React Native | Tide | State |
|---|---|---|
| `View` | `column`, `row` | both |
| `Text` | `text` | both |
| `Image` | `image` | both, as its label only |
| `TextInput` | `text_field` | both |
| `ScrollView` | the screen scrolls; `list(fill=true)` scrolls in its place | Android, vertical only |
| `FlatList`, `SectionList` | `list`, without recycling | Android, every row is built |
| `Pressable`, `Button` | `button` | both |
| `Switch` | `toggle` | both |
| spacing views | `spacer` | both, drawn but not measured |
| grid (no React Native equivalent) | `grid` | both |
| `Modal` | | none |
| `ActivityIndicator` | | none |
| `RefreshControl` | | none |
| `SafeAreaView`, `StatusBar` | renderer handles insets | planned |
| `KeyboardAvoidingView` | renderer handles the keyboard | both, for a field on the scrolling screen |

### Who scrolls

The app decides, and there are two answers. They are the two React Native
has.

By default the screen scrolls. A screen taller than the phone moves as one
piece, and a `list` in it is as tall as its rows. This is a `ScrollView`
around the whole screen, and it is the better default: nothing is ever cut
off, and there is one thing to drag.

```moonbit
@tide.column([
  @tide.text("Inbox"),
  @tide.list(rows),
  @tide.button("Load more", on_tap=More),
])
```

With `fill=true` the list is the part that scrolls. The screen is fixed, the
list takes the height the rest leaves, and what is above and below it stays
in view. This is a `FlatList` with `flex: 1` between a fixed header and
footer. Use it when something must stay in reach while the rows move: a
field to add a row, a total, a send button.

```moonbit
@tide.column([
  @tide.text("3 left"),
  @tide.text_field(draft, on_input=Typed),
  @tide.list(rows, fill=true),
  @tide.button("Clear done", on_tap=Cleared),
])
```

A list fills only as a child of the screen's root column. Deeper than that
a renderer has no height to give it, and it is drawn as the default. A list
never scrolls inside a scrolling screen: React Native warns against that
nesting, and Tide cannot express it.

## Layout and style

| React Native | Tide | State |
|---|---|---|
| Flexbox rows and columns | `row`, `column`, `spacing` | both |
| Semantic color and weight | `tone` | both |
| Sizing, alignment, weight | | none |
| Grids | `grid` | both |
| Custom colors, fonts, borders | themes, not per-node styles | planned |
| Dark mode, dynamic type | renderer follows the system | both, checked by each platform's audit |

## Interaction

| React Native | Tide | State |
|---|---|---|
| Press | `Tap` | both |
| Text change | `Input` | both |
| Value change | `Switch` | both |
| `accessibilityActions` | `actions` on a button, sent as `Act` with the action's name | Android, performed through the system's accessibility interface. Built for iOS, where XCUITest has no way to perform one |
| `accessibilityState` (selected, disabled) | `selected` and `disabled` on a control | both |
| Long press, swipe, drag | | none |
| `Animated`, layout animation | | none |
| Navigation stacks and tabs | | none |

## Platform APIs

All of these need effects (milestone M4): a way for `update` to ask the
platform for something and get a message back.

| React Native | State |
|---|---|
| `fetch`, `WebSocket` | planned (M4) |
| Timers | both: `clock.every`. `clock.after` is built on both and not yet seen running |
| `AppState` (foreground, background) | both: `app.state` |
| `Alert`, `ActionSheetIOS` | none |
| `Appearance` (light or dark) | none |
| `Dimensions`, `PixelRatio` | none |
| `Keyboard` | none |
| `Linking` (open and receive URLs) | none |
| `Share` | none |
| `Vibration` | none |
| `AccessibilityInfo` | none |
| `BackHandler`, `ToastAndroid`, `PermissionsAndroid` | none |
| `Platform` | none |
| Native modules (Turbo Modules) | both: [calls](./architecture#reaching-the-phone) |

## Device features

React Native reaches these through community packages or Expo modules. Tide
reaches them through [calls](./architecture#reaching-the-phone): one module
per platform. Every **none** below is a module nobody has written yet, not
something the design cannot do.

| Feature | State |
|---|---|
| Key-value and file storage | both: key-value only (`storage`) |
| Secure storage (Keychain, Keystore) | none |
| Haptics | none |
| Local and push notifications | none |
| Camera and photo library | none |
| Location | none |
| Sensors | none |
| Audio and video | none |
| Maps | none |
| In-app purchases | none |
| Biometrics | none |
| Background tasks | none |

## How parity gets closed

1. Renderers turn every **core only** and **Android** row into **done**.
2. Effects (M4) open the platform API rows.
3. Each remaining row is one small binding per platform, written when an app
   needs it. An agent can write a binding on demand; the cost is counted in the
   [benchmark](./prd#the-benchmark-that-decides-it).
