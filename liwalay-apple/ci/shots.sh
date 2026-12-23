#!/usr/bin/env bash
# لقطات المحاكي ببيانات تجريبية + ملف تقرير حقيقي من التطبيق
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"
SHOTS="$ROOT/dist/shots"; mkdir -p "$SHOTS"; LOG="$ROOT/dist/$APP-shots.log"; BID=com.abdelaziz.liwalay
xcodebuild -project LiWalay.xcodeproj -scheme LiWalay -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath build/sim CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES build > "$LOG" 2>&1 || { echo "فشل بناء المحاكي"; grep error: "$LOG" | head; exit 1; }
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
c=[x['udid'] for k,v in d.items() if 'iOS' in k for x in v if x['name'].startswith('iPhone 1')]
print(c[-1] if c else '')")
[ -n "$UDID" ] || { echo "لا يوجد محاكي"; exit 1; }
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl install "$UDID" build/sim/Build/Products/Debug-iphonesimulator/LiWalay.app
D() { echo "$(xcrun simctl get_app_container "$UDID" $BID data)/Documents"; }
# ينتظر اكتمال الفتح فعلياً (حتى 120 ثانية) ويسجل الزمن
shot() {
  local n=$1; shift; local d; d="$(D)"; rm -f "$d/trace.txt"
  xcrun simctl launch "$UDID" $BID "$@" > /dev/null; local s=$SECONDS
  while [ $((SECONDS - s)) -lt 120 ] && ! grep -q finish "$d/trace.txt" 2>/dev/null; do sleep 1; done
  echo "== $n ($((SECONDS - s))s) load $(sysctl -n vm.loadavg)" >> "$SHOTS/trace.txt"; cat "$d/trace.txt" >> "$SHOTS/trace.txt"; echo >> "$SHOTS/trace.txt"
  sleep 5; xcrun simctl io "$UDID" screenshot "$SHOTS/$n.png" 2>/dev/null; xcrun simctl terminate "$UDID" $BID; sleep 1
}
sleep 45; shot 0-empty
DOCS="$(xcrun simctl get_app_container "$UDID" $BID data)/Documents"
python3 ci/demo.py > "$DOCS/liwalay.json"
shot 1-home
shot 2-circle -js "A.tab('circles');A.circle('j')"
shot 3-form -js "A.editDebt('a')"
shot 4-pdf -pdf all
# حفظ عبر الجسر ثم إعادة تشغيل: يجب أن تبقى الدفعة
shot 5-pay -js "A.tab('in');A.debt('a');A.settle('debt|a|0');JSON.stringify(S.debts[0].pays)"
for k in 1 2 3 4 5 6; do shot 7-cold; done
shot 6-relaunch -js "A.tab('in');A.debt('a')"
cp "$DOCS"/js.txt "$DOCS"/test.pdf "$DOCS"/pdf-error.txt "$SHOTS/" 2>/dev/null
ls -R "$DOCS" > "$SHOTS/docs.txt"; python3 -c "import json,sys;print('محفوظ:',json.load(open(sys.argv[1]))['debts'][0]['pays'])" "$DOCS/liwalay.json" >> "$SHOTS/docs.txt"
cp ~/Library/Logs/DiagnosticReports/LiWalay* "$SHOTS/" 2>/dev/null
echo "تم تصوير $(ls "$SHOTS"/*.png | wc -l) لقطات"
