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
  # انشغال المعالج في السكون: الرقم العالي يعني تعليقاً أو إعادة رسم بلا توقف
  local P=$(pgrep -f "Khatwati.app/Khatwati" | head -1) A B
  A=$(ps -o time= -p "$P"); sleep 4; B=$(ps -o time= -p "$P")
  echo "$n $A -> $B" >> "$SHOTS/state.txt"
  case " $n " in *idle*) sample "$P" 2 -file "$SHOTS/$n-sample.txt" > /dev/null 2>&1;; esac
  xcrun simctl terminate "$UDID" $BID; sleep 1
}
sleep 20
for T in 0 2 4; do shot idle$T -tab $T; done
rm -rf /tmp/khatwati-ui
xcodebuild test -project Khatwati.xcodeproj -scheme KhatwatiUI -destination "id=$UDID" -derivedDataPath build/sim \
  CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES -parallel-testing-enabled NO -test-timeouts-enabled YES -maximum-test-execution-time-allowance 900 > "$ROOT/dist/$APP-ui.log" 2>&1
grep -E " error:|Test Case|TEST" "$ROOT/dist/$APP-ui.log" | tail -8
cp /tmp/khatwati-ui/* "$SHOTS/" 2>/dev/null
xcrun simctl spawn "$UDID" log show --last 12m --predicate 'process == "healthd" AND messageType >= error OR (process == "Khatwati" AND subsystem CONTAINS "ealth")' --style compact 2>/dev/null | tail -120 > "$SHOTS/health-log.txt"
xcrun simctl uninstall "$UDID" $BID; xcrun simctl install "$UDID" build/sim/Build/Products/Debug-iphonesimulator/Khatwati.app
shot a0-gallery -gallery
shot a1-today -demo -tab 0
shot a3-month -demo -tab 1 -month
shot a4-live -demo -tab 2 -live
shot a5-workouts -demo -tab 2
shot a6-weight -demo -tab 3
shot a7-badges -demo -tab 4
xcrun simctl ui "$UDID" appearance dark
shot b1-today -demo -tab 0
shot b2-weight -demo -tab 3
cp ~/Library/Logs/DiagnosticReports/Khatwati* "$SHOTS/" 2>/dev/null
echo "تم تصوير $(ls "$SHOTS"/*.png | wc -l) لقطات"
