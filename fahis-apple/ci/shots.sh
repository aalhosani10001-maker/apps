#!/usr/bin/env bash
# تشغيل حقيقي: تطبيق الماك على الخادم، ثم آيفون محاكي يرتبط به عبر الشبكة ويفحصه
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"; SHOTS="$ROOT/dist/shots"; mkdir -p "$SHOTS"; LOG="$ROOT/dist/$APP-shots.log"
xcodebuild -project Fahis.xcodeproj -scheme FahisMac -configuration Debug -destination 'platform=macOS' -derivedDataPath build/macd build > "$LOG" 2>&1 || { echo "فشل بناء الماك"; grep error: "$LOG" | head; exit 1; }
BIN=build/macd/Build/Products/Debug/FahisMac.app/Contents/MacOS/FahisMac
rm -rf ~/Library/Application\ Support/FahisMac
FAHIS_OUT="$SHOTS" FAHIS_STEPS="$(cat ci/steps.txt)" "$BIN" > "$SHOTS/mac.txt" 2>&1 & M=$!
for i in $(seq 290); do kill -0 $M 2>/dev/null || break; sleep 1; done; kill -9 $M 2>/dev/null; wait $M; echo "exit $?" >> "$SHOTS/mac.txt"
cp ~/Library/Application\ Support/FahisMac/fahis.json "$SHOTS/mac.json" 2>/dev/null
[ -s ci/phone.txt ] || { cp ~/Library/Logs/DiagnosticReports/Fahis* "$SHOTS/" 2>/dev/null; exit 0; }
xcodebuild -project Fahis.xcodeproj -scheme FahisPhone -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath build/sim CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES build >> "$LOG" 2>&1 || { echo "فشل بناء المحاكي"; grep error: "$LOG" | head; exit 1; }
FAHIS_OUT="$SHOTS" FAHIS_HOST=1 "$BIN" >> "$SHOTS/mac.txt" 2>&1 & M=$!
sleep 6; (script -q /dev/null dns-sd -B _fahismac._tcp > "$SHOTS/dns.txt" 2>&1 & D=$!; sleep 6; kill $D); lsof -nP -iTCP:35777 >> "$SHOTS/dns.txt"
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
c=[x['udid'] for k,v in d.items() if 'iOS' in k for x in v if x['name'].startswith('iPhone 1')]
print(c[-1] if c else '')")
BID=com.abdelaziz.fahis; xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl install "$UDID" build/sim/Build/Products/Debug-iphonesimulator/FahisPhone.app; sleep 20
for x in microphone camera location; do xcrun simctl privacy "$UDID" grant $x $BID; done
# ملف تحليلات كما يصل من ورقة المشاركة
printf '{"timestamp":"2026-12-25 10:00:00"}\n{"message":{"last_value_CycleCount":321,"last_value_MaximumCapacityPercent":87}}\n' > /tmp/an.ips
while IFS='|' read -r n w js; do
  [ -n "$n" ] || continue
  xcrun simctl launch "$UDID" $BID -js "$js" > /dev/null; sleep "$w"; xcrun simctl io "$UDID" screenshot "$SHOTS/p-$n.png" 2>/dev/null
  D="$(xcrun simctl get_app_container "$UDID" $BID data)"; cp "$D/Documents/fahis.json" "$SHOTS/phone-$n.json" 2>/dev/null; echo "$n $(cat "$D/Documents/js.txt" 2>/dev/null)" >> "$SHOTS/phone.txt"
  cp "$D/Documents/fahis.json" "$SHOTS/phone.json" 2>/dev/null; find "$D/tmp" -name '*.pdf' -exec cp {} "$SHOTS/phone-report.pdf" \;
  xcrun simctl terminate "$UDID" $BID 2>/dev/null
done < ci/phone.txt
kill -9 $M; cp ~/Library/Logs/DiagnosticReports/Fahis* "$SHOTS/" 2>/dev/null; ls "$SHOTS" | wc -l
