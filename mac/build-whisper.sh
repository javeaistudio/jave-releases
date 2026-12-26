#!/bin/bash
# whisper.cpp's command line program with Apple GPU (Metal) support.
set -euo pipefail
export MACOSX_DEPLOYMENT_TARGET=13.0
TAG=b5907
WORK="$PWD/work"; OUT="$WORK/whisper"; mkdir -p "$OUT"
[ -d "$WORK/wsrc" ] || git clone -q --depth 1 --branch "$TAG" https://github.com/ggml-org/whisper.cpp "$WORK/wsrc"
cd "$WORK/wsrc"
cmake -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
  -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF -DGGML_CPU_ARM_ARCH=armv8.2-a+dotprod+fp16 -DGGML_OPENMP=OFF \
  -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON -DWHISPER_BUILD_TESTS=OFF -DWHISPER_SDL2=OFF >/dev/null
cmake --build build --target whisper-cli -j"$(sysctl -n hw.ncpu)" | tail -3
cp build/bin/whisper-cli "$OUT/"; cp LICENSE "$OUT/LICENSE.txt"
