#!/usr/bin/env bash
# Measures the preview's Android skin against the app on a running emulator or
# device (spec T-14) and fails if any node is laid out more than LIMIT dp away.
# Needs adb with the debug APK installed, moon, python3 and Chrome.
# Usage: scripts/fidelity-check.sh [limit in dp]
set -euo pipefail
cd "$(dirname "$0")/.."

limit="${1:-2}"
chrome="${CHROME:-google-chrome}"
package=com.hubersoftware.sudoku
work="$(mktemp -d)"
trap 'kill "${server:-}" 2>/dev/null || true; rm -rf "$work"' EXIT

# The device's width in dp is what the preview must be drawn at.
pixels="$(adb shell wm size | sed -n 's/.*: \([0-9]*\)x.*/\1/p' | tail -1)"
density="$(adb shell wm density | sed -n 's/.*: \([0-9]*\).*/\1/p' | tail -1)"
width="$(python3 -c "print(round($pixels * 160 / $density, 2))")"

adb shell cmd uimode night no >/dev/null
adb shell am force-stop "$package"
adb shell pm clear "$package" >/dev/null
adb shell am start -W -n "$package/.MainActivity" --ez tide.layout true >/dev/null
for _ in 1 2 3 4 5 6 7 8 9 10; do
  sleep 2
  adb shell run-as "$package" cat files/tide-layout.json > "$work/device.json" 2>/dev/null || true
  # The report is complete once it holds the number pad, the last thing laid out.
  if grep -q '"5/1/8"' "$work/device.json"; then break; fi
done

scripts/preview-build.sh "$work/site" >/dev/null
port=8793
python3 -m http.server --directory "$work/site" --bind 127.0.0.1 "$port" >/dev/null 2>&1 &
server=$!
sleep 1
# A cold browser can run out of its time budget before the core has loaded, so ask again.
for _ in 1 2 3; do
  "$chrome" --headless=new --no-sandbox --disable-gpu --user-data-dir="$work/profile"     --virtual-time-budget=10000 --window-size=600,1200 --dump-dom     "http://127.0.0.1:$port/index.html?bare=android&width=$width&bounds" > "$work/preview.html" 2>/dev/null || true
  if grep -q 'id="bounds"' "$work/preview.html"; then break; fi
done

echo "device: ${pixels}px wide at ${density}dpi, ${width} dp"
python3 scripts/fidelity.py "$work/device.json" "$work/preview.html" "$limit"
