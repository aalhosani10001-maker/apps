#!/usr/bin/env bash
# يضيف الودجت (المبني على خوادم ماك في مستودع الويب) داخل التطبيق ويوقّعه
set -e
export PATH="$PATH:${THEOS:-/opt/theos}/toolchain/linux/iphone/bin"
APP="$1"; HERE="$(cd "$(dirname "$0")" && pwd)"
[ -d "$HERE/Widget/MansatiWidget.appex" ] || { echo "no widget, skipping"; exit 0; }
mkdir -p "$APP/PlugIns"; rm -rf "$APP/PlugIns/MansatiWidget.appex"
cp -R "$HERE/Widget/MansatiWidget.appex" "$APP/PlugIns/"
ldid -S"$HERE/widget-entitlements.plist" "$APP/PlugIns/MansatiWidget.appex/MansatiWidget"
ldid -S"$HERE/entitlements.plist" "$APP/Mansati"
