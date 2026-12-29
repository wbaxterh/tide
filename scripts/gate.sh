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

# Protocol model. `versioned` must hold. Each of the other three has one check
# removed and must break the invariant that check protects, which shows the
# model can see the bug. The traces that break them are kept for the replay.
# npx takes about three seconds to start, so it is asked once where Quint is.
quint_bin="$(npx --yes --package "@informalsystems/quint@$(pin quint)" which quint)"
quint() { "$quint_bin" "$@"; }
simulate() { quint run spec/protocol.qnt --max-steps=40 --backend=typescript "$@"; }
quint typecheck spec/protocol.qnt
# The TypeScript backend needs no download at run time.
simulate --main=versioned --invariant=safe --max-samples=8000
traces="$(mktemp -d)"
mkdir "$traces/versioned"
for broken in unversioned:routed:misrouted doubling:once:doubled leaking:quiet:leaked; do
  IFS=: read -r module invariant flag <<<"$broken"
  mkdir "$traces/$flag"
  said="$(simulate --main="$module" --invariant="$invariant" --max-samples=20000 --mbt --out-itf="$traces/$flag/t{seq}.itf.json" 2>&1 || true)"
  if ! grep -q "\[violation\]" <<<"$said"; then
    echo "the $module model did not break $invariant; the model lost its teeth:" >&2
    echo "$said" | tail -5 >&2
    exit 1
  fi
  echo "breaks as it must: $invariant in $module"
done

# An invariant that never meets its case proves nothing. Each of these states
# must be reachable in the model the invariants are checked on.
for state in lateTap queued caughtUp answeredCall closedStream; do
  seen="$(simulate --main=versioned --observation="$state" --max-samples=2000 2>&1 || true)"
  if ! grep -q "^\[observed\]" <<<"$seen"; then
    echo "the versioned model never reached $state; an invariant may be vacuous:" >&2
    echo "$seen" | tail -5 >&2
    exit 1
  fi
  echo "reachable: $state"
done

# The core as a native library, driven from C like a renderer would.
scripts/native-smoke.sh
python3 scripts/spec.py check

# Every public function has words and an example that the tests above ran, and
# the reference page is what the code says.
python3 scripts/api.py check
python3 scripts/agent_kit.py check

# The browser renderer must rebuild the core's screen exactly.
preview="$(mktemp -d)"
scripts/preview-build.sh "$preview" >/dev/null
node scripts/preview-check.mjs "$preview/app.wasm" _build/wasm-gc/release/build/examples/gallery/web/web.wasm
node scripts/http-check.mjs _build/wasm-gc/release/build/examples/reports/web/web.wasm

# The preview without a window: what an agent uses to check its work.
scripts/preview-drive-check.sh "$preview"
python3 scripts/cli-check.py web
python3 scripts/package-check.py

# The model and the code must be the same protocol. Traces of the model are
# performed on the real core, running the probe app, which must agree after
# every step. Each trace that breaks a model with a check removed must be
# refused for that reason, or the replay is blind.
probe=_build/wasm-gc/release/build/examples/probe/web/web.wasm
simulate --main=versioned --invariant=safe --max-samples=200 --n-traces=200 --mbt --out-itf="$traces/versioned/t{seq}.itf.json" >/dev/null
node scripts/replay.mjs "$probe" "$traces/versioned"
for flag in misrouted doubled leaked; do
  node scripts/replay.mjs "$probe" "$traces/$flag" --must-disagree="$flag"
done

echo "gate passed"
