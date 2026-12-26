#!/bin/bash
# Refuse engines that would not run on a clean Mac or may not be shipped.
set -euo pipefail
ARCH="${ARCH:-arm64}"; RUNS=1; [ "$ARCH" = "$(uname -m)" ] || { RUNS=0; echo "note: $ARCH build checked without running it"; }
bad=0; say() { echo "PROBLEM: $*"; bad=1; }
check_binary() {
  otool -L "$1" | tail -n +2 | awk '{print $1}' | grep -vE '^(@rpath/|/usr/lib/|/System/)' && say "$1 needs a library a clean Mac does not have" || true
  [ "$(lipo -archs "$1")" = "$ARCH" ] || say "$1 is not for $ARCH"
  local min; min=$(vtool -show-build "$1" | awk '/minos/{print $2}')
  [ "${min%%.*}" -le 13 ] || say "$1 needs macOS $min"
}
if [ -d "${1:-}/bin" ]; then
  F="$1/bin/ffmpeg"
  for f in "$1"/bin/* $(find "$1/lib" -type f -name '*.dylib'); do check_binary "$f"; done
  strings -a "$1"/lib/libavutil*.dylib | grep -E -- '--enable-(gpl|nonfree)' >/dev/null && say "GPL or non-free parts" || true
  list() { sed -n "s/^CONFIG_\(.*\)_$1=yes/\1/p" "$C" | tr A-Z a-z; }; C="$1/components.txt"
  list FILTER > /tmp/filters; list ENCODER > /tmp/encoders
  for x in drawtext ass subtitles zscale tonemap sendcmd crop overlay xfade loudnorm ebur128 afftdn hqdn3d lut3d colorbalance curves; do grep -qx "$x" /tmp/filters || say "no filter $x"; done
  for x in h264_videotoolbox hevc_videotoolbox libopenh264 aac libmp3lame libopus prores_ks png gif; do grep -qx "$x" /tmp/encoders || say "no encoder $x"; done
  if [ $RUNS = 1 ]; then
  "$F" -v error -y -f lavfi -i testsrc2=s=1280x720:d=2 -f lavfi -i sine=d=2 -vf "drawtext=fontfile=/System/Library/Fonts/Supplemental/Arial.ttf:text=JAVE:fontsize=80" -c:v libopenh264 -c:a aac /tmp/t.mp4 || say "test video failed"
  "$F" -v error -y -i /tmp/t.mp4 -c:v h264_videotoolbox -b:v 4M /tmp/v.mp4 && echo "Apple encoder works here" || echo "note: Apple encoder not usable on this machine"
  fi
else
  check_binary "$1/whisper-cli"; [ $RUNS = 0 ] || "$1/whisper-cli" --help >/dev/null 2>&1 || say "whisper-cli does not start"
fi
exit $bad
