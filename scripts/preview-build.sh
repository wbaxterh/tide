#!/usr/bin/env bash
# Builds the browser preview: an example's core as Wasm plus the web renderer.
# Usage: scripts/preview-build.sh [output directory] [sudoku|gallery|todo|budget|reports|probe]
set -euo pipefail
cd "$(dirname "$0")/.."
sdk="$PWD"
cd "${3:-$sdk}"

out="${1:-website/static/preview}"
app="${2:-sudoku}"
moon build --target wasm-gc --release
mkdir -p "$out"
cp "$sdk"/preview/{index.html,tide-preview.js,tide-preview.css,devices.js} "$out/"
cp -r "$sdk/preview/fonts" assets/images "$out/"
cp "_build/wasm-gc/release/build/examples/$app/web/web.wasm" "$out/app.wasm"
echo "preview: $out ($(wc -c < "$out/app.wasm") byte core)"
