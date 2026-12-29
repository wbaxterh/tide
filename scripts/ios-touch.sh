#!/usr/bin/env bash
# Runs an XCUITest suite in the iOS Simulator. For Sudoku: real presses on real
# buttons, found by their screen reader labels, the clock stopping in the
# background, and Apple's accessibility audit over three states of the game.
# For the gallery: every component read off the Simulator, and the audit over it.
# For the to-do list: a list that fills, scrolled with the rest of the screen staying put.
# Run scripts/ios-build.sh with the same name first. A picture of the app's first
# screen is saved in ios/build/check.
# Usage: scripts/ios-touch.sh [sudoku|gallery|todo|budget|reports|notes]
set -uo pipefail
cd "$(dirname "$0")/.."

case "${1:-sudoku}" in
  sudoku) suite=SudokuUITests ;;
  gallery) suite=GalleryUITests ;;
  todo) suite=TodoUITests ;;
  budget) suite=BudgetUITests ;;
  reports) suite=ReportsUITests ;;
  notes) suite=NotesUITests ;;
  *) echo "usage: scripts/ios-touch.sh [sudoku|gallery|todo|budget|reports|notes]" >&2; exit 2 ;;
esac

device="$(xcrun simctl list devices available | grep -E "^ +iPhone [0-9]+ \(" | tail -1 | grep -oE "[0-9A-F-]{36}")"
xcodebuild test -project ios/Sudoku.xcodeproj -scheme Sudoku \
  -destination "id=$device" -derivedDataPath ios/build \
  "-only-testing:SudokuUITests/$suite" > ios/test.log 2>&1
passed=$?
# XCUITest closes the app when a suite ends. Open it again from nothing and keep a picture
# of its first screen, pass or fail, to be looked at.
mkdir -p ios/build/check
xcrun simctl launch "$device" com.hubersoftware.sudoku -tide.reset YES >/dev/null 2>&1
sleep 4
xcrun simctl io "$device" screenshot "ios/build/check/ios-${1:-sudoku}-first.png" >/dev/null 2>&1
xcrun simctl terminate "$device" com.hubersoftware.sudoku >/dev/null 2>&1
grep -E "error:|Test Case|XCTAssert|TideAudit|TideGallery|TideTodo|TEST (SUCCEEDED|FAILED)|Executed" ios/test.log | sort -u | head -80
[ "$passed" -eq 0 ] || { tail -30 ios/test.log; exit 1; }
echo "ios touch check passed: $suite"
