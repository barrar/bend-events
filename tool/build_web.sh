#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ! -s web/data/events.v1.json ]]; then
  printf '%s\n' 'Refresh the event feed first with dart run tool/import_events.dart.'
  exit 1
fi
flutter build web --wasm --web-content-hash --no-web-resources-cdn
node tool/cache_headers.mjs
