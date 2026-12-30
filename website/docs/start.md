---
id: start
title: Create your first Tide app
sidebar_label: Get started
description: Create a MoonBit water tracker, test it and run it in the browser or on a native emulator.
---

Build **Harbor**, a daily water tracker. Tap Add a glass to fill the bar.
At eight glasses the button switches off. Reset starts a new day.

## Install the tools

Use Bash with Git, Python 3.9 or newer and `curl`. On Windows use Ubuntu
under WSL2. Install the MoonBit toolchain used by Tide 0.1.0:

```sh
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash -s -- "1.0.0-rc1+3c0520448"
export PATH="$HOME/.moon/bin:$PATH"
```

## Independent project

Start in an empty parent directory. The [Mooncakes package](https://mooncakes.io/docs/wbaxterh/tide)
includes the CLI and both native renderers.

```sh
mkdir harbor && cd harbor
echo 'name = "local/harbor"' > moon.mod
moon add wbaxterh/tide@0.1.0
python3 .mooncakes/wbaxterh/tide/tide new harbor
moon test examples/harbor
./tide run web harbor --watch
```

Commit `moon.mod`, `tide`, `.gitignore`, `assets/` and `examples/`.
After cloning your app run `moon check` to restore `.mooncakes/`.
Keep images in `assets/images/`. Use `./tide new second` to add another
app. The launcher uses the installed dependency, so the CLI, core and
renderers upgrade together. Review the [changelog](https://github.com/wbaxterh/tide/blob/main/CHANGELOG.md)
before changing versions. During 0.x a minor version can break compatibility.

## Framework checkout

Use this path instead if you want the example apps or framework tests.

```sh
git clone https://github.com/wbaxterh/tide.git
cd tide
version="$(sed -n 's/^moonbit=//p' toolchain.lock)"
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash -s -- "$version"
export PATH="$HOME/.moon/bin:$PATH"
```

Create the same starter in the checkout:

```sh
./tide new harbor
moon test examples/harbor
./tide run web harbor --watch
```

Open `http://127.0.0.1:8080/` in a current Chromium browser. The two
skins share one model. Adding a glass on either side updates both.
Use `--port 8081` if the port is taken. Stop the server with Ctrl+C.

Choose a name of up to 40 lowercase letters and digits, starting with
a letter. `new` refuses to overwrite an existing app.

| File in `examples/harbor/` | What to change |
|---|---|
| `app.mbt` | Model, messages, update rules and screen |
| `app_wbtest.mbt` | Expected results after tapping controls |
| `tide.json` and `icon.png` | Installed app identity, permissions and artwork |
| `web/` and `native/` | Generated entry points that expose the same app to each host |

Add two glasses, change `Daily water tracker` in `app.mbt` and save.
Both titles update and the count stays at two. From inside `examples/harbor`,
`../../tide run web --watch` infers the app name. See
[live reload](./preview#live-reload) for model and package requirements.

Add `--inspect` to follow each `Add` or `Reset` message and the resulting
count in the [inspector](./preview#inspector).

## Agent kit

Open `examples/harbor/` as the coding agent's working directory. Try:

> Add an Undo button to Harbor. Disable it at zero. Test Add, Undo and Reset.

`AGENTS.md` covers the starter and common controls. For a larger change,
load `.agents/skills/tide-app/SKILL.md` in an agent that supports project
skills. It contains the complete compact interface and a key to its notation.
For tools that take a single text file, use `llms.txt` instead. It combines
the instructions and reference. You only need one copy of the reference.

New apps get the current version at creation. Existing apps keep their own
instructions. After a framework upgrade, compare with the latest
[llms.txt](https://wbaxterh.github.io/tide/agent/llms.txt) or run
`python3 scripts/agent_kit.py page` from the checkout to regenerate
`website/static/agent/llms.txt` for your revision. See the [API](./api) for
tested examples and full MoonBit syntax.

## Native projects

Edit `examples/harbor/tide.json` to brand the installed app. The name
on the home screen is independent of the page title in `app.mbt`.

```json
{
  "name": "Harbor & Coast",
  "id": "com.example.harbor",
  "icon": "icon.png",
  "permissions": {
    "internet": true,
    "camera": "Attach a photo to your surf report."
  }
}
```

```sh
./tide prebuild harbor
```

Tide compiles the MoonBit core and generates two directories in
`_build/tide/harbor/`. `android/` contains a Gradle project with the
Compose host and JNI sources. `ios/` contains the SwiftUI host, asset
catalog and XcodeGen spec. On macOS, install XcodeGen first. Tide also
creates `TideApp.xcodeproj` there. On Linux you can inspect `project.json`;
building for the Simulator requires a Mac.

Keep the manifest and icon in source control. Native `run` and `build`
replace the selected project's generated directory. Rerun either command
after changing app code or settings. Other apps have separate directories.

Use a lowercase reverse-domain ID such as `com.example.harbor`. Each
segment starts with a letter and contains letters and digits. Choose an
opaque 1024 × 1024, 8-bit RGB PNG inside the app folder. The same file
supplies the Android launcher icon and iOS app icon.

| Permission | Android declaration | iOS purpose string |
|---|---|---|
| `internet` | `INTERNET` | None required. Set to `true` or omit. |
| `camera` | `CAMERA` | `NSCameraUsageDescription` |
| `microphone` | `RECORD_AUDIO` | `NSMicrophoneUsageDescription` |
| `location` | `ACCESS_COARSE_LOCATION`, `ACCESS_FINE_LOCATION` | `NSLocationWhenInUseUsageDescription` |
| `contacts` | `READ_CONTACTS` | `NSContactsUsageDescription` |

Give each permission except `internet` a short explanation for the person
using the app. Use `{}` for no requested permissions. Declarations do
not request access at runtime.

## Runtime permissions

Run `./tide run android access` or `./tide run ios access`. The example
checks Contacts on launch. Tap **Request access** to ask the OS, or
**Check again** after changing the app's permissions in Settings.
The example never reads contact data.

Use [`permission`](./api#permission) in `effects.at_start` or `effects.after`.
Add an `Answer(@tide.PermissionStatus)` message to your app and handle it
in `update`. A check is silent. Set `request=true` in response to a tap.

```moonbit
@tide.permission(Contacts, request=true, reply=fn(status) { Answer(status) })
```

`Camera`, `Microphone`, `Location` and `Contacts` match the lowercase
keys in `tide.json`. Internet access requires no runtime prompt.

| Result | What the app can do |
|---|---|
| `Granted` | Proceed with the requested access. |
| `Limited` | Use approximate location or only the contacts shared by the user. |
| `Denied` | Access is absent. The OS may decline to show another prompt. |
| `Restricted` | Respect a system restriction. |
| `Busy` | Wait for the outstanding prompt to finish. |
| `Unavailable` | Check the manifest and host. The browser returns this without prompting. |

## Android

Use Linux x86-64 or WSL2. Install JDK 17 and Android SDK command-line
tools. Put `sdkmanager`, `avdmanager`, `emulator` and `adb` on `PATH`.
Set `ANDROID_HOME` to the SDK directory. Accept the SDK licenses and
install the build tools, NDK and a system image:

```sh
sdkmanager --licenses
sdkmanager "platform-tools" "platforms;android-37.1" "build-tools;37.0.0" \
  "ndk;27.2.12479018" "emulator" "system-images;android-35;default;x86_64"
export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/27.2.12479018"
avdmanager create avd -n harbor -k "system-images;android-35;default;x86_64" -d pixel_3
emulator -avd harbor &
```

Once the home screen appears, run:

```sh
adb devices
./tide run android harbor
```

With several devices, add `--device emulator-5554` using the serial from
`adb devices`. For an existing Android environment you only need the run
command. The Android host builds ARM64 and x86-64 libraries.

## iOS Simulator

For a physical iPhone or a signed archive, follow
[From a Mac to TestFlight](./ios). Those steps use the framework checkout.

On macOS install Xcode, an iPhone Simulator runtime and XcodeGen
(`brew install xcodegen`). Open Xcode once to finish setup.

```sh
./tide run ios harbor
```

Tide uses a booted iPhone Simulator or boots an available one. To select
one, find its UDID with `xcrun simctl list devices available` and pass
`--device UDID`.

## Native hot reload

With Node 22.14 or newer and the platform tools above, start one session:

```sh
./tide run android harbor --watch
# Or on macOS:
./tide run ios harbor --watch
```

Tap **Add a glass** twice. In `examples/harbor/app.mbt`, change
`of 8 glasses` to `of 8 cups` and save. Look for **2 of 8 cups** without
reinstalling. The initial launch still builds and installs a debug app.

Compose or SwiftUI draws the controls. During watch mode Node runs the
MoonBit core as Wasm on your computer. Events and screen updates travel
over loopback, using `adb reverse` on Android. The temporary Android host
needs the Internet permission for this socket. Keep the terminal running.
Ctrl+C ends the session. Run again without `--watch` to install the
standalone app with the native core and your manifest permissions.

Use the standard pure starter or Gallery. Tide restores the JSON model
after each successful compile. A compiler error or incompatible model
leaves the last working version active. Fix the code or restart to reset
the model. A new screen tree can reset keyboard focus and scroll position.
Restart after editing the manifest, assets or native host.

## Build without launching

| Command | Output under `_build/tide/harbor/` |
|---|---|
| `./tide build web harbor` | `web/` with HTML, renderer, assets and Wasm |
| `./tide build android harbor` | `harbor-debug.apk` |
| `./tide build android harbor --release` | `harbor-release.apk` and `harbor-release.aab` |
| `./tide build ios harbor` | `harbor.app` for the Simulator |

The default development ID is `dev.tide.appharbor`. Changing `id` also
changes the preview storage namespace. Existing examples without a
manifest use their default development ID and the bundled Tide icon.
The Android release uses the debug key unless you configure the [upload
key](./sudoku). The iOS output above is a Simulator build. The framework
checkout also supports [signed iOS archives](./ios#make-a-signed-archive).

For a larger example, try `./tide run web budget` or follow the
[collection editor tutorial](./editor).
