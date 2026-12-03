#!/usr/bin/env bash
# Measures the preview's iOS skin against a layout report from the iOS app
# (spec T-14). Prints the difference. Pass a limit in dp to make it fail.
# Usage: scripts/ios-fidelity.sh ios-layout.json [limit]
set -euo pipefail
cd "$(dirname "$0")/.."

report="$1"
limit="${2:-}"
chrome="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
work="$(mktemp -d)"
trap 'kill "${server:-}" 2>/dev/null || true; rm -rf "$work"' EXIT

# The app pads its root by 12 points on each side, and so does the preview.
width="$(python3 -c "import json; print(json.load(open('$report'))[''][2] + 24)")"

scripts/preview-build.sh "$work/site" >/dev/null
port=8794
python3 -m http.server --directory "$work/site" --bind 127.0.0.1 "$port" >/dev/null 2>&1 &
server=$!
sleep 1
for _ in 1 2 3; do
  "$chrome" --headless=new --no-sandbox --disable-gpu --user-data-dir="$work/profile" \
    --virtual-time-budget=10000 --window-size=600,1200 --dump-dom \
    "http://127.0.0.1:$port/index.html?bare=ios&width=$width&bounds" > "$work/preview.html" 2>/dev/null || true
  if grep -q 'id="bounds"' "$work/preview.html"; then break; fi
done

echo "device: ${width} points wide"
python3 scripts/fidelity.py "$report" "$work/preview.html" $limit
