#!/usr/bin/env bash
# لقطات شاشة على محاكي آيفون: الرئيسية، المحرر بمقطع تجريبي، شاشة التصدير.
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"
SHOTS="$ROOT/dist/shots"; mkdir -p "$SHOTS"
LOG="$ROOT/dist/$APP-shots.log"
xcodebuild -project Laqta.xcodeproj -scheme Laqta-iOS -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/sim \
  CODE_SIGNING_ALLOWED=NO SWIFT_OPTIMIZATION_LEVEL=-O build > "$LOG" 2>&1 || { echo "فشل بناء المحاكي"; grep error: "$LOG" | head; exit 1; }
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
# اختبار حقيقي: نافذة الملفات (لمس الفيديو + زر الفتح + فتح المحرر)
cp "$ROOT/$APP/ci/sample.mp4" "$DATA/Documents/second.mp4"
xcrun simctl terminate "$UDID" $BID 2>/dev/null
TEST_RUNNER_SHOT_DIR="$SHOTS" xcodebuild test -project Laqta.xcodeproj -scheme Laqta-iOS \
  -destination "id=$UDID" -derivedDataPath build/sim CODE_SIGNING_ALLOWED=NO \
  -only-testing:LaqtaUITests > "$ROOT/dist/$APP-uitest.log" 2>&1
echo "UITEST_EXIT=$?" > "$SHOTS/uitest.txt"
grep -E "error:|failed|passed|Test Case|XCTAssert" "$ROOT/dist/$APP-uitest.log" | tail -30 >> "$SHOTS/uitest.txt"
cp "$DATA/Library/Application Support/Laqta/diag.log" "$SHOTS/uitest-diag.log" 2>/dev/null
xcrun simctl install "$UDID" build/sim/Build/Products/Debug-iphonesimulator/Laqta.app
# الاختبار أعاد تثبيت التطبيق فتغيّر مجلد بياناته: نقرؤه من جديد
xcrun simctl launch "$UDID" $BID -demoEmpty; sleep 5; xcrun simctl terminate "$UDID" $BID
DATA=$(xcrun simctl get_app_container "$UDID" $BID data)
mkdir -p "$DATA/Documents"; cp "$ROOT/$APP/ci/sample.mp4" "$DATA/Documents/sample.mp4"
SAMPLE="$DATA/Documents/sample.mp4"
# تجربة التقسيم حسب الحجم: الفيديو التجريبي بحد 0.2 ميجا
cp "$ROOT/$APP/ci/split-test.mp4" "$DATA/Documents/split-src.mp4"
xcrun simctl launch "$UDID" $BID -demoSplit -demoSplitFile "$DATA/Documents/split-src.mp4" -demoSplitMB 1 -demoSplitRun; sleep 30
xcrun simctl io "$UDID" screenshot "$SHOTS/6k-split.png"; xcrun simctl terminate "$UDID" $BID
# تجربة التقسيم بالوقت: 20 ث بحد 6 ثواني
cp "$ROOT/$APP/ci/split-test.mp4" "$DATA/Documents/time-src.mp4"
xcrun simctl launch "$UDID" $BID -demoSplitTime -demoSplitFile "$DATA/Documents/time-src.mp4" -demoSplitSec 6 -demoSplitRun; sleep 25
xcrun simctl io "$UDID" screenshot "$SHOTS/6l-split-time.png"; xcrun simctl terminate "$UDID" $BID
ls -la "$DATA/Documents/مقاطع مقسمة/time-src/" >> "$SHOTS/split-ls.txt" 2>&1
ls -la "$DATA/Documents/مقاطع مقسمة/split-src/" > "$SHOTS/split-ls.txt" 2>&1
tail -40 "$DATA/Library/Application Support/Laqta/diag.log" >> "$SHOTS/split-ls.txt" 2>&1
xcrun simctl launch "$UDID" $BID -demoEmpty; sleep 6
xcrun simctl io "$UDID" screenshot "$SHOTS/1b-home.png"; xcrun simctl terminate "$UDID" $BID
[ -f "$ROOT/$APP/ci/uitest-only" ] && { echo "اختبار الملفات فقط"; exit 0; }
xcrun simctl io "$UDID" screenshot "$SHOTS/1-home.png"
xcrun simctl terminate "$UDID" $BID
cp "$ROOT/$APP/Resources/Assets.xcassets/AppIcon.appiconset/icon-ios.png" "$DATA/Documents/photo.png"
PHOTO="$DATA/Documents/photo.png"
shot() { # name, args...
  local name=$1; shift
  xcrun simctl launch "$UDID" $BID -demo "$SAMPLE" -demoPhoto "$PHOTO" "$@"; sleep 11
  xcrun simctl io "$UDID" screenshot "$SHOTS/$name.png"
  if [ "$name" = "2-editor" ]; then PID=$(pgrep -f "Laqta.app/Laqta" | head -1); [ -n "$PID" ] && sample "$PID" 2 -file "$SHOTS/sample.txt" > /dev/null 2>&1; fi
  xcrun simctl terminate "$UDID" $BID
}
shot 2-editor
shot 3-selected -demoSelect
shot 4-text -demoText
shot 5-transition -demoTransition
shot 6-color -demoColor
shot 6b-frame -demoFrame
shot 6c-textsheet -demoTextSheet
shot 6d-ai -demoAI
# الكلام لنص: صوت عربي من النظام كتعليق صوتي، ونموذج صغير للمحاكي
SPEECH_TXT="مرحبا بكم في مدينة الشارقة للخدمات الإنسانية. هذا اختبار لاستخراج الكلام من الفيديو وكتابته ترجمة."
say -v Majed -o /tmp/speech.aiff "$SPEECH_TXT" 2>/dev/null || say -o /tmp/speech.aiff "Welcome to Laqta. This is a test of speech to text."
afconvert -f m4af -d aac /tmp/speech.aiff "$DATA/Documents/speech.m4a" 2>/dev/null
cp "$DATA/Documents/speech.m4a" "$SHOTS/speech-input.m4a" 2>/dev/null
shot 6e-captions -demoCaptions
xcrun simctl launch "$UDID" $BID -demo "$SAMPLE" -demoVoice "$DATA/Documents/speech.m4a" -demoExport -demoExportAudio -demoExportRun; sleep 20
xcrun simctl io "$UDID" screenshot "$SHOTS/6g-export-audio.png"; xcrun simctl terminate "$UDID" $BID
cp "$DATA/tmp/"*.m4a "$SHOTS/" 2>/dev/null
shot 6h-layer -demoLayer
shot 6i-multi -demoLayer -demoMulti
cp "$SAMPLE" "$DATA/Documents/compress-src.mp4" 2>/dev/null
xcrun simctl launch "$UDID" $BID -demoCompress -demoCompressFile "$DATA/Documents/compress-src.mp4" -demoCompressRun; sleep 25
xcrun simctl io "$UDID" screenshot "$SHOTS/6j-compress.png"; xcrun simctl terminate "$UDID" $BID
ls -la "$DATA/Documents/" > "$SHOTS/compress-ls.txt" 2>&1
shot 7-export -demoExport
xcrun simctl launch "$UDID" $BID -demo "$SAMPLE" -demoPhoto "$PHOTO" -demoExport -demoExportRun; sleep 30
xcrun simctl io "$UDID" screenshot "$SHOTS/8-exported.png"
cp "$DATA/Library/Application Support/Laqta/diag.log" "$SHOTS/diag.log" 2>/dev/null
cat "$DATA/Library/Application Support/Laqta/"*crash*.txt > "$SHOTS/crash.txt" 2>/dev/null
xcrun simctl spawn "$UDID" log show --last 2m --predicate 'process == "Laqta"' --style compact 2>/dev/null | grep -iE "error|fault|crash" | head -20 > "$SHOTS/log.txt"
echo "تم تصوير $(ls "$SHOTS"/*.png | wc -l) لقطات"
