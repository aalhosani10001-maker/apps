#!/usr/bin/env bash
# ينزّل محرك النموذج الجاهز ويتأكد من بصمته
set -euo pipefail
cd "$(dirname "$0")/.."; . ci/llama.env
[ -d Vendor/llama.xcframework ] && exit 0
mkdir -p Vendor; curl -sfL --retry 3 -o /tmp/ll.zip "https://github.com/ggml-org/llama.cpp/releases/download/$LLAMA_TAG/llama-$LLAMA_TAG-xcframework.zip"
echo "$LLAMA_SHA  /tmp/ll.zip" | shasum -a 256 -c - > /dev/null
rm -rf /tmp/llx; unzip -q /tmp/ll.zip -d /tmp/llx; cp -R "$(find /tmp/llx -name llama.xcframework -maxdepth 4 | head -1)" Vendor/
