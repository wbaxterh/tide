#!/usr/bin/env bash
# Only expose the two artifacts, driver and JS dependencies to generated code.
set -euo pipefail
cd "$(dirname "$0")/.."
exec timeout 45s bwrap --unshare-all --die-with-parent --new-session --clearenv \
  --ro-bind /usr /usr --symlink usr/lib /lib --symlink usr/lib64 /lib64 \
  --dev /dev --proc /proc --tmpfs /tmp \
  --ro-bind node_modules /benchmark/node_modules \
  --ro-bind check.mjs /benchmark/check.mjs \
  --ro-bind finance/check.mjs /benchmark/finance/check.mjs \
  --ro-bind ../preview/tide-preview.js /preview/tide-preview.js \
  --ro-bind "$2" /current --ro-bind "$3" /previous \
  --chdir /benchmark /usr/bin/node check.mjs "$1" /current change /previous "$4"
