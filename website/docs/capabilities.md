---
id: capabilities
title: Capabilities
description: What React Native can do on a phone, and where Tide stands on each.
---

Tide's goal is every native capability React Native has. This page is the
scoreboard for [requirement R18](./prd#capability-parity). The left column is
React Native's own core, plus the device features most apps add through Expo.

States: **done** (in the core and tested), **core only** (in the core, no
renderer draws it yet), **planned** (designed or scheduled), **none**.

## Summary

| Area | React Native items | Tide done | Core only | Not yet |
|---|---|---|---|---|
| Components | 14 | 0 | 9 | 5 |
| Layout and style | 6 | 0 | 2 | 4 |
| Interaction | 6 | 0 | 3 | 3 |
| Platform APIs | 14 | 0 | 0 | 14 |
| Device features | 12 | 0 | 0 | 12 |

Nothing is **done** until a renderer draws it on a phone. That is milestone M2.

## Components

| React Native | Tide | State |
|---|---|---|
| `View` | `column`, `row` | core only |
| `Text` | `text` | core only |
| `Image` | `image` | core only |
| `TextInput` | `text_field` | core only |
| `ScrollView` | `list` | core only |
| `FlatList`, `SectionList` | `list`, without recycling | core only |
| `Pressable`, `Button` | `button` | core only |
| `Switch` | `toggle` | core only |
| spacing views | `spacer` | core only |
| `Modal` | | none |
| `ActivityIndicator` | | none |
| `RefreshControl` | | none |
| `SafeAreaView`, `StatusBar` | renderer handles insets | planned |
| `KeyboardAvoidingView` | renderer handles the keyboard | planned |

## Layout and style

| React Native | Tide | State |
|---|---|---|
| Flexbox rows and columns | `row`, `column`, `spacing` | core only |
| Semantic color and weight | `tone` | core only |
| Sizing, alignment, weight | | none |
| Grids | needed for Sudoku | planned |
| Custom colors, fonts, borders | themes, not per-node styles | planned |
| Dark mode, dynamic type | renderer follows the system | planned |

## Interaction

| React Native | Tide | State |
|---|---|---|
| Press | `Tap` | core only |
| Text change | `Input` | core only |
| Value change | `Switch` | core only |
| Long press, swipe, drag | | none |
| `Animated`, layout animation | | none |
| Navigation stacks and tabs | | none |

## Platform APIs

All of these need effects (milestone M4): a way for `update` to ask the
platform for something and get a message back.

| React Native | State |
|---|---|
| `fetch`, `WebSocket` | planned (M4) |
| Timers | planned (M4) |
| `AppState` (foreground, background) | planned (M4) |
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
| Native modules (Turbo Modules) | planned: [R14](./prd#shipping) |

## Device features

React Native reaches these through community packages or Expo modules. Tide
will reach them through the same effect mechanism, one binding per platform.

| Feature | State |
|---|---|
| Key-value and file storage | planned (M4) |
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

1. Renderers turn every **core only** row into **done**.
2. Effects (M4) open the platform API rows.
3. Each remaining row is one small binding per platform, written when an app
   needs it. An agent can write a binding on demand; the cost is counted in the
   [benchmark](./prd#the-benchmark-that-decides-it).
