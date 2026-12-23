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
under WSL2. The CLI runs from a Tide checkout. It uses the project's
MoonBit version and native hosts.

```sh
git clone https://github.com/wbaxterh/tide.git
cd tide
version="$(sed -n 's/^moonbit=//p' toolchain.lock)"
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash -s -- "$version"
export PATH="$HOME/.moon/bin:$PATH"
```

## Create, test and preview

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
| `web/` and `native/` | Generated entry points that expose the same app to each host |

Add two glasses, change `Daily water tracker` in `app.mbt` and save.
Both titles update and the count stays at two. From inside `examples/harbor`,
`../../tide run web --watch` infers the app name. See
[live reload](./preview#live-reload) for model and package requirements.

Add `--inspect` to follow each `Add` or `Reset` message and the resulting
count in the [inspector](./preview#inspector).

## Android

Use Linux x86-64 or WSL2. Install JDK 17 and Android SDK command-line
tools. Put `sdkmanager`, `avdmanager`, `emulator` and `adb` on `PATH`.
Set `ANDROID_HOME` to the SDK directory. Accept the SDK licenses and
install the build tools, NDK and a system image:

```sh
sdkmanager --licenses
sdkmanager "platform-tools" "platforms;android-35" "build-tools;35.0.0" \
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

On macOS install Xcode, an iPhone Simulator runtime and XcodeGen
(`brew install xcodegen`). Open Xcode once to finish setup.

```sh
./tide run ios harbor
```

Tide uses a booted iPhone Simulator or boots an available one. To select
one, find its UDID with `xcrun simctl list devices available` and pass
`--device UDID`.

## Build without launching

| Command | Output under `_build/tide/harbor/` |
|---|---|
| `./tide build web harbor` | `web/` with HTML, renderer, assets and Wasm |
| `./tide build android harbor` | `harbor-debug.apk` |
| `./tide build android harbor --release` | `harbor-release.apk` and `harbor-release.aab` |
| `./tide build ios harbor` | `harbor.app` for the Simulator |

The CLI uses `dev.tide.appharbor` as the development identifier and
preview storage namespace. Each app has its own saved data. Apps share
the checkout's native build directories, so run one native build at a time.
The Android release uses the debug key unless you configure the [upload
key](./sudoku). The iOS output is a Simulator build.

For a larger example, try `./tide run web budget` or follow the
[collection editor tutorial](./editor).
