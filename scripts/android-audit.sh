#!/usr/bin/env bash
# Runs Google's Accessibility Test Framework over the Sudoku screen, or the gallery's,
# on a running emulator or device (spec I-09) and prints every finding. Fails if there is one.
# Run scripts/android-build.sh first: the test APK needs the native library.
# With `gallery` it audits the gallery of every component, which must be the core
# that was built: scripts/android-build.sh debug gallery.
# Usage: scripts/android-audit.sh [sudoku|gallery]
set -uo pipefail
cd "$(dirname "$0")/.."

case "${1:-sudoku}" in
  sudoku) audit=AccessibilityAudit ;;
  gallery) audit=GalleryAudit ;;
  *) echo "usage: scripts/android-audit.sh [sudoku|gallery]" >&2; exit 2 ;;
esac

adb shell pm clear com.hubersoftware.sudoku >/dev/null 2>&1 || true
adb logcat -c
(cd android && ./gradlew --no-daemon connectedDebugAndroidTest \
  "-Pandroid.testInstrumentationRunnerArguments.class=com.hubersoftware.sudoku.$audit" > build-audit.log 2>&1)
passed=$?
adb logcat -d -s TideAudit:W | sed -n 's/.*TideAudit: //p'
if [ "$passed" -ne 0 ]; then
  grep -E "FAILED|error:|Exception|What went wrong" -A3 android/build-audit.log | head -30
  exit 1
fi
echo "android audit passed"
