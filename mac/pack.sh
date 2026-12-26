#!/bin/bash
# Packages JAVE for Mac from the finished files the Windows release is made
# of (payload.tar.gz) and the engines built by mac-engines.yml.
# ARCH=arm64 (the app people get) or x64 (the same app for an Intel Mac, to run
# the tests where there is no Apple-silicon machine). Either kind of Mac builds both.
# usage: pack.sh <payload.tar.gz> <ffmpeg.tar.gz> <whisper.tar.gz>
set -euo pipefail
ARCH="${ARCH:-arm64}"; ROOT="$PWD"; WORK="$ROOT/work"; APP="$WORK/payload/app"; rm -rf "$WORK/payload" "$WORK/release"; mkdir -p "$WORK/payload" "$WORK/cache"
tar -xzf "$1" -C "$WORK/payload"
P="$WORK/payload/pins.json"; pin() { node -p "require('$P').$1"; }
V="$APP/vendor"; mkdir -p "$V/models" "$V/yt-dlp"
tar -xzf "$2" -C "$V"; tar -xzf "$3" -C "$V"

fetch() { # <pin> <destination>
  local f="$WORK/cache/$(basename "$2")"
  [ "$(shasum -a 256 "$f" 2>/dev/null | cut -d' ' -f1)" = "$(pin "$1.sha256")" ] || curl -sSL --fail --retry 5 -o "$f" "$(pin "$1.url")"
  [ "$(shasum -a 256 "$f" | cut -d' ' -f1)" = "$(pin "$1.sha256")" ] || { echo "$2 did not match its checksum"; exit 1; }
  cp "$f" "$2"
}
fetch model "$V/models/$(pin model.file)"
fetch voice "$V/models/$(pin voice.file)"
fetch ytdlp "$V/yt-dlp/yt-dlp"; chmod 755 "$V/yt-dlp/yt-dlp"

cd "$APP"
corepack pnpm install --prod --frozen-lockfile --ignore-scripts --os=darwin --cpu="$ARCH" --config.node-linker=hoisted --config.lockfile=true
rm -f pnpm-lock.yaml pnpm-workspace.yaml; mv "$WORK/payload/package.shipped.json" package.json
# Only this Mac's native files.
ORT=node_modules/onnxruntime-node/bin
if [ -d "$ORT" ]; then
  find "$ORT" -mindepth 2 -maxdepth 2 -type d ! -name darwin -exec rm -rf {} +
  find "$ORT" -mindepth 3 -maxdepth 3 -type d ! -name "$ARCH" -exec rm -rf {} +
fi
find "$ORT" -name '*.node' | grep -q "darwin/$ARCH/" && echo "ONNX Runtime: Mac files present" || echo "WARNING: ONNX Runtime has no Mac files"
[ -f node_modules/@openai/codex-darwin-$ARCH/package.json ] && echo "Codex: Mac program present" || echo "WARNING: no Mac program for Codex"
[ ! -e src ] && [ ! -e node_modules/ffmpeg-static ] || { echo "something that must not ship is in the app"; exit 1; }
cd "$ROOT"

CSC_IDENTITY_AUTO_DISCOVERY=false npx --yes "electron-builder@$(pin builder)" --mac dmg zip "--$ARCH" \
  --projectDir "$APP" --config "$WORK/payload/build/electron-builder.mac.json" \
  "--config.electronVersion=$(pin electron)" "--config.directories.output=$WORK/release" \
  "--config.directories.buildResources=$WORK/payload/build" \
  "--config.mac.entitlements=$WORK/payload/build/entitlements.mac.plist" \
  "--config.mac.entitlementsInherit=$WORK/payload/build/entitlements.mac.plist" --publish never
BUILT="$WORK/release/mac"; [ "$ARCH" = arm64 ] && BUILT="$WORK/release/mac-arm64"
codesign --verify --deep --strict "$BUILT/JAVE.app"; echo "signature is whole"
# Every program inside must be for this chip (or for both).
WANT="$ARCH"; [ "$ARCH" = x64 ] && WANT=x86_64
for f in "$BUILT/JAVE.app/Contents/MacOS/JAVE" "$BUILT/JAVE.app/Contents/Resources/app/vendor/ffmpeg/bin/ffmpeg" \
  "$BUILT/JAVE.app/Contents/Resources/app/vendor/whisper/whisper-cli" "$BUILT/JAVE.app/Contents/Resources/app/vendor/yt-dlp/yt-dlp"; do
  lipo -archs "$f" | grep -qw "$WANT" || { echo "wrong chip or missing: $f"; exit 1; }
done; echo "every program is for $WANT"
# What Windows ships with a native part must be in the finished app too.
IN="$BUILT/JAVE.app/Contents/Resources/app/node_modules"
for m in "@openai/codex-darwin-$ARCH" "@lydell/node-pty-darwin-$ARCH" onnxruntime-node; do
  [ -f "$IN/$m/package.json" ] && echo "in the app: $m" || { echo "missing in the app: $m"; exit 1; }
done
ls -la "$WORK/release"
