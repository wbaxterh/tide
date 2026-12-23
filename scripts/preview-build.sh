#!/usr/bin/env bash
# Builds the browser preview: an example's core as Wasm plus the web renderer.
# Usage: scripts/preview-build.sh [output directory] [sudoku|gallery|todo|budget|reports|probe]
set -euo pipefail
cd "$(dirname "$0")/.."

out="${1:-website/static/preview}"
app="${2:-sudoku}"
moon build --target wasm-gc --release
mkdir -p "$out"
cp preview/index.html preview/tide-preview.js preview/tide-preview.css preview/devices.js "$out/"
cp -r preview/fonts assets/images "$out/"
cp "_build/wasm-gc/release/build/examples/$app/web/web.wasm" "$out/app.wasm"
echo "preview: $out ($(wc -c < "$out/app.wasm") byte core)"
