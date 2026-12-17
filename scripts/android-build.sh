#!/usr/bin/env bash
# Builds the Sudoku Android app: MoonBit core to C, C to a shared library
# per ABI with the NDK, then the Kotlin shell with Gradle.
# Usage: scripts/android-build.sh [debug|release] [sudoku|gallery|todo|budget|reports]
# The second argument puts another example's core in the same shell: the gallery
# of every component, which scripts/android-gallery-check.py reads off a device,
# or the to-do list, whose list fills, which scripts/android-todo-check.py reads.
# A release build is minified and makes an APK and a store bundle. It is signed
# with the upload key named by TIDE_KEYSTORE, TIDE_KEYSTORE_PASSWORD and
# TIDE_KEY_ALIAS, or with the debug key when those are not set.
set -euo pipefail
variant="${1:-debug}"
app="${2:-sudoku}"
cd "$(dirname "$0")/.."

: "${ANDROID_NDK_HOME:?set ANDROID_NDK_HOME, or source your Android environment first}"
moon_home="${MOON_HOME:-$HOME/.moon}"
runtime="$moon_home/lib/runtime"
generated="_build/native/release/build/examples/$app/native/native.c"
toolchain="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64/bin"
min_api=28 # the MoonBit runtime calls getentropy, which Android has from API 28

moon build --target native --release

for pair in "arm64-v8a aarch64" "x86_64 x86_64"; do
  set -- $pair
  out="android/app/src/main/jniLibs/$1"
  mkdir -p "$out"
  "$toolchain/$2-linux-android$min_api-clang" -O2 -fPIC -shared \
    -I "$moon_home/include" \
    android/app/src/main/c/tide_jni.c "$generated" \
    "$runtime/runtime.c" "$runtime/env.c" "$runtime/utf.c" "$runtime/backtrace.c" \
    -lm -o "$out/libtide.so"
  echo "built $out/libtide.so"
done

if [ "$variant" = release ]; then
  (cd android && ./gradlew --no-daemon assembleRelease bundleRelease)
  echo "apk: android/app/build/outputs/apk/release/app-release.apk"
  echo "bundle: android/app/build/outputs/bundle/release/app-release.aab"
  if [ -z "${TIDE_KEYSTORE:-}" ]; then
    echo "signed with the debug key: fine for testing, not accepted by the store"
  fi
else
  (cd android && ./gradlew --no-daemon assembleDebug)
  echo "apk: android/app/build/outputs/apk/debug/app-debug.apk"
fi
