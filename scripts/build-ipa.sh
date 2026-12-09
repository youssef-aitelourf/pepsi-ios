#!/bin/bash
# Builds an unsigned + ad-hoc fakesigned Pepsi.ipa ready for SideStore.
# Usage: ./ios/scripts/build-ipa.sh [version] [build_number]
set -euo pipefail
cd "$(dirname "$0")/.."

APP_VERSION="${1:-1.0.0}"
BUILD_NUMBER="${2:-1}"

echo "==> Generating Xcode project via XcodeGen"
xcodegen generate --spec project.yml

rm -rf build/Payload build/Pepsi.ipa
mkdir -p build/Payload

echo "==> Building Release for generic/platform=iOS (v${APP_VERSION} build ${BUILD_NUMBER})"
xcodebuild \
  -project PepsiMobile.xcodeproj \
  -scheme PepsiMobile \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  AD_HOC_CODE_SIGNING_ALLOWED=YES \
  MARKETING_VERSION="${APP_VERSION}" \
  CURRENT_PROJECT_VERSION="${BUILD_NUMBER}" \
  build | tail -n 25

APP_BUNDLE="build/DerivedData/Build/Products/Release-iphoneos/Pepsi.app"
if [ ! -d "$APP_BUNDLE" ]; then
  echo "Error: built app bundle not found at $APP_BUNDLE"
  exit 1
fi

cp -R "$APP_BUNDLE" build/Payload/Pepsi.app

echo "==> Ad-hoc fakesigning (required for SideStore LC_CODE_SIGNATURE)"
if [ -d build/Payload/Pepsi.app/PlugIns ]; then
  find build/Payload/Pepsi.app/PlugIns -maxdepth 1 -name "*.appex" -exec \
    codesign --force --sign "-" --timestamp=none {} +
fi
codesign --force --sign "-" --timestamp=none build/Payload/Pepsi.app

echo "==> Packaging build/Pepsi.ipa"
(cd build && zip -qry Pepsi.ipa Payload)
ls -lh build/Pepsi.ipa
