#!/usr/bin/env bash
# Runs Google's Accessibility Test Framework over the Sudoku screen on a running
# emulator or device (spec I-09) and prints every finding. Fails if there is one.
# Run scripts/android-build.sh first: the test APK needs the native library.
# Usage: scripts/android-audit.sh
set -uo pipefail
cd "$(dirname "$0")/.."

adb shell pm clear com.hubersoftware.sudoku >/dev/null 2>&1 || true
adb logcat -c
(cd android && ./gradlew --no-daemon connectedDebugAndroidTest > build-audit.log 2>&1)
passed=$?
adb logcat -d -s TideAudit:W | sed -n 's/.*TideAudit: //p'
if [ "$passed" -ne 0 ]; then
  grep -E "FAILED|error:|Exception|What went wrong" -A3 android/build-audit.log | head -30
  exit 1
fi
echo "android audit passed"
