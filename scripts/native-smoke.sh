#!/usr/bin/env bash
# Builds the Sudoku core as a native library and drives it from C, the
# same way the Android and iOS renderers will.
set -euo pipefail
cd "$(dirname "$0")/.."

moon_home="${MOON_HOME:-$HOME/.moon}"
build=_build/native/release/build/examples/sudoku/native
out="${TMPDIR:-/tmp}/tide-native-smoke"

moon build --target native --release

echo "== linked against the toolchain's archive"
cc -O2 -I "$moon_home/include" examples/sudoku/host/smoke.c "$build/native.a" -lm -o "$out"
"$out"

# The archive carries objects prebuilt for this machine, so a phone cannot
# use it. This link uses only C sources: the generated code plus the four
# runtime files it needs. The Android and iOS builds compile the same list.
echo "== linked from portable C sources"
runtime="$moon_home/lib/runtime"
cc -O2 -I "$moon_home/include" examples/sudoku/host/smoke.c "$build/native.c" \
  "$runtime/runtime.c" "$runtime/env.c" "$runtime/utf.c" "$runtime/backtrace.c" \
  -lm -o "$out-portable"
"$out-portable"
