#!/usr/bin/env bash
# يبني النواة نفسها على لينكس ويجربها بنموذج حقيقي (أرخص من خادم الماك)
set -uo pipefail
cd "$(dirname "$0")/.."; HERE=$(pwd); T=/tmp/aq; mkdir -p $T
. ci/llama.env
if [ ! -d $T/ll ]; then
  mkdir -p $T/ll
  curl -sfL "https://github.com/ggml-org/llama.cpp/releases/download/$LLAMA_TAG/llama-$LLAMA_TAG-bin-ubuntu-x64.tar.gz" | tar xz -C $T/ll || { echo "فشل تنزيل المحرك"; exit 1; }
  git -c advice.detachedHead=false clone -q --depth 1 -b "$LLAMA_TAG" https://github.com/ggml-org/llama.cpp $T/src
fi
LIB=$(dirname "$(find $T/ll -name 'libllama.so*' | head -1)")
[ -e "$LIB/libllama.so" ] || ln -s "$(ls $LIB/libllama.so.* | head -1)" $LIB/libllama.so
for l in ggml ggml-base; do [ -e $LIB/lib$l.so ] || ln -s "$(ls $LIB/lib$l.so.* | head -1)" $LIB/lib$l.so; done
mkdir -p $T/mod/llama $T/mod/zlib
cp $T/src/include/llama.h $T/src/ggml/include/*.h $T/mod/llama/
echo 'module llama { header "llama.h" link "llama" export * }' > $T/mod/llama/module.modulemap
echo '#include <zlib.h>' > $T/mod/zlib/z.h; echo 'module zlib { header "z.h" link "z" export * }' > $T/mod/zlib/module.modulemap
mkdir -p $T/s; printf -- '---\nname: demo-skill\ndescription: تجربة استيراد المهارات\n---\n# مهارة تجربة\nاكتب كل شيء مرتين.\n' > $T/s/SKILL.md; echo x > $T/s/note.txt
(cd $T && rm -f s.zip && zip -qr s.zip s)
swiftc -O -g -swift-version 5 Core/*.swift tests/main.swift -I $T/mod/llama -I $T/mod/zlib -L $LIB -lggml -lggml-base -Xlinker -rpath -Xlinker $LIB -o $T/run 2>&1 | grep -E "error|warning: unre" | head -40
[ -x $T/run ] || { echo "فشل البناء"; exit 1; }
M=""; if [ -n "${1:-}" ]; then M=$T/$(basename "$1"); [ -s $M ] || curl -sfL --retry 3 -o $M "https://huggingface.co/$1"; ls -la $M; fi
mkdir -p $T/out; OUT=$T/out LIB=$LIB LD_LIBRARY_PATH=$LIB timeout 3000 $T/run "$HERE" "$M" $T/s.zip
