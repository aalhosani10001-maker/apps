#!/usr/bin/env bash
# يضيف الودجت (المبني على خوادم ماك في مستودع الويب) داخل التطبيق ويوقّعه
set -e
export PATH="$PATH:${THEOS:-/opt/theos}/toolchain/linux/iphone/bin"
APP="$1"; HERE="$(cd "$(dirname "$0")" && pwd)"
[ -d "$HERE/Widget/MansatiWidget.appex" ] || { echo "no widget, skipping"; exit 0; }
mkdir -p "$APP/PlugIns"; rm -rf "$APP/PlugIns/MansatiWidget.appex"
cp -R "$HERE/Widget/MansatiWidget.appex" "$APP/PlugIns/"
# مفتاح قاعدة السحابة للودجت (من ملف إعدادات التطبيق — لا يُرفع للمستودع العام)
python3 - "$APP/PlugIns/MansatiWidget.appex/Info.plist" "$HERE/Resources/GoogleService-Info.plist" <<'PY'
import plistlib, sys
w = plistlib.load(open(sys.argv[1], 'rb')); g = plistlib.load(open(sys.argv[2], 'rb'))
w['MNFirebaseKey'] = g['API_KEY']; w['MNFirebaseProject'] = g['PROJECT_ID']
plistlib.dump(w, open(sys.argv[1], 'wb'))
PY
ldid -S"$HERE/widget-entitlements.plist" "$APP/PlugIns/MansatiWidget.appex/MansatiWidget"
ldid -S"$HERE/entitlements.plist" "$APP/Mansati"
