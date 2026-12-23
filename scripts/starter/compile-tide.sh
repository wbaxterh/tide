#!/usr/bin/env bash
# Gradle runs this in the generated app/ directory before packaging JNI libraries.
set -euo pipefail
: "${ANDROID_NDK_HOME:?set ANDROID_NDK_HOME to the Android NDK}"
bin="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64/bin"
for pair in "arm64-v8a aarch64" "x86_64 x86_64"; do
  set -- $pair
  out="src/main/jniLibs/$1"
  mkdir -p "$out"
  "$bin/$2-linux-android28-clang" -O2 -fPIC -shared -I ../Generated/include \
    src/main/c/tide_jni.c ../Generated/*.c -lm -o "$out/libtide.so"
done
