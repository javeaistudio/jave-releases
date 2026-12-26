#!/bin/bash
# Unpacks the finished app as an update would, exports a video with it, opens
# it, then tries an update. usage: try-app.sh <JAVE-Mac.zip> <swap.sh>
set -euo pipefail
W="$PWD/work"; rm -rf "$W/try"; mkdir -p "$W/try"
ditto -xk "$1" "$W/try"; APP="$W/try/JAVE.app"
say -o "$W/speech.aiff" "This video was made with a video editor on a Mac."
SMOKE_KEEP="$W/titled.png" node mac/smoke.mjs "$APP/Contents/MacOS/JAVE" "$APP/Contents/Resources/app" "$W/speech.aiff"
bash mac/try-update.sh "$APP" "$2"
