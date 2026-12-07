---
id: capabilities
title: Capabilities
description: What React Native can do on a phone, and where Tide stands on each.
---

Tide's goal is every native capability React Native has. This page is the
scoreboard for [requirement R18](./prd#capability-parity). The left column is
React Native's own core, plus the device features most apps add through Expo.

States: **done** (drawn on both platforms), **Android** (drawn by the Compose
renderer and seen working on the emulator, not on iOS), **core only** (in the
core and tested, not yet seen on a device), **planned**, **none**.

The work list behind this page, one issue per feature, is the
[functional spec](./spec).

## Summary

| Area | React Native items | Tide done | Android | Core only | Not yet |
|---|---|---|---|---|---|
| Components | 14 | 0 | 4 | 5 | 5 |
| Layout and style | 6 | 0 | 2 | 0 | 4 |
| Interaction | 6 | 0 | 2 | 1 | 3 |
| Platform APIs | 14 | 0 | 3 | 0 | 11 |
| Device features | 12 | 0 | 1 | 0 | 11 |

Nothing is **done** until both renderers draw it. The Compose renderer also
has code for the **core only** components, but Sudoku does not use them, so
nobody has seen them work. `image` shows its label only: there is no loader.

## Components

| React Native | Tide | State |
|---|---|---|
| `View` | `column`, `row` | Android |
| `Text` | `text` | Android |
| `Image` | `image` | core only |
| `TextInput` | `text_field` | core only |
| `ScrollView` | `list` | core only |
| `FlatList`, `SectionList` | `list`, without recycling | core only |
| `Pressable`, `Button` | `button` | Android |
| `Switch` | `toggle` | Android |
| spacing views | `spacer` | core only |
| grid (no React Native equivalent) | `grid` | Android |
| `Modal` | | none |
| `ActivityIndicator` | | none |
| `RefreshControl` | | none |
| `SafeAreaView`, `StatusBar` | renderer handles insets | planned |
| `KeyboardAvoidingView` | renderer handles the keyboard | planned |

## Layout and style

| React Native | Tide | State |
|---|---|---|
| Flexbox rows and columns | `row`, `column`, `spacing` | Android |
| Semantic color and weight | `tone` | Android |
| Sizing, alignment, weight | | none |
| Grids | needed for Sudoku | planned |
| Custom colors, fonts, borders | themes, not per-node styles | planned |
| Dark mode, dynamic type | renderer follows the system | planned |

## Interaction

| React Native | Tide | State |
|---|---|---|
| Press | `Tap` | Android |
| Text change | `Input` | core only |
| Value change | `Switch` | Android |
| `accessibilityActions` | `actions` on a button, sent as `Act` with the action's name | Android. Built for iOS, not yet shown there |
| `accessibilityState` (selected, disabled) | `selected` and `disabled` on a control | Android. Built for iOS, not yet shown there |
| Long press, swipe, drag | | none |
| `Animated`, layout animation | | none |
| Navigation stacks and tabs | | none |

## Platform APIs

All of these need effects (milestone M4): a way for `update` to ask the
platform for something and get a message back.

| React Native | State |
|---|---|
| `fetch`, `WebSocket` | planned (M4) |
| Timers | Android: `clock.every`, `clock.after` |
| `AppState` (foreground, background) | Android: `app.state` |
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
| Native modules (Turbo Modules) | Android: [calls](./architecture#reaching-the-phone) |

## Device features

React Native reaches these through community packages or Expo modules. Tide
reaches them through [calls](./architecture#reaching-the-phone): one module
per platform. Every **none** below is a module nobody has written yet, not
something the design cannot do.

| Feature | State |
|---|---|
| Key-value and file storage | Android: key-value only (`storage`) |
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
