#!/usr/bin/env bash
# لقطات المحاكي: التطبيق ومعرض الودجت بالوضعين.
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"
SHOTS="$ROOT/dist/shots"; mkdir -p "$SHOTS"; LOG="$ROOT/dist/$APP-shots.log"; BID=com.abdelaziz.khatwati
xcodebuild -project Khatwati.xcodeproj -scheme Khatwati -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/sim CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES build > "$LOG" 2>&1 || { echo "فشل بناء المحاكي"; grep error: "$LOG" | head; exit 1; }
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
c=[x['udid'] for k,v in d.items() if 'iOS' in k for x in v if x['name'].startswith('iPhone 1')]
print(c[-1] if c else '')")
[ -n "$UDID" ] || { echo "لا يوجد محاكي"; exit 1; }
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl install "$UDID" build/sim/Build/Products/Debug-iphonesimulator/Khatwati.app
shot() {
  local n=$1; shift
  xcrun simctl launch "$UDID" $BID "$@" > /dev/null; sleep 9
  xcrun simctl io "$UDID" screenshot "$SHOTS/$n.png" 2> /dev/null
  echo "$n pid=$(pgrep -f "Khatwati.app/Khatwati" | head -1)" >> "$SHOTS/state.txt"
  xcrun simctl terminate "$UDID" $BID; sleep 1
}
sleep 20
rm -rf /tmp/khatwati-ui
xcodebuild test -project Khatwati.xcodeproj -scheme KhatwatiUI -destination "id=$UDID" -derivedDataPath build/sim \
  CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES -parallel-testing-enabled NO > "$ROOT/dist/$APP-ui.log" 2>&1
grep -E " error:|Test Case|TEST" "$ROOT/dist/$APP-ui.log" | tail -8
cp /tmp/khatwati-ui/* "$SHOTS/" 2>/dev/null
shot a0-gallery -gallery
shot a1-today -demo -tab 0
shot a2-week -demo -tab 1
shot a3-month -demo -tab 1 -month
shot a4-live -demo -tab 2 -live
shot a5-workouts -demo -tab 2
shot a6-weight -demo -tab 3
shot a7-badges -demo -tab 4
xcrun simctl ui "$UDID" appearance dark
shot b1-today -demo -tab 0
shot b2-month -demo -tab 1 -month
shot b3-badges -demo -tab 4
cp ~/Library/Logs/DiagnosticReports/Khatwati* "$SHOTS/" 2>/dev/null
echo "تم تصوير $(ls "$SHOTS"/*.png | wc -l) لقطات"
