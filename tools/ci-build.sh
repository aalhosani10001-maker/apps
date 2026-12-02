#!/usr/bin/env bash
# بناء صامت لتطبيق واحد: يطبع «نجح» مع مسار الملف وحجمه، أو أول الأخطاء فقط.
# الاستخدام: tools/ci-build.sh remoti-ios
set -uo pipefail
APP_DIR="$1"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export THEOS="${THEOS:-/opt/theos}"
mkdir -p "$ROOT/dist"
cd "$ROOT/$APP_DIR" || { echo "لا يوجد مجلد $APP_DIR"; exit 1; }

rm -rf .theos packages Payload
# خطوة تحضير خاصة بالتطبيق إن وُجدت (مثل توليد ملفات من المكتبات الجاهزة)
if [ -x ./pre-build.sh ]; then ./pre-build.sh > "$ROOT/dist/$APP_DIR-prebuild.log" 2>&1 || { echo "فشلت خطوة التحضير"; tail -5 "$ROOT/dist/$APP_DIR-prebuild.log"; exit 1; }; fi
if ! make FINALPACKAGE=1 > "$ROOT/dist/$APP_DIR-build.log" 2>&1; then
  echo "فشل البناء — أول الأخطاء:"
  grep -E "error:|Error |undefined|fatal" "$ROOT/dist/$APP_DIR-build.log" | sort -u | head -15
  exit 1
fi

APP_PATH="$(find .theos/obj -maxdepth 3 -name '*.app' -type d | head -1)"
[ -n "$APP_PATH" ] || { echo "لم يُعثر على حزمة التطبيق"; exit 1; }

# خطوة إضافية خاصة بالتطبيق إن وُجدت (مثل ترقيع حزمة التطوير)
if [ -x ./post-build.sh ]; then ./post-build.sh "$APP_PATH" || { echo "فشلت الخطوة الإضافية"; exit 1; }; fi

NAME="$(basename "$APP_PATH" .app)"
VER="$(python3 -c "import plistlib,sys;print(plistlib.load(open(sys.argv[1],'rb')).get('CFBundleShortVersionString','0'))" "$APP_PATH/Info.plist")"
mkdir Payload && cp -r "$APP_PATH" Payload/
OUT="$ROOT/dist/$NAME-$VER.ipa"
rm -f "$OUT"; zip -qry "$OUT" Payload; rm -rf Payload
echo "نجح: $OUT ($(du -h "$OUT" | cut -f1))"
