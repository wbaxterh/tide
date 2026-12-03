#!/usr/bin/env bash
# Builds the browser preview: the Sudoku core as Wasm plus the web renderer.
# Usage: scripts/preview-build.sh [output directory]
set -euo pipefail
cd "$(dirname "$0")/.."

out="${1:-website/static/preview}"
moon build --target wasm-gc --release
mkdir -p "$out"
cp preview/index.html preview/tide-preview.js preview/tide-preview.css "$out/"
cp -r preview/fonts "$out/"
cp _build/wasm-gc/release/build/examples/sudoku/web/web.wasm "$out/app.wasm"
echo "preview: $out ($(wc -c < "$out/app.wasm") byte core)"
