#!/bin/sh
# Archives the app (with its widget) and packs it as out/<name>. Usage: sh scripts/ipa.sh fzy-cloud-unsigned.ipa
# No certificate on the runner: the archive is built without signing, then signed ad hoc (codesign identity "-") with
# the entitlements in Config/, so the App Group travels inside both binaries. The owner's sideload signer reads it from
# there and keeps the app and the widget sharing their data. It is still not signed with any real certificate.
set -e
NAME="$1"
ROOT="$(pwd)"
rm -rf build/App.xcarchive build/Payload
xcodebuild -project FzyCloud.xcodeproj -scheme FzyCloud -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' -archivePath build/App.xcarchive archive \
  MARKETING_VERSION="${APP_VERSION:-1.0.0}" CURRENT_PROJECT_VERSION="${BUILD_NUMBER:-1}" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" > build.log 2>&1 || { grep -nE "error:|fatal|ARCHIVE FAILED" -A3 build.log || tail -n 150 build.log; exit 1; }
mkdir -p build/Payload out
cp -R build/App.xcarchive/Products/Applications/*.app build/Payload/
APP="build/Payload/FzyCloud.app"
WIDGET="$APP/PlugIns/FzyWidget.appex"
if [ ! -d "$WIDGET" ]; then
  echo "error: the widget is not inside $APP/PlugIns"
  ls -la "$APP" "$APP/PlugIns" 2>/dev/null || true
  exit 1
fi
# Inside out: the widget first, then the app that seals it.
codesign --force --sign - --timestamp=none --generate-entitlement-der --entitlements Config/FzyWidget.entitlements "$WIDGET"
codesign --force --sign - --timestamp=none --generate-entitlement-der --entitlements Config/FzyCloud.entitlements "$APP"
# Both groups, in both bundles: the one the owner's certificate grants (it keeps only that one) and our own.
for BUNDLE in "$WIDGET" "$APP"; do
  ENTITLEMENTS="$(codesign -d --entitlements - "$BUNDLE" 2>&1 || true)"
  for GROUP in group.65170c5db5fc6542.1 group.io.github.farissoze.fzycloud; do
    if ! printf '%s\n' "$ENTITLEMENTS" | grep -qF "$GROUP"; then
      echo "error: no App Group $GROUP entitlement in $BUNDLE"
      printf '%s\n' "$ENTITLEMENTS"
      exit 1
    fi
  done
done
codesign --verify --deep --strict "$APP" && echo "ad-hoc signed with the App Groups: $APP"
(cd build && zip -qry "$ROOT/out/$NAME" Payload)
echo "packed out/$NAME"
