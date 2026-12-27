#!/usr/bin/env bash
# بناء صامت للآيفون: يطبع «نجح» أو أول الأخطاء فقط.
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"
NAME=Bitaqati
VER=$(grep -m1 MARKETING_VERSION project.yml | sed 's/.*"\(.*\)".*/\1/')
TAG="$NAME-$VER"; OUT="$ROOT/dist/release/$TAG"; LOG="$ROOT/dist/$APP.log"
mkdir -p "$ROOT/dist"; : > "$LOG"
swiftc App/Parse.swift tests/main.swift -o /tmp/parse-test >> "$LOG" 2>&1 && /tmp/parse-test || { grep error: "$LOG" | head; echo "فشل فحص التحليل"; exit 1; }
xcodegen generate >> "$LOG" 2>&1 || { echo "فشل توليد المشروع"; tail -20 "$LOG"; exit 1; }
if ! xcodebuild -project $NAME.xcodeproj -scheme $NAME -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build/ios CODE_SIGNING_ALLOWED=NO build >> "$LOG" 2>&1; then
  echo "فشل — أول الأخطاء:"; grep -E "error:" "$LOG" | sort -u | head -30; exit 1
fi
A="build/ios/Build/Products/Release-iphoneos/$NAME.app"
grep -o '"identifier" *: *"Log[A-Za-z]*"' "$A/Metadata.appintents/extract.actionsdata" | sort -u
mkdir -p build/Payload "$OUT"; cp -R "$A" build/Payload/
codesign -f -s - "build/Payload/$NAME.app" >> "$LOG" 2>&1
(cd build && zip -qry "$OUT/$TAG.ipa" Payload)
echo "نجح $TAG: $(du -h "$OUT/$TAG.ipa" | cut -f1)"
