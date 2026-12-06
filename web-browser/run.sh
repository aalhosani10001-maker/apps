#!/bin/bash
# الاستخدام: run.sh task.json [session] [outdir]
# يشغّل المتصفح عن بعد، ينتظر، وينزّل النتيجة.
set -e
REPO=aalhosani10001-maker/apps
TASK_FILE=$1; SESSION=${2:-default}; OUT=${3:-/home/claude/browse-out}
gh workflow run web-browser.yml -R $REPO -f task="$(cat "$TASK_FILE")" -f session="$SESSION"
sleep 6
RUN=$(gh run list -R $REPO -w web-browser.yml -L 1 --json databaseId -q '.[0].databaseId')
echo "run $RUN"
gh run watch $RUN -R $REPO --exit-status > /dev/null 2>&1 || echo "run ended with failure"
rm -rf "$OUT"; mkdir -p "$OUT"
gh run download $RUN -R $REPO -n result -D "$OUT" && ls "$OUT" && cat "$OUT/log.txt"
