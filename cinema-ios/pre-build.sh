#!/usr/bin/env bash
# يعيد توليد بدائل الرسائل لتطابق نسخة مكتبات المحرك الموجودة على جهاز البناء
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ -d /opt/mpv/ios/lib ]; then python3 "$ROOT/tools/gen-msgsend-stubs.py" /opt/mpv/ios/lib "$(dirname "$0")/msgsend_stubs.s"; fi
