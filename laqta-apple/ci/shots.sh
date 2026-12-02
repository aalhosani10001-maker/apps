#!/usr/bin/env bash
# لقطات شاشة على محاكي آيفون: الرئيسية، المحرر بمقطع تجريبي، شاشة التصدير.
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"
SHOTS="$ROOT/dist/shots"; mkdir -p "$SHOTS"
LOG="$ROOT/dist/$APP-shots.log"
xcodebuild -project Laqta.xcodeproj -scheme Laqta-iOS -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/sim \
  CODE_SIGNING_ALLOWED=NO build > "$LOG" 2>&1 || { echo "فشل بناء المحاكي"; grep error: "$LOG" | head; exit 1; }
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
c=[x['udid'] for k,v in d.items() if 'iOS' in k for x in v if x['name'].startswith('iPhone 1')]
print(c[-1] if c else '')")
[ -n "$UDID" ] || { echo "لا يوجد محاكي"; exit 1; }
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl install "$UDID" build/sim/Build/Products/Debug-iphonesimulator/Laqta.app
BID=com.abdelaziz.laqta
xcrun simctl launch "$UDID" $BID -demoEmpty; sleep 6
DATA=$(xcrun simctl get_app_container "$UDID" $BID data)
mkdir -p "$DATA/Documents"; cp "$ROOT/$APP/ci/sample.mp4" "$DATA/Documents/sample.mp4"
SAMPLE="$DATA/Documents/sample.mp4"
xcrun simctl io "$UDID" screenshot "$SHOTS/1-home.png"
xcrun simctl terminate "$UDID" $BID
xcrun simctl launch "$UDID" $BID -demo "$SAMPLE"; sleep 10
xcrun simctl io "$UDID" screenshot "$SHOTS/2-editor.png"
PID=$(pgrep -f "Laqta.app/Laqta" | head -1)
[ -n "$PID" ] && sample "$PID" 3 -file "$SHOTS/sample.txt" > /dev/null 2>&1
xcrun simctl terminate "$UDID" $BID
xcrun simctl launch "$UDID" $BID -demo "$SAMPLE" -demoSelect; sleep 10
xcrun simctl io "$UDID" screenshot "$SHOTS/3-selected.png"
xcrun simctl terminate "$UDID" $BID
xcrun simctl launch "$UDID" $BID -demo "$SAMPLE" -demoExport; sleep 10
xcrun simctl io "$UDID" screenshot "$SHOTS/4-export.png"
cp "$DATA/Library/Application Support/Laqta/diag.log" "$SHOTS/diag.log" 2>/dev/null
cat "$DATA/Library/Application Support/Laqta/"*crash*.txt > "$SHOTS/crash.txt" 2>/dev/null
cat "$DATA/Library/Application Support/Laqta/Projects"/*/project.json > "$SHOTS/projects.json" 2>/dev/null
xcrun simctl terminate "$UDID" $BID
xcrun simctl launch "$UDID" $BID -demo "$SAMPLE" -demoExport -demoExportRun; sleep 25
xcrun simctl io "$UDID" screenshot "$SHOTS/5-exported.png"
cp "$DATA/Library/Application Support/Laqta/diag.log" "$SHOTS/diag.log" 2>/dev/null
xcrun simctl spawn "$UDID" log show --last 2m --predicate 'process == "Laqta"' --style compact 2>/dev/null | grep -iE "error|fault|crash" | head -20 > "$SHOTS/log.txt"
echo "تم تصوير $(ls "$SHOTS"/*.png | wc -l) لقطات"
