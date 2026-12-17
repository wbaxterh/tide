#!/usr/bin/env bash
# Runs Google's Accessibility Test Framework over Sudoku, Gallery, Budget or Reports
# on a running emulator or device (spec I-09) and prints every finding. Fails if there is one.
# Run scripts/android-build.sh first: the test APK needs the native library.
# With `gallery` it audits the gallery of every component, which must be the core
# that was built: scripts/android-build.sh debug gallery.
# Usage: scripts/android-audit.sh [sudoku|gallery|budget|reports]
set -uo pipefail
cd "$(dirname "$0")/.."

case "${1:-sudoku}" in
  sudoku) audit=AccessibilityAudit ;;
  gallery) audit=GalleryAudit ;;
  budget) audit=BudgetAudit ;;
  reports) audit=ReportsAudit ;;
  *) echo "usage: scripts/android-audit.sh [sudoku|gallery|budget|reports]" >&2; exit 2 ;;
esac

folder="_build/android-audits/${1:-sudoku}"
mkdir -p "$folder" || exit 1
out="$(mktemp -d "$folder/$(date -u +%Y%m%dT%H%M%SZ)-XXXXXX")" || exit 1
echo "audit evidence: $out"
adb shell pm clear com.hubersoftware.sudoku >/dev/null 2>&1 || true
adb logcat -c || exit 1
(cd android && ./gradlew --no-daemon connectedDebugAndroidTest \
  "-Pandroid.testInstrumentationRunnerArguments.class=com.hubersoftware.sudoku.$audit" > build-audit.log 2>&1)
passed=$?
cp android/build-audit.log "$out/gradle.log" || exit 1
adb logcat -d -s TideAudit:W | sed -n 's/.*TideAudit: //p' | tee "$out/findings.log" || exit 1
results=android/app/build/outputs/androidTest-results/connected/debug
if [ -d "$results" ]; then
  cp -r "$results" "$out/" || exit 1
fi
if [ "$passed" -ne 0 ]; then
  grep -E "FAILED|error:|Exception|What went wrong" -A3 android/build-audit.log | head -30
  exit 1
fi
if ! grep -q 'checks over .* nodes' "$out/findings.log"; then
  echo "No accessibility checks recorded for $audit. See $out/gradle.log" >&2
  exit 1
fi
echo "android audit passed: $audit ($out)"
