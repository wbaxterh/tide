#!/usr/bin/env bash
# Use a dedicated workspace in Linux so Metro watches only this app.
set -euo pipefail
answer="$(realpath "$1")"
cd "$(dirname "$0")/.."
project="${TIDE_EXPO_DIR:-$HOME/tmp/tide-finance01}"
if [ ! -d "$project/node_modules" ]; then
  mkdir -p "$project"
  cp package{,-lock}.json "$project/"
  (cd "$project" && npm ci && npm install --save-exact @react-native-async-storage/async-storage@2.2.0)
fi
cd "$project"
cp "$answer" App.tsx
cat >storage.ts <<'EOF'
import storage from "@react-native-async-storage/async-storage";
export const getItem = (key: string) => storage.getItem(key);
export const setItem = (key: string, value: string) => storage.setItem(key, value);
EOF
cat >index.js <<'EOF'
import { registerRootComponent } from "expo";
import App from "./App";
registerRootComponent(App);
EOF
echo '{"expo":{"name":"Expo Ledger","slug":"financebench","sdkVersion":"58.0.0"}}' > app.json
if [[ "${2:-}" =~ ^(design|pages|layouts|edits|lean|slim|collections|editor)$ ]]; then
  echo '{"expo":{"name":"Design Ledger","slug":"designbench","sdkVersion":"58.0.0","userInterfaceStyle":"automatic"}}' > app.json
  sed -i "s/storage.getItem(key)/storage.getItem(\"$2:\" + key)/;s/storage.setItem(key,/storage.setItem(\"$2:\" + key,/" storage.ts
fi
export CI=1 EXPO_NO_TELEMETRY=1 EXPO_OFFLINE=1
exec node_modules/.bin/expo start --go --localhost --port 8097 --max-workers 2
