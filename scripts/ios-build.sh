#!/usr/bin/env bash
# Builds the Sudoku iOS app for the Simulator: MoonBit core to C, then the C and
# the SwiftUI shell with Xcode. Needs macOS with Xcode, moon and xcodegen.
# Usage: scripts/ios-build.sh [sudoku|gallery|todo|budget|reports|notes]
# `gallery` puts the gallery of every component in the same shell, for scripts/ios-touch.sh gallery.
# `todo` puts the to-do list there, whose list fills, for scripts/ios-touch.sh todo.
set -euo pipefail
cd "$(dirname "$0")/.."

moon_home="${MOON_HOME:-$HOME/.moon}"
runtime="$moon_home/lib/runtime"
app="${1:-sudoku}"
generated="_build/native/release/build/examples/$app/native/native.c"

moon build --target native --release

# Xcode compiles the core's C and the MoonBit runtime as part of the app.
rm -rf ios/Generated
mkdir -p ios/Generated
cp "$generated" "$runtime/runtime.c" "$runtime/env.c" "$runtime/utf.c" "$runtime/backtrace.c" ios/Generated/
cp -R "$moon_home/include" ios/Generated/include

(cd ios && xcodegen generate --quiet)
set +e
xcodebuild -project ios/Sudoku.xcodeproj -scheme Sudoku -configuration Debug \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath ios/build CODE_SIGNING_ALLOWED=NO \
  "PRODUCT_BUNDLE_IDENTIFIER=${TIDE_APP_ID:-com.hubersoftware.sudoku}" \
  "INFOPLIST_KEY_CFBundleDisplayName=${TIDE_APP_NAME:-Sudoku}" build > ios/build.log 2>&1
built=$?
set -e
grep -E "error:|BUILD (SUCCEEDED|FAILED)" ios/build.log | sort -u | head -60 || true
[ "$built" -eq 0 ] || exit 1
test -d ios/build/Build/Products/Debug-iphonesimulator/Sudoku.app
echo "app: ios/build/Build/Products/Debug-iphonesimulator/Sudoku.app"
