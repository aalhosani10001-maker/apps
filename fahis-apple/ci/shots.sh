#!/usr/bin/env bash
# تشغيل حقيقي: تطبيق الماك على الخادم، ثم آيفون محاكي يرتبط به عبر الشبكة ويفحصه
set -uo pipefail
APP="$1"; ROOT="$(pwd)"; cd "$ROOT/$APP"; SHOTS="$ROOT/dist/shots"; mkdir -p "$SHOTS"; LOG="$ROOT/dist/$APP-shots.log"
xcodebuild -project Fahis.xcodeproj -scheme FahisMac -configuration Debug -destination 'platform=macOS' -derivedDataPath build/macd build > "$LOG" 2>&1 || { echo "فشل بناء الماك"; grep error: "$LOG" | head; exit 1; }
BIN=build/macd/Build/Products/Debug/FahisMac.app/Contents/MacOS/FahisMac
rm -rf ~/Library/Application\ Support/FahisMac
FAHIS_OUT="$SHOTS" FAHIS_STEPS="$(cat ci/steps.txt)" "$BIN" > "$SHOTS/mac.txt" 2>&1 & M=$!
for i in $(seq 290); do kill -0 $M 2>/dev/null || break; sleep 1; done; kill -9 $M 2>/dev/null; wait $M; echo "exit $?" >> "$SHOTS/mac.txt"
cp ~/Library/Application\ Support/FahisMac/fahis.json "$SHOTS/mac.json" 2>/dev/null
O="$SHOTS/dns.txt"; dns-sd -R control _fahismac._tcp local 4444 > "$SHOTS/reg.txt" 2>&1 & R=$!
FAHIS_OUT="$SHOTS" FAHIS_HOST=1 "$BIN" >> "$SHOTS/mac.txt" 2>&1 & M=$!; sleep 8
(script -q /dev/null dns-sd -B _fahismac._tcp > "$O" 2>&1 & sleep 5; pkill dns-sd); kill $M
echo "--- via open" >> "$O"; dns-sd -R control2 _fahismac._tcp local 4445 >> "$SHOTS/reg.txt" 2>&1 &
open -n build/macd/Build/Products/Debug/FahisMac.app --env FAHIS_OUT="$SHOTS" --env FAHIS_HOST=1; sleep 8
(script -q /dev/null dns-sd -B _fahismac._tcp >> "$O" 2>&1 & sleep 5; pkill dns-sd); screencapture -x "$SHOTS/desk.png"
log show --last 1m --style compact --predicate '(process == "mDNSResponder" OR process == "FahisMac" OR process == "nehelper" OR process == "UserNotificationCenter") AND (eventMessage CONTAINS[c] "fahis" OR eventMessage CONTAINS[c] "local network" OR eventMessage CONTAINS[c] "policy")' | cut -c1-260 | tail -60 > "$SHOTS/log.txt"; sw_vers >> "$O"
exit 0
