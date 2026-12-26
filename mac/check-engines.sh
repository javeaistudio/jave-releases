#!/bin/bash
# Refuse engines that would not run on a clean Mac or may not be shipped.
set -euo pipefail
bad=0; say() { echo "PROBLEM: $*"; bad=1; }
check_binary() {
  otool -L "$1" | tail -n +2 | awk '{print $1}' | grep -vE '^(@rpath/|/usr/lib/|/System/)' && say "$1 needs a library a clean Mac does not have" || true
  local min; min=$(vtool -show-build "$1" | awk '/minos/{print $2}')
  [ "${min%%.*}" -le 13 ] || say "$1 needs macOS $min"
}
if [ -d "${1:-}/bin" ]; then
  F="$1/bin/ffmpeg"
  for f in "$1"/bin/* $(find "$1/lib" -type f -name '*.dylib'); do check_binary "$f"; done
  "$F" -hide_banner -version | grep -qE -- '--enable-(gpl|nonfree)' && say "GPL or non-free parts" || true
  "$F" -hide_banner -filters 2>/dev/null | awk '{print $2}' > /tmp/filters
  "$F" -hide_banner -encoders 2>/dev/null | awk '{print $2}' > /tmp/encoders
  for x in drawtext ass subtitles zscale tonemap sendcmd crop overlay xfade loudnorm ebur128 afftdn hqdn3d lut3d colorbalance curves; do grep -qx "$x" /tmp/filters || say "no filter $x"; done
  for x in h264_videotoolbox hevc_videotoolbox libopenh264 aac libmp3lame libopus prores_ks png gif; do grep -qx "$x" /tmp/encoders || say "no encoder $x"; done
  "$F" -v error -y -f lavfi -i testsrc2=s=1280x720:d=2 -f lavfi -i sine=d=2 -vf "drawtext=fontfile=/System/Library/Fonts/Supplemental/Arial.ttf:text=JAVE:fontsize=80" -c:v libopenh264 -c:a aac /tmp/t.mp4 || say "test video failed"
  "$F" -v error -y -i /tmp/t.mp4 -c:v h264_videotoolbox -b:v 4M /tmp/v.mp4 && echo "Apple encoder works here" || echo "note: Apple encoder not usable on this machine"
else
  check_binary "$1/whisper-cli"; "$1/whisper-cli" --help >/dev/null 2>&1 || say "whisper-cli does not start"
fi
exit $bad
