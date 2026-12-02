#!/usr/bin/env bash
# Builds the Sudoku Android app: MoonBit core to C, C to a shared library
# per ABI with the NDK, then the Kotlin shell with Gradle.
set -euo pipefail
cd "$(dirname "$0")/.."

: "${ANDROID_NDK_HOME:?set ANDROID_NDK_HOME, or source your Android environment first}"
moon_home="${MOON_HOME:-$HOME/.moon}"
runtime="$moon_home/lib/runtime"
generated=_build/native/release/build/examples/sudoku/native/native.c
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

(cd android && ./gradlew --no-daemon assembleDebug)
echo "apk: android/app/build/outputs/apk/debug/app-debug.apk"
