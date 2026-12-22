#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source ./env.sh
target=${1:-booted}
app="$CACHE/flutter-sim/Build/Products/Debug-iphonesimulator/Runner.app"
if [[ ! -d "$app" ]]; then scripts/build.sh flutter-sim; fi
xcrun simctl install "$target" "$app"
xcrun simctl launch --terminate-running-process "$target" com.example.izprobe
