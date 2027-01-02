#!/usr/bin/env bash
# فحص المحاكي: الاختبار الذاتي، لقطات الشاشات، ثم كتابة فعلية وتجربة الكيبورد الحقيقي.
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"
SHOTS="$ROOT/dist/shots"; mkdir -p "$SHOTS"; LOG="$ROOT/dist/$APP-shots.log"; BID=com.abdelaziz.harfi
SIGN="CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES"
xcodebuild -project Harfi.xcodeproj -scheme Harfi -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/sim $SIGN build > "$LOG" 2>&1 || { echo "فشل بناء المحاكي"; grep error: "$LOG" | head; exit 1; }
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
c=[x['udid'] for k,v in d.items() if 'iOS' in k for x in v if x['name'].startswith('iPhone 1')]
print(c[-1] if c else '')")
[ -n "$UDID" ] || { echo "لا يوجد محاكي"; exit 1; }
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null
PRODUCT=build/sim/Build/Products/Debug-iphonesimulator/Harfi.app
xcrun simctl install "$UDID" "$PRODUCT"
shot() { local n=$1; shift; xcrun simctl launch "$UDID" $BID "$@" > /dev/null; sleep 7; xcrun simctl io "$UDID" screenshot "$SHOTS/$n.png" 2> /dev/null; xcrun simctl terminate "$UDID" $BID; sleep 1; }
sleep 15
xcrun simctl launch "$UDID" $BID -selftest > /dev/null
OUT="$(xcrun simctl get_app_container "$UDID" $BID data)/Documents/selftest.txt"
for i in $(seq 1 60); do [ -s "$OUT" ] && break; sleep 2; done
cp "$OUT" "$SHOTS/"; xcrun simctl terminate "$UDID" $BID
head -1 "$SHOTS/selftest.txt"
[ -f ci/logic ] && exit 0   # المنطق فقط بلا لقطات
# فتح التطبيق بالبناء النهائي (Release) نفسه، بلا أي وسائط، ثم كل تبويب: يجب أن يبقى حياً
xcodebuild -project Harfi.xcodeproj -scheme Harfi -configuration Release -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/simr $SIGN build > "$ROOT/dist/$APP-simr.log" 2>&1 || { echo "فشل بناء Release للمحاكي"; grep error: "$ROOT/dist/$APP-simr.log" | head; }
alive() { local n=$1; shift; local pid; pid=$(xcrun simctl launch "$1" $BID "${@:2}" | awk '{print $NF}'); sleep 8
  xcrun simctl io "$1" screenshot "$SHOTS/$n.png" 2> /dev/null
  if kill -0 "$pid" 2>/dev/null; then echo "✓ فتح $n"; else echo "✗ انهار $n"; fi | tee -a "$SHOTS/open.txt"
  xcrun simctl terminate "$1" $BID 2>/dev/null; sleep 1; }
xcrun simctl uninstall "$UDID" $BID
xcrun simctl install "$UDID" build/simr/Build/Products/Release-iphonesimulator/Harfi.app
alive o0-clean "$UDID"
alive o1-seed "$UDID" -seed
alive o2-after "$UDID"
for t in 1 2 3 4; do alive "o3-tab$t" "$UDID" -tab $t; done
# نسخة حُذف منها جزء الكيبورد عند التوقيع: يجب أن تفتح وتنبّه
NP=/tmp/noplug/Harfi.app; rm -rf /tmp/noplug; mkdir /tmp/noplug; cp -R build/simr/Build/Products/Release-iphonesimulator/Harfi.app $NP
rm -rf $NP/PlugIns; codesign -f -s - $NP 2>/dev/null
xcrun simctl uninstall "$UDID" $BID; xcrun simctl install "$UDID" $NP
for t in 0 1 2 3 4; do alive "p-noplug$t" "$UDID" -tab $t; done
xcrun simctl uninstall "$UDID" $BID; xcrun simctl install "$UDID" build/simr/Build/Products/Release-iphonesimulator/Harfi.app
alive o4-crash "$UDID" -crash
alive o5-rescue "$UDID"
cp "$(xcrun simctl get_app_container "$UDID" $BID data)/Documents/crash.txt" "$SHOTS/" 2>/dev/null
xcrun simctl list runtimes | grep iOS >> "$SHOTS/open.txt"
sleep 8; cp ~/Library/Logs/DiagnosticReports/Harfi* "$SHOTS/" 2>/dev/null
# الاختبار الكامل يستهلك 15 دقيقة من خادم الماك: أنشئ ملف ci/full عند الحاجة له فقط
[ -f ci/full ] || { echo "تم تصوير الشاشات"; exit 0; }
# تفعيل الكيبورد الحقيقي في المحاكي
xcrun simctl spawn "$UDID" defaults write .GlobalPreferences AppleKeyboards -array "$BID.keyboard" "en_US@sw=QWERTY;hw=Automatic"
xcrun simctl spawn "$UDID" defaults write .GlobalPreferences AppleKeyboardsExpanded -int 1
xcrun simctl spawn "$UDID" defaults write com.apple.Preferences DidShowContinuousPathIntroduction -bool true
xcrun simctl shutdown "$UDID"; xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null; sleep 10
rm -rf /tmp/harfi-ui
xcodebuild test -project Harfi.xcodeproj -scheme HarfiUI -destination "id=$UDID" -derivedDataPath build/sim $SIGN \
  -parallel-testing-enabled NO -test-timeouts-enabled YES -maximum-test-execution-time-allowance 600 > "$ROOT/dist/$APP-ui.log" 2>&1
grep -E " error:|Test Case.*(passed|failed)" "$ROOT/dist/$APP-ui.log" | tail -12
cp /tmp/harfi-ui/* "$SHOTS/" 2>/dev/null
cp ~/Library/Logs/DiagnosticReports/Harfi* "$SHOTS/" 2>/dev/null
echo "تم تصوير $(ls "$SHOTS"/*.png | wc -l) لقطات"
