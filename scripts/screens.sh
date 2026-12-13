#!/bin/sh
# Builds for the simulator, runs the app in demo mode (no network) and saves screenshots of every screen, day and night.
set -e
OUT="$(pwd)/out/screens"; mkdir -p "$OUT"
DEVICE=$(xcrun simctl list devices available | grep -E "iPhone 1[5-9] Pro \(" | tail -1 | sed -E 's/^ *(.*) \(([0-9A-F-]+)\).*/\2/')
[ -n "$DEVICE" ] || DEVICE=$(xcrun simctl list devices available | grep -E "iPhone" | tail -1 | sed -E 's/^ *(.*) \(([0-9A-F-]+)\).*/\2/')
echo "simulator: $DEVICE"
xcodebuild -project FzyCloud.xcodeproj -scheme FzyCloud -configuration Debug -sdk iphonesimulator \
  -destination "id=$DEVICE" -derivedDataPath build/sim CODE_SIGNING_ALLOWED=NO build > build-sim.log 2>&1 || { grep -nE "error:" -A3 build-sim.log || tail -n 100 build-sim.log; exit 1; }
APP=$(find build/sim/Build/Products -name "FzyCloud.app" -maxdepth 3 | head -1)
xcrun simctl boot "$DEVICE" || true
xcrun simctl bootstatus "$DEVICE" -b
xcrun simctl status_bar "$DEVICE" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 || true
xcrun simctl install "$DEVICE" "$APP"
# A demo pairing link on the clipboard, so the welcome shot shows the paste button (it only shows when there is text).
printf '%s' 'fzycloud://pair?s=https%3A%2F%2Fcloud.example.com&c=DEMO' | xcrun simctl pbcopy "$DEVICE" || true
BUNDLE=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist")
# Takes a screenshot once the app has drawn. The launch screen is one plain color, so its PNG is tiny
# (about 78 KB); a real screen is well over 200 KB. A small file means "not drawn yet": wait and retake.
shot() {
  sleep 7
  for TRY in 1 2 3 4; do
    xcrun simctl io "$DEVICE" screenshot "$1" >/dev/null
    SIZE=$(wc -c < "$1" | tr -d ' ')
    [ "$SIZE" -gt 120000 ] && return 0
    echo "  $(basename "$1") looks blank ($SIZE bytes), retake $TRY"; sleep 4
  done
}
# first launch is slow (caches): warm up once
xcrun simctl launch "$DEVICE" "$BUNDLE" -demo -screen home -AppleLanguages "(ar)" -AppleLocale ar_SA; sleep 12
for LOOK in light dark; do
  xcrun simctl ui "$DEVICE" appearance $LOOK; sleep 3
  for SCREEN in welcome home backup backupdone running clock clockclose clocknonext clocknolast events report settings offline cloudoff problems apps appdetail mode layout; do
    xcrun simctl terminate "$DEVICE" "$BUNDLE" 2>/dev/null || true
    xcrun simctl launch "$DEVICE" "$BUNDLE" -demo -screen $SCREEN -AppleLanguages "(ar)" -AppleLocale ar_SA
    shot "$OUT/$SCREEN-$LOOK.png"
  done
done
# Large text (Dynamic Type) check: catches labels that get cut off
xcrun simctl ui "$DEVICE" appearance light
xcrun simctl ui "$DEVICE" content_size accessibility-large || true
for SCREEN in home backupdone clock settings; do
  xcrun simctl terminate "$DEVICE" "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch "$DEVICE" "$BUNDLE" -demo -screen $SCREEN -AppleLanguages "(ar)" -AppleLocale ar_SA
  shot "$OUT/$SCREEN-large-text.png"
done
xcrun simctl ui "$DEVICE" content_size large || true
ls -la "$OUT"
