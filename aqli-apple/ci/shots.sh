#!/usr/bin/env bash
# لقطات المحاكي ومحادثة حقيقية بنموذج صغير
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"
SHOTS="$ROOT/dist/shots"; mkdir -p "$SHOTS"; LOG="$ROOT/dist/$APP-shots.log"; BID=com.abdelaziz.aqli
curl -sfL --retry 3 -o /tmp/small.gguf https://huggingface.co/unsloth/Qwen3.5-0.8B-GGUF/resolve/main/Qwen3.5-0.8B-Q4_K_M.gguf &
. ci/llama.env
if [ ! -d VendorSim/llama.xcframework ]; then # الحزمة الجاهزة للأجهزة فقط
  git -c advice.detachedHead=false clone -q --depth 1 -b "$LLAMA_TAG" https://github.com/ggml-org/llama.cpp /tmp/lsrc
  (cd /tmp/lsrc && bash ./build-xcframework.sh ios-sim > /tmp/lsim.log 2>&1) || { echo "فشل بناء محرك المحاكي"; tail -15 /tmp/lsim.log; exit 1; }
  mkdir -p VendorSim; cp -R /tmp/lsrc/build-apple/llama.xcframework VendorSim/
fi
rm -rf Vendor/llama.xcframework; cp -R VendorSim/llama.xcframework Vendor/
xcodebuild -project Aqli.xcodeproj -scheme AqliUI -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/sim CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES ARCHS=$(uname -m) build-for-testing > "$LOG" 2>&1 || { echo "فشل بناء المحاكي"; grep error: "$LOG" | sort -u | head; exit 1; }
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
c=[x['udid'] for k,v in d.items() if 'iOS' in k for x in v if x['name'].startswith('iPhone 1') and 'Pro' in x['name']]
print(c[-1] if c else '')")
[ -n "$UDID" ] || { echo "لا يوجد محاكي"; exit 1; }
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null
A=build/sim/Build/Products/Debug-iphonesimulator/Aqli.app
xcrun simctl install "$UDID" $A; wait
brain() { local D="$(xcrun simctl get_app_container "$UDID" $BID data)/Library/Application Support/Brains"; mkdir -p "$D"; cp /tmp/small.gguf "$D/small.gguf"; }
brain; ls -la /tmp/small.gguf
shot() { local n=$1; shift; xcrun simctl launch "$UDID" $BID "$@" > /dev/null; sleep 9; xcrun simctl io "$UDID" screenshot "$SHOTS/$n.png" 2>/dev/null; xcrun simctl terminate "$UDID" $BID; sleep 1; }
sleep 15
for T in 0 1 2 3 4; do shot a$T -demo -tab $T; done
xcrun simctl ui "$UDID" appearance dark; for T in 1 4; do shot b$T -demo -tab $T; done; xcrun simctl ui "$UDID" appearance light
shot s1 -demo -strong -tab 0; shot t1 -demo -table -tab 0; shot f1 -demo -friends; shot f2 -demo -friends -link
xcrun simctl launch "$UDID" $BID -demo -end > /dev/null; sleep 7; xcrun simctl io "$UDID" screenshot "$SHOTS/a5.png" 2>/dev/null; xcrun simctl terminate "$UDID" $BID
cp /tmp/aqli.pdf "$SHOTS/" 2>/dev/null
# الخزنة: حفظ، حذف التطبيق، تثبيت، استرجاع
xcrun simctl uninstall "$UDID" $BID; xcrun simctl keychain "$UDID" reset; xcrun simctl install "$UDID" $A
for V in 1 2; do
  rm -f /tmp/aqli-vault.txt; xcrun simctl launch "$UDID" $BID -vault$V > /dev/null
  for i in $(seq 1 40); do [ -f /tmp/aqli-vault.txt ] && break; sleep 2; done; sleep 2
  cp /tmp/aqli-vault.txt "$SHOTS/vault$V.txt"; xcrun simctl io "$UDID" screenshot "$SHOTS/w$V.png" 2>/dev/null; xcrun simctl terminate "$UDID" $BID
  [ $V = 1 ] && { xcrun simctl uninstall "$UDID" $BID; xcrun simctl install "$UDID" $A; }
done
find build/sim/Build/Products -path '*Aqli.app/Metadata.appintents*' | head -3 > "$SHOTS/intents.txt"
[ -f ci/SHORT ] && exit 0
# QUICK: بحث واحد كامل داخل التطبيق فقط
if [ -f ci/QUICK ]; then
  rm -f /tmp/aqli-auto.txt; xcrun simctl launch "$UDID" $BID -auto -search > /dev/null
  for i in $(seq 1 220); do grep -q اكتمل /tmp/aqli-auto.txt 2>/dev/null && break; sleep 3; done
  xcrun simctl io "$UDID" screenshot "$SHOTS/c1.png"; cp /tmp/aqli-auto.txt "$SHOTS/auto.txt"; exit 0
fi
rm -f /tmp/aqli-auto.txt; xcrun simctl launch "$UDID" $BID -auto > /dev/null
for i in $(seq 1 130); do grep -q اكتمل /tmp/aqli-auto.txt 2>/dev/null && break; sleep 3; done
xcrun simctl io "$UDID" screenshot "$SHOTS/c0.png" 2>/dev/null; cp /tmp/aqli-auto.txt "$SHOTS/auto.txt"; grep -q اكتمل /tmp/aqli-auto.txt || sample "$(pgrep -f 'Aqli.app/Aqli' | head -1)" 2 -file "$SHOTS/hang.txt" > /dev/null 2>&1
xcrun simctl terminate "$UDID" $BID
xcrun simctl uninstall "$UDID" $BID; xcrun simctl keychain "$UDID" reset; xcrun simctl install "$UDID" $A; brain
rm -rf /tmp/aqli-ui; mkdir -p /tmp/aqli-ui
# عينة من عمل التطبيق كل 20 ثانية: تكشف تعليق الواجهة وسببه
( while sleep 20; do P=$(pgrep -f "Aqli.app/Aqli" | head -1); [ -n "$P" ] && { echo "== $(date +%T) $(ps -o %cpu=,time= -p $P)"; sample "$P" 1 2>/dev/null | sed -n '/Call graph/,/Thread_.*queue\|Total number/p' | head -45 | cut -c1-170; } >> /tmp/aqli-ui/sample.txt; done ) & SP=$!
xcodebuild test-without-building -project Aqli.xcodeproj -scheme AqliUI -destination "id=$UDID" -derivedDataPath build/sim \
  -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance 900 -maximum-test-execution-time-allowance 900 > "$ROOT/dist/$APP-ui.log" 2>&1
kill $SP 2>/dev/null; grep -E " error:|Test Case|TEST" "$ROOT/dist/$APP-ui.log" | tail -20 | tee "$SHOTS/ui.txt"
cp /tmp/aqli-ui/* "$SHOTS/" 2>/dev/null; cp ~/Library/Logs/DiagnosticReports/Aqli* "$SHOTS/" 2>/dev/null
echo "تم تصوير $(ls "$SHOTS"/*.png | wc -l) لقطات"
