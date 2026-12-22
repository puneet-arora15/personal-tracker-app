#!/usr/bin/env bash
# Run before triggering the iOS workflow. Free, Linux-friendly.
#   scripts/check.sh        analyze + unit/widget tests + web build
#   scripts/check.sh e2e    ...plus the browser test against the real backend (see e2e/run.sh)
set -euo pipefail
cd "$(dirname "$0")/.."
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build web --release   # compiles all Dart; catches most build errors
if [ "${1:-}" = e2e ]; then e2e/run.sh; fi
