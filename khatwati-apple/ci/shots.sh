#!/usr/bin/env bash
# لقطات المحاكي: التطبيق ومعرض الودجت بالوضعين.
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"
SHOTS="$ROOT/dist/shots"; mkdir -p "$SHOTS"; LOG="$ROOT/dist/$APP-shots.log"; BID=com.abdelaziz.khatwati
xcodebuild -project Khatwati.xcodeproj -scheme Khatwati -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/sim CODE_SIGNING_ALLOWED=NO build > "$LOG" 2>&1 || { echo "فشل بناء المحاكي"; grep error: "$LOG" | head; exit 1; }
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
c=[x['udid'] for k,v in d.items() if 'iOS' in k for x in v if x['name'].startswith('iPhone 1')]
print(c[-1] if c else '')")
[ -n "$UDID" ] || { echo "لا يوجد محاكي"; exit 1; }
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl install "$UDID" build/sim/Build/Products/Debug-iphonesimulator/Khatwati.app
shot() { local n=$1; shift; xcrun simctl launch "$UDID" $BID "$@"; sleep 8; xcrun simctl io "$UDID" screenshot "$SHOTS/$n.png"; xcrun simctl terminate "$UDID" $BID; }
shot 1-gallery -gallery
shot 2-gallery-bottom -gallery -bottom
shot 3-home -demo
xcrun simctl ui "$UDID" appearance dark
shot 4-gallery-dark -gallery
shot 5-home-dark -demo
echo "تم تصوير $(ls "$SHOTS"/*.png | wc -l) لقطات"
