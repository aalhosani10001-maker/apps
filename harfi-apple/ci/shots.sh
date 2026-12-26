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
shot a1-home -tab 0
shot a2-features -tab 1
shot a3-symbols -tab 2 -key ح
shot a4-texts -tab 3
shot a5-look -tab 4 -theme white
shot a6-look-gray -tab 4 -theme gray
shot b1-hold -tab 1 -hold ا
shot b2-hold -tab 1 -hold ح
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
