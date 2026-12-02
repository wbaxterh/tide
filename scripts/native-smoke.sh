#!/usr/bin/env bash
# Builds the Sudoku core as a native library and drives it from C, the
# same way the Android and iOS renderers will.
set -euo pipefail
cd "$(dirname "$0")/.."

moon_home="${MOON_HOME:-$HOME/.moon}"
lib=_build/native/release/build/examples/sudoku/native/native.a
out="${TMPDIR:-/tmp}/tide-native-smoke"

moon build --target native --release
cc -O2 -I "$moon_home/include" examples/sudoku/host/smoke.c "$lib" -lm -o "$out"
"$out"
