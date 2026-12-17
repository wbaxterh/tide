#!/usr/bin/env bash
# Build a reviewed finance answer with the real Compose host. Use a separate
# application ID and temporary project so Sudoku and its saves stay intact.
set -euo pipefail
answer="$(realpath "$1")"
out="$(dirname "$answer")"
cd "$(dirname "$0")/../.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp"/{android/app/src,examples/finance,scripts}
cp moon.mod moon.pkg types.mbt runtime.mbt widgets.mbt diff.mbt effects.mbt http.mbt collection.mbt editor.mbt bridge.mbt testing.mbt "$tmp"
cp scripts/android-build.sh "$tmp/scripts"
cp -r android/{gradle,gradlew,gradle.properties,*.gradle.kts} "$tmp/android"
cp android/app/build.gradle.kts "$tmp/android/app"
cp -r android/app/src/main "$tmp/android/app/src"
package=com.hubersoftware.financebench
if [[ "${2:-}" =~ ^(design|pages|layouts|edits|lean|slim|collections|editor)$ ]]; then
  package="com.hubersoftware.${2}bench"
fi
sed -i "s/applicationId = \"com.hubersoftware.sudoku\"/applicationId = \"$package\"/" "$tmp/android/app/build.gradle.kts"
sed -i 's/label="Sudoku"/label="Tide Ledger"/;s/name=".MainActivity"/name="com.hubersoftware.sudoku.MainActivity"/' "$tmp/android/app/src/main/AndroidManifest.xml"
cp "$answer" "$tmp/examples/finance/app.mbt"
cp -r examples/sudoku/native "$tmp/examples/finance/"
sed -i 's/sudoku/finance/g' "$tmp"/examples/finance/native/{native.mbt,moon.pkg}
sed '/sudoku\/rules/d' examples/sudoku/moon.pkg > "$tmp/examples/finance/moon.pkg"
bash "$tmp/scripts/android-build.sh" debug finance
cp "$tmp/android/app/build/outputs/apk/debug/app-debug.apk" "$out/ledger.apk"
