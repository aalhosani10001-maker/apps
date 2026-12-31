#!/usr/bin/env bash
# نسخة الماك (كاتاليست) من نفس كود الآيفون. ملف الآيفون نفسه يُبنى بثيوس.
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"; NAME=VideoGrab
VER=$(grep -m1 MARKETING_VERSION project.yml | sed 's/.*"\(.*\)".*/\1/')
TAG="VideoGrab-$VER"; OUT="$ROOT/dist/release/$TAG"; LOG="$ROOT/dist/$APP.log"; mkdir -p "$OUT"; : > "$LOG"
bad() { echo "فشل $1 — أول الأخطاء:"; grep -E "error:|Undefined symbol|ld: " "$LOG" | sed 's|.*/video-downloader-ios/||' | sort -u | head -30; exit 1; }
xcodegen generate >> "$LOG" 2>&1 || { echo "فشل توليد المشروع"; tail -20 "$LOG"; exit 1; }
xcodebuild -project $NAME.xcodeproj -scheme $NAME -configuration Release -destination 'generic/platform=macOS,variant=Mac Catalyst' \
  -derivedDataPath build/mac ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build >> "$LOG" 2>&1 || bad "الماك"
APPDIR=$(ls -d build/mac/Build/Products/Release-maccatalyst/*.app | head -1)
rm -rf build/pkg; mkdir -p build/pkg; cp -R "$APPDIR" "build/pkg/محمّل الفيديو.app"
codesign -f --deep -s - "build/pkg/محمّل الفيديو.app" >> "$LOG" 2>&1; codesign --verify --strict "build/pkg/محمّل الفيديو.app" >> "$LOG" 2>&1 || bad "التوقيع"
ditto -c -k --keepParent "build/pkg/محمّل الفيديو.app" "$OUT/$TAG-mac.zip"
# لقطة لشاشة نسخة الماك للفحص (إن سمح الخادم بالتصوير)
( open "build/pkg/محمّل الفيديو.app" && sleep 12 && screencapture -x "$OUT/shot-mac.png" && osascript -e 'tell application "System Events" to keystroke "t" using command down' && sleep 4 && screencapture -x "$OUT/shot-mac-2.png"; pkill -f "محمّل الفيديو.app" ) >> "$LOG" 2>&1 || true
echo "نجح $TAG: $(du -h "$OUT/$TAG-mac.zip" | cut -f1) للماك ($(lipo -archs "build/pkg/محمّل الفيديو.app/Contents/MacOS/$NAME"))"
