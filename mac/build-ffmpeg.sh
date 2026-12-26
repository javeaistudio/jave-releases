#!/bin/bash
# FFmpeg for JAVE on Mac (Apple silicon, macOS 13+), under the LGPL: shared
# FFmpeg libraries, no GPL or non-free parts. Same source commit as Windows.
set -euo pipefail
export MACOSX_DEPLOYMENT_TARGET=13.0
FFMPEG_BRANCH=release/8.1
FFMPEG_COMMIT=22b33bc196
WORK="$PWD/work"; OUT="$WORK/ffmpeg"; mkdir -p "$WORK/triplets"

cat > "$WORK/triplets/jave-osx.cmake" <<'T'
set(VCPKG_TARGET_ARCHITECTURE arm64)
set(VCPKG_CRT_LINKAGE dynamic)
set(VCPKG_LIBRARY_LINKAGE static)
set(VCPKG_CMAKE_SYSTEM_NAME Darwin)
set(VCPKG_OSX_ARCHITECTURES arm64)
set(VCPKG_OSX_DEPLOYMENT_TARGET 13.0)
set(VCPKG_BUILD_TYPE release)
T
[ -d "$WORK/vcpkg" ] || git clone -q --depth 1 https://github.com/microsoft/vcpkg "$WORK/vcpkg"
"$WORK/vcpkg/bootstrap-vcpkg.sh" -disableMetrics >/dev/null
"$WORK/vcpkg/vcpkg" install --triplet jave-osx --overlay-triplets="$WORK/triplets" \
  freetype 'harfbuzz[core,freetype]' fribidi libass zimg openh264 mp3lame opus libvorbis dav1d libvpx libwebp
DEPS="$WORK/vcpkg/installed/jave-osx"

[ -d "$WORK/src" ] || git clone -q --branch "$FFMPEG_BRANCH" --single-branch https://github.com/FFmpeg/FFmpeg "$WORK/src"
cd "$WORK/src"; git checkout -q "$FFMPEG_COMMIT"
# Only our own libraries: nothing from Homebrew may slip in.
export PKG_CONFIG_LIBDIR="$DEPS/lib/pkgconfig" PKG_CONFIG_PATH=
./configure --prefix="$OUT" --install-name-dir=@rpath --cc=clang --arch=arm64 \
  --pkg-config-flags=--static --disable-autodetect --disable-debug --disable-doc --disable-ffplay \
  --enable-shared --disable-static --enable-version3 --enable-pthreads \
  --enable-videotoolbox --enable-audiotoolbox --enable-securetransport --enable-opencl \
  --enable-zlib --enable-bzlib --enable-iconv \
  --enable-libfreetype --enable-libharfbuzz --enable-libfribidi --enable-libass --enable-libzimg \
  --enable-libopenh264 --enable-libmp3lame --enable-libopus --enable-libvorbis --enable-libdav1d \
  --enable-libvpx --enable-libwebp \
  --extra-cflags="-I$DEPS/include" --extra-ldflags="-L$DEPS/lib" --extra-libs="-lc++" \
  --extra-ldexeflags="-Wl,-rpath,@loader_path/../lib" || { tail -40 ffbuild/config.log; exit 1; }
make -j"$(sysctl -n hw.ncpu)" >/dev/null
make install >/dev/null
rm -rf "$OUT/share/ffmpeg/examples" "$OUT/include" "$OUT/lib/pkgconfig"
mkdir -p "$OUT/licenses"
cp COPYING.LGPLv3 COPYING.LGPLv2.1 LICENSE.md "$OUT/licenses/"
for d in "$DEPS"/share/*/copyright; do cp "$d" "$OUT/licenses/$(basename "$(dirname "$d")").txt"; done
cat > "$OUT/SOURCE.txt" <<S
FFmpeg $FFMPEG_BRANCH at commit $FFMPEG_COMMIT, LGPL version 3 or later.
Source: https://github.com/FFmpeg/FFmpeg/tree/$FFMPEG_COMMIT
Build script: https://github.com/javeaistudio/jave-releases/blob/main/mac/build-ffmpeg.sh
Libraries inside it come from vcpkg $(git -C "$WORK/vcpkg" rev-parse HEAD): https://github.com/microsoft/vcpkg
S
