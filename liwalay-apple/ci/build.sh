#!/usr/bin/env bash
# بناء صامت: ملف الآيفون + نسخة الويب مضغوطة. يطبع «نجح» أو أول الأخطاء فقط.
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"; NAME=LiWalay
VER=$(grep -m1 MARKETING_VERSION project.yml | sed 's/.*"\(.*\)".*/\1/')
TAG="$NAME-$VER"; OUT="$ROOT/dist/release/$TAG"; LOG="$ROOT/dist/$APP.log"
mkdir -p "$ROOT/dist"; : > "$LOG"
command -v node >/dev/null && { node tests/core.test.js >> "$LOG" 2>&1 || { echo "فشل اختبار الحسابات"; tail -20 "$LOG"; exit 1; }; }
xcodegen generate >> "$LOG" 2>&1 || { echo "فشل توليد المشروع"; tail -20 "$LOG"; exit 1; }
if ! xcodebuild -project $NAME.xcodeproj -scheme $NAME -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build/ios CODE_SIGNING_ALLOWED=NO build >> "$LOG" 2>&1; then
  echo "فشل — أول الأخطاء:"; grep -E "error:" "$LOG" | sort -u | head -30; exit 1
fi
rm -rf build/Payload; mkdir -p build/Payload "$OUT"
cp -R "build/ios/Build/Products/Release-iphoneos/$NAME.app" build/Payload/
[ -f "build/Payload/$NAME.app/www/index.html" ] || { echo "فشل: مجلد الواجهة غير موجود داخل التطبيق"; exit 1; }
codesign -f -s - "build/Payload/$NAME.app" >> "$LOG" 2>&1
(cd build && zip -qry "$OUT/$TAG.ipa" Payload); (cd www && zip -qr "$OUT/$TAG-web.zip" .)
echo "نجح $TAG: $(du -h "$OUT/$TAG.ipa" | cut -f1)"
