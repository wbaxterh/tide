---
id: preview
title: Live preview
description: The real app core, compiled to Wasm, drawn in an iOS skin and an Android skin side by side.
---

**[Open the live preview](pathname:///tide/preview/)**

![Sudoku in the iOS skin and the Android skin](/img/preview.png)

The preview runs the same Sudoku core that ships in the Android app. It is
compiled to a 108 KB Wasm module and drawn twice in the page. A tap on either
phone goes to the one core, and both screens apply the same patches.

It is a third renderer, not an emulator. The real iOS Simulator cannot run
outside Xcode, and the Android emulator is a whole virtual machine.
[Dactyl](https://x.com/rough__sea/status/2091755677974983025) showed that
re-implementing the renderer in Wasm is the route that works, and Tide's
closed component set makes that renderer small.

## What it is and is not

| | State |
|---|---|
| The app's real logic, from the same source as the phone build | yes |
| Layout, tones, grid, highlighting, light and dark | yes |
| Storage, timers and app state, backed by the browser | yes |
| The platform's true controls and fonts | no: the skins imitate them |
| Checked against real device screenshots | not yet ([T-14](./spec)) |
| Device choice, text size, right-to-left | not yet (T-15) |
| Live reload while editing | not yet (T-17) |

Until T-14 is done, treat the preview as a guide to layout and behaviour and
keep checking on a device.

## Run it

```bash
scripts/preview-build.sh out
python3 -m http.server --directory out 8791
```

## Drive it from a script or an agent

| Do | How |
|---|---|
| Tap keys after loading | `?tap=level-Hard,cell-1` in the address |
| Start dark | `?theme=dark` |
| Tap from the console | `tide.tap("digit-7")` |
| Read the screen as text | `tide.outline()` |
| See every message and reply | `tide.log` |

## How it is checked

`scripts/preview-check.mjs` runs in the gate. It drives the Wasm core through
taps, calls and streams, then requires the tree this renderer built from
patches to equal the core's own screen. That is the same contract the native
renderers rely on.
