#!/usr/bin/env bash
# لقطات ومسار كامل: التنبيه الحقيقي ثم اختيار التصنيف منه.
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"
SHOTS="$ROOT/dist/shots"; mkdir -p "$SHOTS"; LOG="$ROOT/dist/$APP-shots.log"; BID=com.abdelaziz.bitaqati
xcodebuild -project Bitaqati.xcodeproj -scheme Bitaqati -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/sim CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES build > "$LOG" 2>&1 || { echo "فشل بناء المحاكي"; grep error: "$LOG" | head; exit 1; }
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
c=[x['udid'] for k,v in d.items() if 'iOS' in k for x in v if x['name'].startswith('iPhone 1')]
print(c[-1] if c else '')")
[ -n "$UDID" ] || { echo "لا يوجد محاكي"; exit 1; }
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl install "$UDID" build/sim/Build/Products/Debug-iphonesimulator/Bitaqati.app
shot() { local n=$1; shift
  xcrun simctl launch "$UDID" $BID "$@" > /dev/null; sleep 16
  xcrun simctl io "$UDID" screenshot "$SHOTS/$n.png" 2> /dev/null
  xcrun simctl terminate "$UDID" $BID; sleep 1; }
sleep 15
for T in 2 3; do shot a$T -demo -tab $T; done
shot a4-card -demo -card
xcrun simctl ui "$UDID" appearance dark
shot b3 -demo -tab 3
xcrun simctl ui "$UDID" appearance light
rm -rf /tmp/bitaqati-ui
xcodebuild test -project Bitaqati.xcodeproj -scheme BitaqatiUI -destination "id=$UDID" -derivedDataPath build/sim \
  CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES -parallel-testing-enabled NO > "$ROOT/dist/$APP-ui.log" 2>&1
grep -E " error:|Test Case|TEST" "$ROOT/dist/$APP-ui.log" | tail -12 | tee "$SHOTS/ui.txt"
mkdir -p /tmp/bitaqati-ui; xcrun simctl launch "$UDID" $BID -demo -pdf; sleep 15
cp /tmp/bitaqati-ui/* "$SHOTS/" 2>/dev/null
cp ~/Library/Logs/DiagnosticReports/Bitaqati* "$SHOTS/" 2>/dev/null
echo "تم تصوير $(ls "$SHOTS"/*.png | wc -l) لقطات"
