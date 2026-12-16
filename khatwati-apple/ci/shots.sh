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
# ينتظر حتى ترسم الشاشة، ويأخذ عينة من العملية إن تأخرت
shot() {
  local n=$1; shift
  xcrun simctl launch "$UDID" $BID "$@"; sleep 15
  xcrun simctl io "$UDID" screenshot "$SHOTS/$n.png"
  local P=$(pgrep -f "Khatwati.app/Khatwati" | head -1)
  echo "$n pid=$P" >> "$SHOTS/state.txt"
  if [ "$n" = 1-home ]; then
    [ -n "$P" ] && sample "$P" 2 -file "$SHOTS/sample.txt" > /dev/null 2>&1
    sleep 20; xcrun simctl io "$UDID" screenshot "$SHOTS/1-home-later.png"
  fi
  xcrun simctl terminate "$UDID" $BID; sleep 2
}
sleep 20
shot 0-gallery -gallery
shot 2-gallery-bottom -gallery -bottom
# الودجت على الشاشة الرئيسية فعلياً
rm -rf /tmp/khatwati-ui
xcodebuild test -project Khatwati.xcodeproj -scheme KhatwatiUI -destination "id=$UDID" -derivedDataPath build/ui \
  CODE_SIGNING_ALLOWED=NO -parallel-testing-enabled NO > "$ROOT/dist/$APP-ui.log" 2>&1
grep -E "error:|Test Case|TEST" "$ROOT/dist/$APP-ui.log" | tail -8
cp /tmp/khatwati-ui/* "$SHOTS/" 2>/dev/null
xcrun simctl spawn "$UDID" log show --last 4m --predicate 'process == "KhatwatiWidget" OR (process == "chronod" AND eventMessage CONTAINS "khatwati")' --style compact 2>/dev/null | tail -150 > "$SHOTS/widget-log.txt"
cp ~/Library/Logs/DiagnosticReports/Khatwati* "$SHOTS/" 2>/dev/null
echo "تم تصوير $(ls "$SHOTS"/*.png | wc -l) لقطات"
