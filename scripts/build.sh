#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source ./env.sh
python3 scripts/render.py
mkdir -p "$LAB/artifacts"
target=${1:-all}
case "$target" in
  test)
    node --test tests/suite.test.js | tee reports/node-tests.txt
    python3 tests/browser.py | tee reports/browser-tests.txt ;;
  flutter-android|flutter-ios|flutter-sim)
    cd demos/flutter
    flutter pub get
    dart analyze lib
    if [[ $target == flutter-android ]]; then
      (cd android && ./gradlew :app:assembleDebug)
      cp build/app/outputs/flutter-apk/app-debug.apk "$LAB/artifacts/OpenWalnutVoiceRing-Flutter.apk"
    else
      cd ios
      pod install
      derived="$CACHE/flutter-ios"; args=(-configuration Release -sdk iphoneos -destination 'generic/platform=iOS')
      if [[ $target == flutter-sim ]]; then
        derived="$CACHE/flutter-sim"; args=(-configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' ARCHS=arm64 ONLY_ACTIVE_ARCH=YES)
      fi
      xcodebuild -workspace Runner.xcworkspace -scheme Runner "${args[@]}" -derivedDataPath "$derived" CODE_SIGNING_ALLOWED=NO
    fi ;;
  all)
    for platform in test flutter-android flutter-ios; do
      "$LAB/scripts/build.sh" "$platform"
    done ;;
  *) echo 'Choose test, flutter-android flutter-ios or all'; exit 2 ;;
esac
