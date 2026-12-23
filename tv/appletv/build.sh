#!/usr/bin/env bash
# Makes the Apple TV project in build/appletv from React Native's own TV template and this app's src. Needs a Mac for the rest:
#   appletv/build.sh            the project and its packages (works on Linux too)
#   appletv/build.sh simulator  also an app for the Apple TV simulator
#   appletv/build.sh device     also an unsigned .ipa
set -euo pipefail
cd "$(dirname "$0")/.."
V=$(node -p "require('./package.json').version"); W=build/appletv; ID=io.github.orphanking1212.OrphanJelly.tv
if [ ! -d "$W/node_modules" ]; then
  rm -rf "$W"; mkdir -p build
  (cd build && npx --yes @react-native-community/cli@20.0.0 init OrphanJelly --template @react-native-tvos/template-tv@0.83.0-0 --directory appletv --skip-install --skip-git-init)
  rm -rf "$W/android" "$W/App.tsx" "$W/__tests__" "$W/ios/OrphanJelly/Images.xcassets/AppIcon.appiconset"
  (cd "$W" && npm pkg set dependencies.react-native-video=6.20.0 dependencies.react-native=npm:react-native-tvos@0.83.10-1 && npm pkg delete dependencies.@react-native/new-app-screen && npm install --no-audit --no-fund)
fi
rm -rf "$W/src"; cp -R src "$W/src"; cp appletv/index.js appletv/metro.config.js "$W/"
rm -rf "$W/ios/OrphanJelly/Images.xcassets/AppIcon.brandassets"; cp -R appletv/AppIcon.brandassets "$W/ios/OrphanJelly/Images.xcassets/"
node appletv/project.mjs "$W" "$V" "$ID"
[ "${1:-}" ] || exit 0
(cd "$W/ios" && pod install)
if [ "$1" = simulator ]; then S=appletvsimulator X="ARCHS=$(uname -m)"; else S=appletvos X=ARCHS=arm64; fi
xcodebuild -workspace "$W/ios/OrphanJelly.xcworkspace" -scheme OrphanJelly -configuration Release -sdk $S -derivedDataPath build/xcode-$S \
  CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO "$X" -quiet
APP=build/xcode-$S/Build/Products/Release-$S/OrphanJelly.app
[ -f "$APP/main.jsbundle" ]
if [ "$1" = device ]; then
  rm -rf build/Payload; mkdir build/Payload; cp -R "$APP" build/Payload/
  (cd build && rm -f OrphanJelly-AppleTV-UNSIGNED.ipa && zip -qr OrphanJelly-AppleTV-UNSIGNED.ipa Payload)
fi
echo "built $APP"
