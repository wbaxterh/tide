#!/usr/bin/env bash
# Checks the headless preview command (spec T-20): it taps by key, prints the
# screen the core then shows, saves a picture of each skin, and fails on a key
# that is not on screen.
# Usage: scripts/preview-drive-check.sh <built preview directory>
set -euo pipefail
cd "$(dirname "$0")/.."

site="$1"
shots="$(mktemp -d)"
trap 'rm -rf "$shots"' EXIT

# What the command says on its error stream is kept, and shown if it fails.
screen="$(node scripts/preview-drive.mjs --site "$site" --checkDevices yes --checkImages yes --checkProgress yes --tap level-Hard,cell-0,digit-7 --shots "$shots" 2>"$shots/errors")" || {
  echo "the headless preview command failed:" >&2
  cat "$shots/errors" >&2
  exit 1
}
grep -q '#status "52 to go"' <<<"$screen" || { echo "three taps should leave 52 to go; the screen was:" >&2; echo "$screen" >&2; exit 1; }
echo "ok   three taps by key, and the screen read back as text: 52 to go"
grep '^ok   C-06' <<<"$screen"
grep '^ok   T-15' <<<"$screen"
grep '^ok   C-12 .*no-preference' <<<"$screen"
grep '^ok   C-12 .*reduce' <<<"$screen"

# A picture is a PNG as large as a phone, not an empty file.
for skin in ios android; do
  node -e '
    const png = require("fs").readFileSync(process.argv[1]);
    const width = png.readUInt32BE(16), height = png.readUInt32BE(20);
    if (png.toString("latin1", 1, 4) !== "PNG" || width < 600 || height < 1200) {
      console.error(`${process.argv[1]} is not a picture of a phone: ${width} by ${height}`);
      process.exit(1);
    }
    console.log(`ok   ${process.argv[2]} skin saved, ${width} by ${height} pixels`);
  ' "$shots/$skin.png" "$skin"
done

if node scripts/preview-drive.mjs --site "$site" --tap no-such-key >/dev/null 2>&1; then
  echo "a tap on a key that is not on screen should fail" >&2
  exit 1
fi
echo "ok   a key that is not on screen fails the run"
echo "preview drive check passed"
