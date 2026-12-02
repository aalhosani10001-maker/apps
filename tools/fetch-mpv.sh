#!/usr/bin/env bash
# يجلب مكتبات محرك سينما الجاهزة (مشروع MPVKit) ويرتّبها في /opt/mpv/ios/{lib,include}
# الاستخدام: GH_TOKEN=... tools/fetch-mpv.sh [/opt/mpv]   (MPVKIT_TAG اختياري، الافتراضي آخر إصدار)
set -euo pipefail
OUT="${1:-/opt/mpv}"
sudo mkdir -p "$OUT" && sudo chown "$USER" "$OUT"
mkdir -p "$OUT/ios/lib" "$OUT/ios/include"
W="$(mktemp -d)"
TAG="${MPVKIT_TAG:-latest}"
if [ "$TAG" = latest ]; then
  TAG="$(curl -fsSL ${GH_TOKEN:+-H "Authorization: Bearer $GH_TOKEN"} https://api.github.com/repos/mpvkit/MPVKit/releases/latest | python3 -c 'import json,sys;print(json.load(sys.stdin)["tag_name"])')"
fi
# قائمة كل المكتبات (المحرك واعتمادياته) من ملف الحزمة نفسه
curl -fsSL "https://raw.githubusercontent.com/mpvkit/MPVKit/$TAG/Package.swift" > "$W/Package.swift"

python3 - "$W/Package.swift" "$TAG" > "$W/list.txt" <<'PYEOF'
import re, sys
src = open(sys.argv[1]).read()
print("#TAG", sys.argv[2])
pick = {}
for name, url in re.findall(r'name:\s*"([^"]+)"\s*,\s*url:\s*"([^"]+\.xcframework\.zip)"', src):
    key = re.sub(r"-(GPL|LGPL)$", "", name)
    if key == "MPVKit":
        continue
    if key not in pick or name == key:
        pick[key] = (name, url)
for k in sorted(pick):
    print(pick[k][0], pick[k][1])
PYEOF

INFO="$OUT/info.txt"; : > "$INFO"
head -1 "$W/list.txt" >> "$INFO"
tail -n +2 "$W/list.txt" | while read -r BASE URL; do
  curl -fsSL -o "$W/$BASE.zip" "$URL"
  mkdir -p "$W/x/$BASE"; unzip -q -o "$W/$BASE.zip" -d "$W/x/$BASE"
  SLICE="$(find "$W/x/$BASE" -type d -name 'ios-arm64' | head -1)"
  if [ -z "$SLICE" ]; then echo "تخطي $BASE (لا يوجد جزء للآيفون)" >> "$INFO"; continue; fi
  FW="$(find "$SLICE" -maxdepth 1 -name '*.framework' | head -1)"
  if [ -n "$FW" ]; then NAME="$(basename "$FW" .framework)"; BIN="$FW/$NAME"; HDR="$FW/Headers"
  else BIN="$(find "$SLICE" -maxdepth 1 -name '*.a' | head -1)"; NAME="$(basename "$BIN" .a)"; HDR="$SLICE/Headers"; fi
  [ -f "$BIN" ] || { echo "تخطي $BASE (لا يوجد ملف مكتبة)" >> "$INFO"; continue; }
  LNAME="$(python3 -c "import sys;n=sys.argv[1];print(n if n.startswith('lib') else ('lib'+n[3:].lower() if n.startswith('Lib') else 'lib'+n))" "$NAME")"
  KIND="$(file -b "$BIN" | cut -c1-60)"
  cp "$BIN" "$OUT/ios/lib/$LNAME.a"
  echo "$BASE -> $LNAME.a [$KIND]" >> "$INFO"
  if [ -d "$HDR" ]; then
    if [ -n "$(find "$HDR" -mindepth 1 -maxdepth 1 -type d)" ] && [ -z "$(find "$HDR" -maxdepth 1 -name '*.h')" ]; then
      cp -R "$HDR"/. "$OUT/ios/include/"
    else
      D="$LNAME"; [ "$LNAME" = libmpv ] && D=mpv
      mkdir -p "$OUT/ios/include/$D"; cp -R "$HDR"/. "$OUT/ios/include/$D/"
    fi
  fi
  rm -rf "$W/x/$BASE" "$W/$BASE.zip"
done

# فحص وجود أدوات إعادة التغليف داخل مكتبة الصيغ (للبث إلى أبل تي في)
F="$OUT/ios/lib/libavformat.a"
for S in ff_hls_muxer ff_mp4_muxer ff_mpegts_muxer ff_webvtt_muxer; do
  if [ -f "$F" ] && grep -q -a "_$S" "$F"; then echo "موجود: $S" >> "$INFO"; else echo "غير موجود: $S" >> "$INFO"; fi
done
C="$OUT/ios/lib/libavcodec.a"
for S in ff_aac_encoder ff_ac3_encoder ff_eac3_encoder; do
  if [ -f "$C" ] && grep -q -a "_$S" "$C"; then echo "موجود: $S" >> "$INFO"; else echo "غير موجود: $S" >> "$INFO"; fi
done
ls "$OUT/ios/include" >> "$INFO"
cat "$INFO"
