#!/usr/bin/env bash
# Runs the Sudoku app in the iOS Simulator and fails loudly. It proves, on iOS:
# the MoonBit core links and runs, the first screen draws, a tap reaches the
# core and its patches are applied, a native timer streams in, a call to a
# native module survives the app being killed, and a game played to the end is
# recorded as a win that is still there after the app is killed.
#
# The taps are made by the app itself (-tide.tap), not by a finger: this does
# not prove touch handling. Usage: scripts/ios-check.sh [output directory]
set -euo pipefail
cd "$(dirname "$0")/.."

out="${1:-ios/build/check}"
bundle=com.hubersoftware.sudoku
app=ios/build/Build/Products/Debug-iphonesimulator/Sudoku.app
mkdir -p "$out"

device="$(xcrun simctl list devices available | grep -E "^ +iPhone [0-9]+ \(" | tail -1 | grep -oE "[0-9A-F-]{36}")"
echo "simulator: $(xcrun simctl list devices available | grep "$device" | sed 's/ (.*//' | xargs)"
xcrun simctl boot "$device" 2>/dev/null || true
xcrun simctl bootstatus "$device" -b >/dev/null
xcrun simctl uninstall "$device" "$bundle" 2>/dev/null || true
xcrun simctl install "$device" "$app"

documents() { echo "$(xcrun simctl get_app_container "$device" "$bundle" data)/Documents"; }
outline() { cat "$(documents)/tide-outline.txt" 2>/dev/null || true; }
# Stops the app and forgets the outline it wrote, so the next one read was written after the next launch.
stop() { xcrun simctl terminate "$device" "$bundle"; rm -f "$(documents)/tide-outline.txt"; }
wait_for() {
  for _ in $(seq 1 "${2:-40}"); do
    if outline | grep -q "$1"; then return 0; fi
    sleep 1
  done
  echo "not on screen after ${2:-40}s: $1"; outline | head -20; exit 1
}
clock() { outline | sed -n 's/.*#clock "\([0-9]*\):\([0-9]*\)".*/\1 \2/p' | awk '{print $1 * 60 + $2}'; }
step() { echo "ok   $1"; }

xcrun simctl launch "$device" "$bundle" -tide.layout YES >/dev/null
wait_for '#status "41 to go"'
step "first screen drawn from the core: 41 to go"
cp "$(xcrun simctl get_app_container "$device" "$bundle" data)/Documents/tide-layout.json" "$out/ios-layout.json"
xcrun simctl io "$device" screenshot "$out/ios-first.png" >/dev/null 2>&1

stop
xcrun simctl launch "$device" "$bundle" -tide.layout YES -tide.tap cell-0,digit-7 >/dev/null
wait_for '#cell-0 "7"'
wait_for '#status "40 to go"'
step "taps reached the core and its patches were applied: 40 to go"

first="$(clock)"; sleep 4; later="$(clock)"
if [ "$later" -lt $((first + 2)) ] || [ "$later" -gt $((first + 8)) ]; then
  echo "the clock should tick once a second: ${first}s then ${later}s four seconds later"; exit 1
fi
step "a native timer streams into the core: ${first}s then ${later}s"
xcrun simctl io "$device" screenshot "$out/ios-played.png" >/dev/null 2>&1

stop
xcrun simctl launch "$device" "$bundle" -tide.layout YES >/dev/null
wait_for '#cell-0 "7"'
step "the game came back from storage after the app was killed"

# Spec S-03. A whole game: the win is counted at its level with its time, and
# the record outlives the app. The app makes the taps itself, as above.
stop
xcrun simctl launch "$device" "$bundle" -tide.layout YES -tide.reset YES >/dev/null
wait_for '#status "41 to go"'
wait_for '#record "Easy: no wins yet"'
keys="$(outline | python3 scripts/sudoku_solve.py)"
stop
xcrun simctl launch "$device" "$bundle" -tide.layout YES -tide.reset YES -tide.tap "$keys" >/dev/null
wait_for '#status "Solved"' 90
wait_for '#record "Easy: 1 won, best [0-9]*:[0-9][0-9]"'
record="$(outline | sed -n 's/.*#record "\(.*\)".*/\1/p')"
step "$(echo "$keys" | tr ',' '\n' | grep -c digit) digits placed won the game: $record"
xcrun simctl io "$device" screenshot "$out/ios-won.png" >/dev/null 2>&1
stop
xcrun simctl launch "$device" "$bundle" -tide.layout YES -tide.tap new-game >/dev/null
wait_for '#status "41 to go"'
wait_for "#record \"$record\""
step "the record came back from storage after the app was killed and outlived the game"

xcrun simctl ui "$device" appearance dark
sleep 2
xcrun simctl io "$device" screenshot "$out/ios-dark.png" >/dev/null 2>&1
xcrun simctl ui "$device" appearance light
echo "ios check passed"
