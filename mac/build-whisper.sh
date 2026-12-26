#!/bin/bash
# whisper.cpp's command line program with Apple GPU (Metal) support.
set -euo pipefail
export MACOSX_DEPLOYMENT_TARGET=13.0
ARCH="${ARCH:-arm64}"; CPU=(); [ "$ARCH" = arm64 ] && CPU=(-DGGML_CPU_ARM_ARCH=armv8.2-a+dotprod+fp16)
TAG=b5907
WORK="$PWD/work"; OUT="$WORK/whisper"; mkdir -p "$OUT"
[ -d "$WORK/wsrc" ] || git clone -q --depth 1 --branch "$TAG" https://github.com/ggml-org/whisper.cpp "$WORK/wsrc"
cd "$WORK/wsrc"
# No BLAS: its cblas_sgemm needs macOS 13.3, and we promise 13.0.
cmake -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_SYSTEM_NAME=Darwin -DCMAKE_SYSTEM_PROCESSOR="$ARCH" -DCMAKE_OSX_ARCHITECTURES="$ARCH" -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
  -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF ${CPU[@]+"${CPU[@]}"} -DGGML_OPENMP=OFF \
  -DGGML_BLAS=OFF -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON -DWHISPER_BUILD_TESTS=OFF -DWHISPER_SDL2=OFF >/dev/null
cmake --build build --target whisper-cli -j"$(sysctl -n hw.ncpu)" | tail -3
cp build/bin/whisper-cli "$OUT/"; cp LICENSE "$OUT/LICENSE.txt"
