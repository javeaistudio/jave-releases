#!/bin/bash
# Unpacks the finished app as an update would, exports a video with it, opens
# it, then tries an update. usage: try-app.sh <JAVE-Mac.zip> <swap.sh>
# Speech is part of the test on Apple silicon. GitHub's Intel machine has no
# real graphics chip, so try-speech.sh only measures it there.
set -euo pipefail
W="$PWD/work"; rm -rf "$W/try"; mkdir -p "$W/try"
ditto -xk "$1" "$W/try"; APP="$W/try/JAVE.app"
say -o "$W/speech.aiff" "This video was made with a video editor on a Mac."
SPEECH=""; [ "$(uname -m)" = arm64 ] && SPEECH="$W/speech.aiff"
SMOKE_KEEP="$W/titled.png" node mac/smoke.mjs "$APP/Contents/MacOS/JAVE" "$APP/Contents/Resources/app" "$SPEECH"
echo "== encoders"; node mac/try-encoders.mjs "$APP/Contents/Resources/app/vendor/ffmpeg/bin/ffmpeg"
echo "== the same export on a computer without a graphics chip"
JAVE_NO_GRAPHICS=1 SMOKE_EXPORT_ONLY=1 node mac/smoke.mjs "$APP/Contents/MacOS/JAVE" "$APP/Contents/Resources/app" ""
bash mac/try-update.sh "$APP" "$2"
