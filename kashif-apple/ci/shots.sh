#!/usr/bin/env bash
# المحاكي: اتصال حقيقي عبر الشبكة بقطعة وهمية، ثم فحص أعمق ولقطات
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"; SHOTS="$ROOT/dist/shots"; mkdir -p "$SHOTS"; LOG="$ROOT/dist/$APP-shots.log"; BID=com.abdelaziz.kashif
xcodebuild -project Kashif.xcodeproj -scheme Kashif -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath build/sim CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES build > "$LOG" 2>&1 || { echo "فشل بناء المحاكي"; grep error: "$LOG" | head; exit 1; }
node ci/elm-server.js > "$SHOTS/server.txt" 2>&1 & SRV=$!
node ci/hub-server.js > "$SHOTS/hub.txt" 2>&1 & HUB=$!
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
c=[x['udid'] for k,v in d.items() if 'iOS' in k for x in v if x['name'].startswith('iPhone 1')]
print(c[-1] if c else '')")
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl install "$UDID" build/sim/Build/Products/Debug-iphonesimulator/Kashif.app; sleep 40
run() { local n=$1 w=$2; shift 2; xcrun simctl launch "$UDID" $BID "$@" > /dev/null; sleep "$w"; xcrun simctl io "$UDID" screenshot "$SHOTS/$n.png" 2>/dev/null; [ "$n" = "$LAST" ] || xcrun simctl terminate "$UDID" $BID; }
LAST=none
CL="-cloudBase http://127.0.0.1:35001 -cloudToken test"
run 0-home 40
run 1-wifi 60 -js "S.host='127.0.0.1';connect({host:'127.0.0.1',port:35000,name:'محاكي'});1"
run 1b-check 45 -js "connect({host:'127.0.0.1',port:35000,name:'محاكي'});var t=setInterval(function(){if(C.st==='on'){clearInterval(t);A.scan('basic')}},500);1"
run 2-scan 120 $CL -js "S.cloud={on:true};S.cars[0].model='Land-Cruiser';connect({host:'127.0.0.1',port:35000,name:'محاكي'});var t=setInterval(function(){if(C.st==='on'){clearInterval(t);A.scan('max');var u=setInterval(function(){var b=document.querySelector('#gok');if(b&&!b.disabled){clearInterval(u);b.click()}},300)}},500);1"
run 3-saved 40 $CL -js "A.push('scan',S.scans[0].id);1"
run 3b-place 35 $CL -js "A.push('scan',S.scans[0].id);setTimeout(function(){Loc.open(S.scans[0].id,0)},6000);1"
LAST=4-pdf; run 4-pdf 60 -js "A.pdf(S.scans[0].id);1"
D="$(xcrun simctl get_app_container "$UDID" $BID data)"; cp "$D/Documents/kashif.json" "$D/Documents/js.txt" "$SHOTS/" 2>/dev/null; find "$D/tmp" -name '*.pdf' -exec cp {} "$SHOTS/report.pdf" \;
cp ~/Library/Logs/DiagnosticReports/Kashif* "$SHOTS/" 2>/dev/null; kill $SRV $HUB
python3 -c "
import json;s=json.load(open('$SHOTS/kashif.json'));r=s['scans'][0]
print('فحص محفوظ:',r['level'],'أعطال',len(r['dtc']),'كمبيوترات',len(r['ecus']),'مصنع',len(r['mfr']),'ثواني',r['secs'],'سيارة',s['cars'][0]['make'],'مرسل',r.get('sent'),'رد',(r.get('reply') or {}).get('text'))"
