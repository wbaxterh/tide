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

For the equivalent of creating and running an Expo starter, see
[the Tide CLI](./start). Install the SDK from Mooncakes or use a checkout.
Each new app includes [agent instructions and an API skill](./start#agent-kit).
[`tide prebuild`](./start#native-projects) generates per-app Android and
iOS projects from the same manifest, including permission declarations.
The starter supports [live reload in both browser skins](./preview#live-reload).
[Native hot reload](./start#native-hot-reload) is verified on Android and iOS with
the MoonBit core running on the development machine.
The local [inspector](./preview#inspector) shows model history and bridge traffic.
The [device profiles](./preview#device-settings) simulate orientation, text
size and layout direction in the browser.

## Summary

| Area | Rows | Both | Android only | Core only | Not yet |
|---|---|---|---|---|---|
| Components | 16 | 13 | 0 | 0 | 3 |
| Layout and style | 6 | 5 | 0 | 0 | 1 |
| Interaction | 9 | 5 | 1 | 0 | 3 |
| Platform APIs | 14 | 5 | 1 | 0 | 8 |
| Device features | 12 | 1 | 0 | 0 | 11 |
| Total | 57 | 29 | 2 | 0 | 26 |

Each detail row counts once, including grid and key handling. A grouped
row counts when a listed behavior runs. For example, HTTP GET counts for
the network row even though WebSockets are missing.

Sudoku uses text, buttons and grids only. The rest were seen through the
[gallery](./verification#the-gallery), an example that shows every component
in every state and is read back off both devices in CI. A list that fills
was seen through the to-do example, on both devices in CI. The
[surf report](./network#pictures-in-a-row) exercises image loading.

## Components

| React Native | Tide | State |
|---|---|---|
| `View` | `column`, `row` | both |
| `Text` | `text` | both |
| `Image` | `image` | both: bundled and remote, memory cache, fit, placeholder and fallback |
| `TextInput` | `text_field` | both |
| `ScrollView` | the screen scrolls; `list(fill=true)` scrolls in its place | both, vertical only |
| `FlatList`, `SectionList` | `list`, without recycling | both, every row is built |
| React `key` | [`key`](./architecture#stable-keys) | Unique sibling keys preserve screen nodes when rows move. |
| `Pressable`, `Button` | `button` | both |
| `Switch` | `toggle` | both |
| spacing views | `spacer` | both, drawn but not measured |
| grid (no React Native equivalent) | `grid` | both |
| `Modal` | | none |
| `ActivityIndicator` | [`progress`](./network#show-progress) | labeled spinner or percentage bar in Compose, SwiftUI and preview |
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
| Custom colors, fonts, borders | `column(theme=...)`, `card` | both for colors and borders in Budget; custom fonts planned |
| Dark mode, dynamic type | renderer follows the system | both, checked by each platform's audit |

### Cards and forms

For a list with add, edit and delete actions, start with the
[collection editor](./editor). The Android finance app and iOS Notes example
[test filtered edits across restarts](./verification#declarative-editor).
For a standalone form, compose the controls below.

Use `page("Monthly budget", content)` for a screen with a heading.
It defaults to `ocean()`. Override `PageStyle` to change the canvas,
text colors, page gap, page and card insets, and the scale of titles,
section headings and metrics. The platform still scales text for the user.
Pass `back=(key, label, message)` on a detail page. The app decides which
screen to show when that message arrives.

`summary_card` pairs a heading with a large value. `data_row` puts a label
and value side by side, with optional actions below. Use `empty_state` to
explain how to get started when the collection has no rows.

Use `metrics_page` for values of equal importance. Each `(key, label, value)`
gets the same card, including zero values. An empty array displays the
optional `empty` message. Include units in the label or subtitle.

Use `summary_page` when one number matters most. It highlights that value
and groups the rest in a plain card. The first item in each triple is the
value's key. `edit_page` wraps your fields in a card with an optional inline
error. Cancel doubles as Back. The editor reserves `heading`, `cancel`,
`save` and `error`, leaving `title` available for a field. The model still
decides whether to save. `positive_int` rejects zero, signs, whitespace,
non-ASCII digits and overflow. Set `digits` to cap the input length.

Set `theme` on a column once. Its children inherit light and dark accent,
on-accent, card and border colors plus a corner radius. Use `Title` for a
screen, `Section` for a group, `Metric` for a number and `Caption` for a
note. Only the first two styles automatically mark text as a heading.

The [budget example](https://github.com/wbaxterh/tide/tree/main/examples/budget)
keeps two `Field` values in the model. `edit` validates silently until
`check` reveals errors. A `form_field` then replaces its help with the
error until corrected. Save only when both errors are `None`. Create fresh
fields from the accepted values so `reset` returns to the last save.
`Field::required` rejects blank text. `dirty()` compares the draft with
its initial value, so typing and then undoing the edit disables Reset.

`persist` uses a string storage key and a typed JSON snapshot. The example
waits for the startup read before showing the form, starts with sample data
only when there are no saves, and keeps the ten most recent accepted budgets.
A read or decode error blocks edits to protect the stored data. Writes are
fire-and-forget: use `call` directly if the app needs a write receipt.

For small ordered lists use `Collection::new` with a stable string key.
Pass `waiting=true` for storage and feed the startup result to `restore`.
`save(record, None)` appends; `save(record, Some(originalKey))` edits in
place, including renames. Check the optional result before navigating.
A duplicate key or missing original rejects the edit. `filter` returns a
separate array, so saving the collection retains hidden records. Return
`snapshot()` from `persist` only on accepted changes. Failed reads and
invalid arrays block writes. Use immutable records: array copies are shallow.
Lookups use a map. Writes copy and reindex the list, so they take linear time.

Use `form_card` for a heading, fields and an action row. `action` has
`Primary`, `Outline`, `Ghost` and `Destructive` variants. `selector` takes
short options as `(key, label, message)` triples and renders a row of
buttons. The model supplies the selected key. Use `badge` for short status
text and `notice` for a heading with an explanation.

For a destructive choice, append `confirm` to the root column while the
model awaits a decision. Handle both answers in `update` and remove the
dialog on either answer. In the budget form, Back cancels and keeps the
draft. Discard restores the saved values. The model ignores other edits
while the decision is pending.

Run `node scripts/preview-drive.mjs --app budget --tap limit=0,save --shots out`
to see the rejected edit in both browser skins. The native Budget test
also runs in the iOS Simulator.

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
| Navigation stack | `Stack::new`, `push`, `pop`, `page` with `back`, `trailing`, `subtitle` and `depth` | Budget: Android system Back and iOS Simulator edge swipe |
| Tabs and drawers | | none |

## Platform APIs

Most platform services use effects. A confirmation is part of the view.

| React Native | State |
|---|---|
| `fetch`, `WebSocket` | [HTTP](./network) GET flow tested on Android, iOS Simulator and in the browser. WebSockets remain planned. |
| Timers | both: `clock.every`. `clock.after` is built on both and not yet seen running |
| `AppState` (foreground, background) | both: `app.state` |
| `Alert`, `ActionSheetIOS` | both: two-button `confirm` in Budget; choice sheets planned |
| `Appearance` (light or dark) | none |
| `Dimensions`, `PixelRatio` | none |
| `Keyboard` | none |
| `Linking` (open and receive URLs) | none |
| `Share` | none |
| `Vibration` | none |
| `AccessibilityInfo` | none |
| `BackHandler`, `ToastAndroid`, `PermissionsAndroid` | Android: [Contacts permission](./start#runtime-permissions) checked, denied and granted on the emulator. System Back works with the stack. Toasts remain planned. |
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
