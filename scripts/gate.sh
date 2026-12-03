#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

pin() { sed -n "s/^$1=//p" toolchain.lock; }

want="v$(pin moonbit)"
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

# Proofs: every proof-enabled package must discharge all goals.
moon prove

# Protocol model. `versioned` must hold; `unversioned` must break, which
# shows the model can see the bug the version check prevents.
quint() { npx --yes "@informalsystems/quint@$(pin quint)" "$@"; }
quint typecheck spec/protocol.qnt
# The TypeScript backend needs no download at run time.
quint run spec/protocol.qnt --main=versioned --invariant=safe   --max-steps=40 --max-samples=20000 --backend=typescript
broken="$(quint run spec/protocol.qnt --main=unversioned --invariant=routed   --max-steps=40 --max-samples=20000 --backend=typescript 2>&1 || true)"
if ! grep -q "\[violation\]" <<<"$broken"; then
  echo "the unversioned model did not report a violation; the model lost its teeth:" >&2
  echo "$broken" | tail -5 >&2
  exit 1
fi

# The core as a native library, driven from C like a renderer would.
scripts/native-smoke.sh
python3 scripts/spec.py check

# The browser renderer must rebuild the core's screen exactly.
preview="$(mktemp -d)"
scripts/preview-build.sh "$preview" >/dev/null
node scripts/preview-check.mjs "$preview/app.wasm"

echo "gate passed"
