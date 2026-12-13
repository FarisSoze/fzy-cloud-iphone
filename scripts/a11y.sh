#!/bin/sh
# Runs the UI tests in the simulator: Apple's accessibility audit on every screen (demo data) + a tab/refresh crash check.
# Report only: writes out/a11y.txt (one line per issue) and out/a11y-tail.log; never fails the build itself.
OUT="$(pwd)/out"; mkdir -p "$OUT"
DEVICE=$(xcrun simctl list devices available | grep -E "iPhone 1[5-9] Pro \(" | tail -1 | sed -E 's/^ *(.*) \(([0-9A-F-]+)\).*/\2/')
[ -n "$DEVICE" ] || DEVICE=$(xcrun simctl list devices available | grep -E "iPhone" | tail -1 | sed -E 's/^ *(.*) \(([0-9A-F-]+)\).*/\2/')
xcrun simctl ui "$DEVICE" content_size large 2>/dev/null || true
xcrun simctl ui "$DEVICE" appearance light 2>/dev/null || true
xcodebuild test -project FzyCloud.xcodeproj -scheme FzyCloud -destination "id=$DEVICE" -derivedDataPath build/sim > a11y.log 2>&1
STATUS=$?
if [ $STATUS -ne 0 ] && grep -qiE "code ?sign|signing" a11y.log && ! grep -q "Test Suite" a11y.log; then
  echo "retrying without code signing"
  xcodebuild test -project FzyCloud.xcodeproj -scheme FzyCloud -destination "id=$DEVICE" -derivedDataPath build/sim CODE_SIGNING_ALLOWED=NO > a11y.log 2>&1
  STATUS=$?
fi
{
  echo "xcodebuild test exit: $STATUS"
  grep -E "^(A11Y|FLOW)" a11y.log || echo "(no audit lines: the tests did not run, see a11y-tail.log)"
  echo "--- test results"
  grep -E "Test Case .*(passed|failed)|error:|Executed [0-9]+ test" a11y.log | head -120
} > "$OUT/a11y.txt"
tail -n 300 a11y.log > "$OUT/a11y-tail.log"
cat "$OUT/a11y.txt"
exit 0
