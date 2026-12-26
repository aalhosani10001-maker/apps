#!/usr/bin/env bash
# الماك أولاً، ثم الآيفون وبداخله نسخة الماك ليرسلها المستخدم بالإيردروب
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"; NAME=Fahis
VER=$(grep -m1 MARKETING_VERSION project.yml | sed 's/.*"\(.*\)".*/\1/')
TAG="$NAME-$VER"; OUT="$ROOT/dist/release/$TAG"; LOG="$ROOT/dist/$APP.log"; mkdir -p "$OUT"; : > "$LOG"
bad() { echo "فشل $1 — أول الأخطاء:"; grep -E "error:|Undefined symbol|ld: " "$LOG" | sed 's|.*/fahis-apple/||' | sort -u | head -30; exit 1; }
command -v node >/dev/null && { node tests/core.test.js >> "$LOG" 2>&1 && node tests/core-ios.test.js >> "$LOG" 2>&1 || { echo "فشل اختبار التحليل"; tail -20 "$LOG"; exit 1; }; }
xcodegen generate >> "$LOG" 2>&1 || { echo "فشل توليد المشروع"; tail -20 "$LOG"; exit 1; }
xcodebuild -project $NAME.xcodeproj -scheme FahisMac -configuration Release -destination 'generic/platform=macOS' -derivedDataPath build/mac ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build >> "$LOG" 2>&1 || bad "الماك"
rm -rf build/pkg; mkdir -p build/pkg; cp -R build/mac/Build/Products/Release/FahisMac.app "build/pkg/فاحص.app"
codesign -f --deep -s - "build/pkg/فاحص.app" >> "$LOG" 2>&1; codesign --verify --strict "build/pkg/فاحص.app" >> "$LOG" 2>&1 || bad "التوقيع"
ditto -c -k --keepParent "build/pkg/فاحص.app" "$OUT/$TAG-mac.zip"; cp "$OUT/$TAG-mac.zip" MacPkg/FahisMac.zip
xcodebuild -project $NAME.xcodeproj -scheme FahisPhone -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build/ios CODE_SIGNING_ALLOWED=NO build >> "$LOG" 2>&1 || bad "الآيفون"
rm -rf build/Payload; mkdir -p build/Payload; cp -R build/ios/Build/Products/Release-iphoneos/FahisPhone.app build/Payload/
[ -f build/Payload/FahisPhone.app/www/index.html ] && [ -f build/Payload/FahisPhone.app/MacPkg/FahisMac.zip ] || { echo "فشل: ملفات ناقصة داخل تطبيق الآيفون"; exit 1; }
codesign -f -s - build/Payload/FahisPhone.app >> "$LOG" 2>&1; (cd build && zip -qry "$OUT/$TAG.ipa" Payload)
echo "نجح $TAG: $(du -h "$OUT/$TAG.ipa" | cut -f1) للآيفون، $(du -h "$OUT/$TAG-mac.zip" | cut -f1) للماك ($(lipo -archs "build/pkg/فاحص.app/Contents/MacOS/FahisMac"))"
