#!/usr/bin/env bash
# Runs the XCUITest suite in the iOS Simulator: real presses on real buttons,
# found by their screen reader labels, the clock stopping in the background, and
# Apple's accessibility audit over three states of the game.
# Run scripts/ios-build.sh first. Usage: scripts/ios-touch.sh
set -uo pipefail
cd "$(dirname "$0")/.."

device="$(xcrun simctl list devices available | grep -E "^ +iPhone [0-9]+ \(" | tail -1 | grep -oE "[0-9A-F-]{36}")"
xcodebuild test -project ios/Sudoku.xcodeproj -scheme Sudoku \
  -destination "id=$device" -derivedDataPath ios/build > ios/test.log 2>&1
passed=$?
grep -E "error:|Test Case|XCTAssert|TideAudit|TEST (SUCCEEDED|FAILED)|Executed" ios/test.log | sort -u | head -80
[ "$passed" -eq 0 ] || { tail -30 ios/test.log; exit 1; }
echo "ios touch check passed"
