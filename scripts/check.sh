#!/usr/bin/env bash
# Run before triggering the iOS workflow. Free, Linux-friendly.
set -euo pipefail
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build web --release   # compiles all Dart; catches most build errors
