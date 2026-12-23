---
id: preview
title: Live preview
description: The real app core, compiled to Wasm, drawn in an iOS skin and an Android skin side by side.
---

**[Open the live preview](pathname:///tide/preview/)**

![Sudoku in the iOS skin and the Android skin](/img/preview.png)

The preview runs the same Sudoku core that ships in the Android app. It is
compiled to a Wasm module and drawn twice in the page. A tap on either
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
| Android layout measured against the emulator | yes, see below |
| Android type | Roboto is bundled, so glyphs match |
| iOS layout measured against the Simulator | yes, see below |
| iOS type | line heights match; glyphs do not off a Mac, where San Francisco is missing |
| Colour and pixels compared | not yet ([T-14](./spec)) |
| Device choice, text size, right-to-left | [six profiles and shared settings](#device-settings) |
| Live reload while editing | [starter and gallery](#live-reload) (T-17) |

## Device settings

Run `./tide run web budget` and edit a category. Pick **iPhone SE 3**
and **Compact 320**, set text to **125%** and switch to dark mode.
Rotate both phones to check the draft with less vertical space.
**Defaults** resets the settings without clearing the draft.

![Budget draft on two compact screens with dark mode and 125% text](/img/preview-devices.png)

Copy the URL to share the settings. It does not include the app model.
The same options work in the [headless command](#drive-it-from-a-script-or-an-agent):

```sh
node scripts/preview-drive.mjs --app budget --ios se --android compact \
  --text 125 --orientation landscape --locale ar-EG --dir rtl --theme dark --shots out
```

| Option | Values |
|---|---|
| `ios` | `iphone16` (393 × 852), `se` (375 × 667), `max` (440 × 956) |
| `android` | `pixel8` (412 × 915), `pixel4a` (393 × 851), `compact` (320 × 640) |
| `orientation` | `portrait`, `landscape` |
| `text` | `85`, `100`, `125`, `150`, `200` percent |
| `locale` | `en-US`, `en-GB`, `de-DE`, `fr-FR`, `ja-JP`, `ar-EG`, `he-IL` |
| `dir` | `auto` follows the locale, `ltr` and `rtl` override it |
| `theme` | `light`, `dark` |

The dimensions above are portrait points or dp. The frames approximate
safe areas, cutouts and system bars. Text scaling affects app typography;
square grid digits still fit their cells. Locale sets the language of each
skin and formats its clock. It does not translate strings supplied by the app.
Use `?bare=ios&width=393` for an unframed measurement without these controls.

## How close it is

Both renderers can report where they laid out every node. `scripts/fidelity.py`
compares the two for the same screen, in dp.

| Android skin against a Pixel emulator, API 35, 411 dp wide | Result |
|---|---|
| Before measuring | mean 3.9 dp off, worst 13 dp |
| Now, over 126 nodes and 504 measurements | mean 0.2 dp, worst 0.8 dp, all within 1 dp |
| Now, on a screen 320 dp wide at 440 dpi | mean 0.2 dp, worst 0.9 dp, all within 1 dp |

| iOS skin against the iPhone 16 Simulator, 393 points wide | Result |
|---|---|
| Before measuring | mean 2.7 points off, worst 14 |
| Now | mean 0.1 points, worst 0.2, all within 1 |

The first run was wrong in ways nobody had seen by eye: Material gives a button
a 48 dp touch target, body text a 24 dp line, and the preview modelled neither.
The small screen then showed two faults in the Android renderer itself: a screen
taller than the phone could not be scrolled, and a grid whose width did not
divide evenly grew a little with every row. Both are fixed. What is left is
the phone rounding each edge to a whole pixel.

On iOS the whole gap was text: the system font sets a 17 point line 20.3 points
tall, and the preview had guessed 23.8.

`scripts/fidelity-check.sh` and `scripts/ios-fidelity.sh` run this in CI against
the emulator and the Simulator with a 2 dp limit, so the preview cannot drift
from either phone unnoticed.

This measures layout on one screen of one app on two screen sizes. Colour, pressed
states and motion are not measured, and no physical phone has been compared.

```bash
adb shell am start -n com.hubersoftware.sudoku/.MainActivity --ez tide.layout true
adb shell run-as com.hubersoftware.sudoku cat files/tide-layout.json > device.json
chrome --headless --dump-dom "http://127.0.0.1:8791/?bare=android&width=411.43&bounds" > preview.html
scripts/fidelity.py device.json preview.html 2.5
```

## Device features

An app reaches the phone through named modules, and the preview supplies a
browser twin for each one, with the same names and answers.

| Module | On Android | In the preview |
|---|---|---|
| `storage` | SharedPreferences | localStorage, cleared by **Reset app data** |
| `clock` | Handler timers | browser timers |
| `app.state` | activity start and stop | tab visibility, or **Send to background** |

Camera, location, clipboard, share and the rest get a twin as each module is
built ([T-16](./spec)). A module without a twin fails its call with an error
the app can handle, as a phone without that hardware would.

## Run it

```bash
scripts/preview-build.sh out
python3 -m http.server --directory out 8791
```

## Live reload

Run `./tide run web gallery --watch` or use a [new starter](./start).
Type a name in Gallery, change a label in `examples/gallery/gallery.mbt`
and save. Both skins redraw with the same name. A browser refresh starts
the app from `init`.

The CLI watches the core and app package's top-level MoonBit sources and
package files. It builds a temporary copy with a web adapter that can
save and restore the model as JSON. For a custom record model, import
`moonbitlang/core/json` and derive `@json.ToJson` and `@json.FromJson`.
The snapshot stays in the tab. Tide takes it after loading the new Wasm,
so taps during compilation count too.

If a build fails, check the terminal for compiler output. If the new
model cannot read the old JSON, undo the incompatible edit or refresh
to discard the old state. In both cases the old app keeps running.

Watch mode supports the standard pure starter and Gallery adapters.
For apps with effects, additional local packages or custom entry points,
use `./tide run web NAME` and restart after edits. To see the same starter
in platform controls, try [native hot reload](./start#native-hot-reload).

## Inspector

```sh
./tide run web budget --inspect
```

Change the category to `Surf trips` and tap **Save**. Select the `Name`
step to see the draft before the save. Select `Save` to see the new
starting value, the `storage.set` call and the patches sent to both skins.

![Budget running beside the inspector, with Save selected and the resulting model visible](/img/preview-inspector.png)

| View | What it shows |
|---|---|
| Model | MoonBit's debug representation after that step |
| Calls | Outgoing calls and subscriptions that started or stopped |
| Patches | Ordered changes to the screen |
| Request | The incoming event, module reply or stream signal |

Selecting a step pins its details while the app keeps running. **Live**
follows new steps. **Clear** empties the trace without resetting the app.
The tab keeps the latest 100 steps in `tide.history`, including field
values and module payloads. If a pinned step expires, Live resumes.

The local CLI instruments a temporary copy of the standard web adapter.
The model and messages must implement `Debug`. New starters and the
bundled examples already do. Use `./tide run web gallery --watch --inspect`
to see a `Reload` step after each successful save. Static builds omit
the model and message hooks.

## Drive it from a script or an agent

One command taps nodes by key, prints the screen as text and saves a picture
of each skin, with no window and no emulator. It takes about three seconds.

```bash
node scripts/preview-drive.mjs --tap level-Hard,cell-0,digit-7 --shots out
```

```
Column
  Text "Sudoku"
  Row
    Button #level-Easy "Easy"
    Button #level-Medium "Medium"
    Button #level-Hard "Hard"
  Row
    Text #status "52 to go"
    Text #clock "0:00"
  ...
saved out/ios.png
saved out/android.png
```

It builds the preview first, or takes one already built with `--site`, and
`--theme dark` starts dark. The run fails if a key is not on screen or the
core refuses an event. The clock is stopped, so the same taps give the same
screen every time; an app's timers are therefore not exercised this way. It
needs Chrome and Node 22.

`key=text` in the list of taps types into a field, so a form can be driven
too: `--app todo --tap draft=Milk,add`.

The same things can be done by hand in the page:

| Do | How |
|---|---|
| Tap keys after loading | `?tap=level-Hard,cell-1` in the address |
| Stop the clock | `?still` |
| Start dark | `?theme=dark` |
| One skin, unframed, at a device width | `?bare=android&width=411.43` |
| Tap from the console | `tide.tap("digit-7")` |
| Type from the console | `tide.type("draft", "Milk")` |
| Read the screen as text | `tide.outline()` |
| See every message and reply | `tide.log` |

## How it is checked

`scripts/preview-check.mjs` runs in the gate. It drives the Wasm core through
taps, calls and streams, then requires the tree this renderer built from
patches to equal the core's own screen. That is the same contract the native
renderers rely on. In the gallery it also checks that moving the Name field
retains the same screen node and the next edit uses the new path.

`scripts/preview-drive-check.sh` also runs in the gate. It runs the command
above and requires the text to show the three taps, both pictures to be the
size of a phone, and a tap on a missing key to fail.
