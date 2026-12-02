#!/usr/bin/env bash
# بناء صامت للآيفون والماك على خادم ماك: يطبع «نجح» أو أول الأخطاء فقط.
# الاستخدام (من جذر المستودع): bash laqta-apple/ci/build.sh laqta-apple
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"
NAME=Laqta
VER=$(grep -m1 MARKETING_VERSION project.yml | sed 's/.*"\(.*\)".*/\1/')
TAG="$NAME-$VER"
OUT="$ROOT/dist/release/$TAG"; mkdir -p "$OUT"
LOG="$ROOT/dist/$APP.log"; : > "$LOG"
FAILED=""

xcodegen generate >> "$LOG" 2>&1 || { echo "فشل توليد المشروع"; tail -20 "$LOG"; exit 1; }

if xcodebuild -project $NAME.xcodeproj -scheme $NAME-iOS -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build/ios \
  CODE_SIGNING_ALLOWED=NO build >> "$LOG" 2>&1; then
  rm -rf build/Payload; mkdir -p build/Payload
  cp -R "build/ios/Build/Products/Release-iphoneos/$NAME.app" build/Payload/
  codesign -f -s - "build/Payload/$NAME.app" >> "$LOG" 2>&1
  (cd build && zip -qry "$OUT/$TAG.ipa" Payload)
else FAILED="$FAILED ios"; fi

if xcodebuild -project $NAME.xcodeproj -scheme $NAME-mac -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build/mac \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build >> "$LOG" 2>&1; then
  rm -rf build/macpkg; mkdir -p build/macpkg
  cp -R "build/mac/Build/Products/Release/$NAME.app" "build/macpkg/لقطة.app"
  ditto -c -k --keepParent "build/macpkg/لقطة.app" "$OUT/$TAG-mac.zip"
else FAILED="$FAILED mac"; fi

if [ -n "$FAILED" ]; then
  echo "فشل:$FAILED — أول الأخطاء:"
  grep -E "error:" "$LOG" | sed 's|.*/Sources/||' | sort -u | head -30
  exit 1
fi
echo "نجح $TAG: $(du -h "$OUT/$TAG.ipa" | cut -f1) للآيفون، $(du -h "$OUT/$TAG-mac.zip" | cut -f1) للماك"
