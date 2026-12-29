---
id: ios
title: From a Mac to TestFlight
sidebar_label: iPhone and TestFlight
description: Run Tide on a Mac, check Sudoku on an iPhone and prepare a signed archive for TestFlight.
---

Start with [Sudoku](./sudoku). The same MoonBit app runs in the Simulator,
on a connected phone and in the archive. Use the **framework checkout**
for these steps. The published 0.1.0 SDK has the Simulator command but
does not include Sudoku or the iOS release command.

## Run on a Mac

Install full Xcode, open it once and install an iPhone runtime in
**Xcode → Settings → Components**. Use Xcode 26 or newer with the iOS 26
SDK or newer for uploads. Check [Apple's current requirements](https://developer.apple.com/news/upcoming-requirements/)
before submitting. The app's deployment target is iOS 16.

```sh
brew install xcodegen
git clone https://github.com/wbaxterh/tide.git
cd tide
version="$(sed -n 's/^moonbit=//p' toolchain.lock)"
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash -s -- "$version"
export PATH="$HOME/.moon/bin:$PATH"
xcodebuild -version
xcrun simctl list devices available
moon test examples/sudoku
./tide run ios sudoku
```

If you already have Tide, use `git pull --ff-only` on `main` instead of
cloning again. If `xcodebuild` reports Command Line Tools, choose the
installed Xcode under **Settings → Locations → Command Line Tools**.

Expect a nine-by-nine board. Select a blank cell, enter a digit, undo it
and try Notes. Press Home, reopen the app and check the timer. Quit and
relaunch to check the saved board. `--device` selects a Simulator UDID,
not a connected phone. For a second smoke test, run `./tide run ios budget`
and check validation, saved history and swipe back.

## Run on an iPhone

1. Add your Apple Account in Xcode. Connect and trust the iPhone, enable
   Developer Mode on the phone and select it as the run destination.
2. Open the generated project from the repository root:

   ```sh
   ./tide prebuild sudoku
   open _build/tide/sudoku/ios/TideApp.xcodeproj
   ```

3. Select **TideApp → Signing & Capabilities**, enable automatic signing
   and choose your team. Check that your team owns `com.hubersoftware.sudoku`
   before registering it. For a personal trial use a unique temporary ID
   in Xcode instead. Choose **Product → Run**.
4. Repeat the board and restart checks in airplane mode. Try dark mode,
   large text and VoiceOver. Listen for the row, column, value and selection
   of a cell. Record the iPhone model, iOS version and `git rev-parse HEAD`
   with the results for [#79](https://github.com/wbaxterh/tide/issues/79).

The next prebuild, build or run replaces the generated project. The
persistent name, ID, icon and permissions live in `examples/sudoku/tide.json`.
Changing the ID creates a separate app with its own saved game.

## Make a signed archive

Use an Apple Developer Program team with access to the app ID. In App Store
Connect create the iOS app record using that same ID. Check the listing
name and seller details before reserving them. Sign in to Xcode on the
Mac that will build the archive. No certificates or credentials go into Git.

Replace the team placeholder with the ten-character Team ID from your
membership details. Use the app's version, independent of Tide's SDK version.

```sh
export TIDE_IOS_TEAM='<your team ID>'
export TIDE_IOS_VERSION=1.0.0
export TIDE_IOS_BUILD=1
./tide build ios sudoku --release
open _build/tide/sudoku/sudoku-1.0.0-1.xcarchive
```

The command regenerates the project, lets Xcode manage provisioning,
archives for iPhone and verifies the signature and team. It stops on a
signing error. Increment `TIDE_IOS_BUILD` for each new upload and open the
path printed by the command. Keep a copy of the archive and symbols outside
`_build/`. A regular `./tide build ios sudoku` produces a Simulator app.

## TestFlight and App Review

1. In Xcode Organizer select the archive, **Validate App**, then
   **Distribute App → App Store Connect → Upload**. Xcode handles
   distribution signing. Resolve validation warnings before release.
2. After processing, answer the export compliance questions for the
   actual binary. Add the build to an internal TestFlight group, install it
   on an iPhone and repeat the offline and restart checks. Test an upgrade
   from an earlier build to check that saved progress survives.
3. Prepare screenshots from the final UI, a support URL, a public privacy
   policy, age rating, category, review contact and app privacy answers.
   Tide declares its app-local UserDefaults use in `PrivacyInfo.xcprivacy`.
   Review the archive's privacy report against all code and SDKs included
   in the app before completing the questionnaire.
4. Select the tested build in App Store Connect. Set availability and
   pricing, choose manual release if you want to control launch day and
   submit for review. A TestFlight upload does not publish an app.

Track [signing](https://github.com/wbaxterh/tide/issues/84),
[store assets](https://github.com/wbaxterh/tide/issues/112) and
[store release](https://github.com/wbaxterh/tide/issues/113) separately.
See [Apple's TestFlight overview](https://developer.apple.com/testflight/)
and [App Store Connect help](https://developer.apple.com/help/app-store-connect/).
