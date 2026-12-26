#!/bin/bash
# Tries JAVE's own update step on the finished app: a good update replaces the
# app and opens it; a broken one puts the old app back.
# usage: try-update.sh <JAVE.app> <swap.sh>
set -uo pipefail
SRC="$1"; SWAP="$(cat "$2")"; DIR="$HOME/Applications/jave-try"; APP="$DIR/JAVE.app"; TMP="$DIR/.JAVE-update"
mark() { cat "$1/Contents/Resources/mark" 2>/dev/null; }
fail() { echo "UPDATE TEST FAILED: $*"; exit 1; }
quit() { pkill -f "$APP/Contents/MacOS/"; for i in $(seq 1 20); do pgrep -f "$APP/Contents/MacOS/" >/dev/null || return 0; sleep 0.5; done; pkill -9 -f "$APP/Contents/MacOS/"; sleep 1; }
setup() { # both copies share disk space (cp -c)
  quit; rm -rf "$DIR"; mkdir -p "$TMP"
  cp -cR "$SRC" "$APP"; echo old > "$APP/Contents/Resources/mark"
  cp -cR "$SRC" "$TMP/JAVE.app"; echo new > "$TMP/JAVE.app/Contents/Resources/mark"
}
start_old() { open "$APP"; for i in $(seq 1 60); do PID=$(pgrep -f "$APP/Contents/MacOS/JAVE$" | head -1); [ -n "$PID" ] && return; sleep 0.5; done; fail "the old app did not start"; }

setup; start_old
bash -c "$SWAP" jave-update "$PID" "$APP" "$TMP/JAVE.app" "$TMP" & HELPER=$!
sleep 2; [ "$(mark "$APP")" = old ] || fail "it swapped while JAVE was still open"
kill "$PID"; wait $HELPER || fail "the helper reported a problem"
[ "$(mark "$APP")" = new ] || fail "the new app is not in place"
pgrep -f "$APP/Contents/MacOS/" >/dev/null || fail "the new app is not open"
[ ! -e "$APP.old" ] && [ ! -e "$TMP" ] || fail "files were left behind"
echo "ok  a good update replaces JAVE and opens it"

setup; start_old
printf '#!/bin/bash\nexit 1\n' > "$TMP/JAVE.app/Contents/MacOS/JAVE"
bash -c "$SWAP" jave-update "$PID" "$APP" "$TMP/JAVE.app" "$TMP" & HELPER=$!
kill "$PID"; wait $HELPER && fail "a broken update was reported as fine"
[ "$(mark "$APP")" = old ] || fail "the old app did not come back"
sleep 3; pgrep -f "$APP/Contents/MacOS/" >/dev/null || fail "the old app was not opened again"
echo "ok  a broken update brings the old JAVE back"
quit; rm -rf "$DIR"; echo "UPDATE TEST PASSED"
