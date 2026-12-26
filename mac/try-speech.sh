#!/bin/bash
# Times whisper.cpp from the finished app, without and with the graphics chip.
# usage: try-speech.sh <JAVE.app> <speech audio>
set -uo pipefail
V="$1/Contents/Resources/app/vendor"; WAV="$PWD/work/speech.wav"; bad=0
"$V/ffmpeg/bin/ffmpeg" -v error -y -i "$2" -ar 16000 -ac 1 "$WAV" || exit 1
try() { # <name> <extra option>
  local s=$SECONDS out="$PWD/work/whisper-$1.log"
  "$V/whisper/whisper-cli" -m "$V"/models/ggml-large*.bin -f "$WAV" -l en -t "$(sysctl -n hw.ncpu)" $2 > "$out" 2>&1 & local p=$!
  while kill -0 $p 2>/dev/null; do [ $((SECONDS - s)) -gt 420 ] && { kill -9 $p; echo "$1: stopped after 7 minutes"; break; }; sleep 1; done
  wait $p 2>/dev/null; echo "$1: $((SECONDS - s)) s"
  grep -iE "video" "$out" && echo "ok  speech recognised ($1)" || bad=1
  grep -iE "system_info|ggml_metal_init: (found|picking|GPU)|use gpu|total time|encode time|error" "$out" | head -12
}
try processor -ng
try graphics ""
exit $bad
