#!/usr/bin/env bash
# يجعل التطبيق يملأ شاشات الأجهزة الجديدة (بدل الحواف السوداء) ثم يعيد التوقيع
set -e
BIN="$1/Sawwaq"
python3 ../tools/patchsdk.py "$BIN" 27.2
LDID=$(command -v ldid || echo "$THEOS/toolchain/linux/iphone/bin/ldid")
"$LDID" -S "$BIN"
