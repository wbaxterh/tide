#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

want="v$(sed -n 's/^moonbit=//p' toolchain.lock)"
have="$(moonc -v | awk '{print $1}')"
if [ "$want" != "$have" ]; then
  echo "toolchain mismatch: toolchain.lock wants $want, moonc is $have" >&2
  exit 1
fi

moon check --deny-warn
moon fmt
moon info
if ! git diff --quiet; then
  echo "moon fmt or moon info changed files; commit the result:" >&2
  git diff --stat >&2
  exit 1
fi
moon test --target wasm
moon test --target js
echo "gate passed"
