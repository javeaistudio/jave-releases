#!/bin/bash
# Tests the installed JAVE on this Mac and writes a report to the Desktop.
# It uses its own temporary folders: your projects and settings are not touched.
HERE="$(cd "$(dirname "$0")" && pwd)"
APP="${1:-/Applications/JAVE.app}"
REPORT="$HOME/Desktop/JAVE-Mac-report.txt"
BIN="$APP/Contents/MacOS/JAVE"; RES="$APP/Contents/Resources/app"
[ -x "$BIN" ] || { echo "JAVE is not in Applications yet. Drag it there from the .dmg and open it once."; exit 1; }
if pgrep -xq JAVE; then echo "JAVE is open. Quit it with Command-Q, then run this again."; exit 1; fi
WORK="$(mktemp -d)"; bad=0
part() { # <name> <command...>
  echo; echo "== $1"; shift
  if "$@" 2>&1; then echo "RESULT: PASSED"; else echo "RESULT: FAILED"; bad=1; fi
}
# JAVE brings its own Node, so nothing has to be installed.
js() { ELECTRON_RUN_AS_NODE=1 "$BIN" "$@"; }
main() {
  echo "JAVE Mac test"; date
  echo "Mac: $(sysctl -n machdep.cpu.brand_string), $(uname -m), macOS $(sw_vers -productVersion), $(( $(sysctl -n hw.memsize) / 1073741824 )) GB"
  echo "JAVE: $(defaults read "$APP/Contents/Info" CFBundleShortVersionString)"
  [ "$(uname -m)" = arm64 ] || { echo "This Mac has an Intel chip. This JAVE needs M1 or newer."; return 1; }
  say -o "$WORK/speech.aiff" "This video was made with a video editor on a Mac."
  part "Signature" codesign --verify --deep "$APP"
  part "Video encoders (Apple's and the processor)" js "$HERE/try-encoders.mjs" "$RES/vendor/ffmpeg/bin/ffmpeg"
  part "Edit, export, speech, open and close" js "$HERE/smoke.mjs" "$BIN" "$RES" "$WORK/speech.aiff"
  JAVE_NO_GRAPHICS=1 SMOKE_EXPORT_ONLY=1 part "Export without the graphics chip" js "$HERE/smoke.mjs" "$BIN" "$RES" ""
  echo; [ $bad = 0 ] && echo "ALL PASSED" || echo "SOMETHING FAILED (see above)"
}
main 2>&1 | sed "s#$HOME#~#g" | tee "$REPORT"
rm -rf "$WORK"
echo; echo "Report saved on the Desktop: JAVE-Mac-report.txt"
