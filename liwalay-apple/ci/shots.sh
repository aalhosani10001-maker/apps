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
if [ -f ci/uitest-only ]; then
# اختبار حقيقي لنافذة اختيار المجلد
xcrun simctl launch "$UDID" $BID > /dev/null; sleep 25; xcrun simctl terminate "$UDID" $BID
python3 ci/demo.py > "$(xcrun simctl get_app_container "$UDID" $BID data)/Documents/liwalay.json"
xcrun simctl launch "$UDID" com.apple.DocumentsApp > /dev/null; sleep 15; xcrun simctl terminate "$UDID" com.apple.DocumentsApp
LS=$(xcrun simctl get_app_container "$UDID" com.apple.DocumentsApp groups 2>/dev/null | grep LocalStorage | awk '{print $NF}')
mkdir -p "$LS/File Provider Storage/debts-old" "$LS/File Provider Storage/debts-new"
TEST_RUNNER_SHOT_DIR="$SHOTS" perl -e 'alarm shift; exec @ARGV' 1500 xcodebuild test -project LiWalay.xcodeproj -scheme LiWalay -destination "id=$UDID" -derivedDataPath build/sim CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES > "$ROOT/dist/$APP-uitest.log" 2>&1
echo "UITEST_EXIT=$?" > "$SHOTS/uitest.txt"; grep -E "error:|Test Case|XCTAssert" "$ROOT/dist/$APP-uitest.log" | tail -30 >> "$SHOTS/uitest.txt"
DD="$(xcrun simctl get_app_container "$UDID" $BID data)/Documents"; cp "$DD/trace-all.txt" "$SHOTS/ui-trace.txt"; echo "LS=$LS" >> "$SHOTS/uitest.txt"; find "$LS/File Provider Storage" >> "$SHOTS/uitest.txt"
xcrun simctl spawn "$UDID" log show --last 6m --predicate 'process == "LiWalay" OR process CONTAINS "DocumentManager"' --style compact 2>/dev/null | grep -iE "error|fail|denied|picker|folder|sandbox" | tail -60 > "$SHOTS/ui-log.txt"
echo "اختبار المجلد فقط"; exit 0
fi
D() { echo "$(xcrun simctl get_app_container "$UDID" $BID data)/Documents"; }
# ينتظر اكتمال الفتح فعلياً (حتى 120 ثانية) ويسجل الزمن
shot() {
  local n=$1; shift; local d; d="$(D)"; rm -f "$d/trace.txt"
  xcrun simctl launch "$UDID" $BID "$@" > /dev/null; local s=$SECONDS
  while [ $((SECONDS - s)) -lt 120 ] && ! grep -q finish "$d/trace.txt" 2>/dev/null; do sleep 1; done
  echo "== $n ($((SECONDS - s))s) load $(sysctl -n vm.loadavg)" >> "$SHOTS/trace.txt"; cat "$d/trace.txt" >> "$SHOTS/trace.txt"; echo >> "$SHOTS/trace.txt"
  sleep 8; xcrun simctl io "$UDID" screenshot "$SHOTS/$n.png" 2>/dev/null; xcrun simctl terminate "$UDID" $BID; sleep 1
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
shot 6-relaunch -js "A.tab('in');A.debt('a')"
# زيادة مبلغ
shot 7-topup -js "A.tab('in');A.debt('a');A.topUp('a');document.querySelector('#amount').value='700';document.querySelector('#note').value='سلفة ثانية';document.querySelector('#save').click();1"
shot 8-pick -js "A.newDebt('in');var i=document.querySelector('#person');i.value='محمد سالم';i.dispatchEvent(new Event('input',{bubbles:true}));1"
# سيناريو المستخدم: مجلد خارجي ← حفظ ← حذف التطبيق ← تثبيت ← استرجاع
F=/tmp/liw-folder; rm -rf $F; mkdir -p $F
shot 9-folder -folder-test $F -js "A.tab('more');setTimeout(()=>addPay('a',12300,now(),'بعد المجلد'),3000);1"
cp "$DOCS/liwalay.json" "$SHOTS/before.json"; ls -R $F > "$SHOTS/folder.txt"
xcrun simctl uninstall "$UDID" $BID; xcrun simctl install "$UDID" build/sim/Build/Products/Debug-iphonesimulator/LiWalay.app
shot 10-reinstalled
shot 11-found -folder-test $F
shot 12-restored -folder-test $F -js "var z=setInterval(()=>{var y=document.querySelector('#yes');if(y){clearInterval(z);y.click()}},200);1"
DOCS="$(D)"; python3 - "$SHOTS/before.json" "$DOCS/liwalay.json" "$F/لي وعلي - النسخة الاحتياطية.json" >> "$SHOTS/folder.txt" 2>&1 <<'PY'
import json,sys
a,b,c=[json.load(open(p)) for p in sys.argv[1:]]
k=lambda x:(x['debts'],x['circles'],x['settings']['lang'],x['settings']['theme'])
print('مطابق بعد إعادة التثبيت:',k(a)==k(b),'| الملف الخارجي مطابق:',k(a)==k(c),'| مبالغ:',len(b['debts']),'جمعيات:',len(b['circles']),'| زيادات أ:',[x['amount'] for x in b['debts'][0]['adds']],[p['amount'] for p in b['debts'][0]['pays']])
PY
cp "$DOCS"/js.txt "$DOCS"/test.pdf "$DOCS"/pdf-error.txt "$SHOTS/" 2>/dev/null
ls -R "$DOCS" > "$SHOTS/docs.txt"; python3 -c "import json,sys;print('محفوظ:',json.load(open(sys.argv[1]))['debts'][0]['pays'])" "$DOCS/liwalay.json" >> "$SHOTS/docs.txt"
cp ~/Library/Logs/DiagnosticReports/LiWalay* "$SHOTS/" 2>/dev/null
echo "تم تصوير $(ls "$SHOTS"/*.png | wc -l) لقطات"
