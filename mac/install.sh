#!/bin/bash
# Installs JAVE on a Mac with an Apple chip:
#   curl -fsSL https://javeai.com/install.sh | bash
#
# It asks for the latest release, checks its signature, downloads it, checks the
# file, puts JAVE in Applications and opens it. No password. Everything is in
# functions called on the last line, so a half-received script does nothing.
# macOS has bash 3.2: keep to what that knows.

API='https://asia-south1-jave-3577e.cloudfunctions.net/checkUpdate'
KEY='gg/QCIcUoHuTC4D+s7tyPAgM8XXRLNT/7qK+026Onkk='
FILES='https://github.com/javeaistudio/jave-releases/releases/download/'
# HQ counts new installs by the downloads of this small file.
COUNTER="${FILES}installer-v1/JAVE-Installer.exe"
TRACK='https://asia-south1-jave-3577e.cloudfunctions.net/track'
APPS='/Applications'
WORK="$HOME/Library/Caches/JAVE Installer"

say() { printf '  %s\n' "$1"; }
stop() {
  printf '\n  \033[31m%s\033[0m\n  Need help? https://javeai.com/contact\n' "$1" >&2
  exit 1
}

# Reads the answer and checks its signature (Ed25519, RFC 8032). macOS's own
# openssl can't be relied on for that, but its JavaScript is always there.
# Prints: version, checksum, size, address. Nothing if it doesn't check out.
read -r -d '' CHECK <<'JS'
function run(argv) {
  let r;
  try { r = JSON.parse(argv[0]).result.release; } catch (e) { return 'bad'; }
  if (!r) return 'none';
  const P = 2n ** 255n - 19n, L = 2n ** 252n + 27742317777372353535851937790883648493n;
  const mod = (x, m = P) => ((x % m) + m) % m;
  const pow = (b, e, m = P) => { let o = 1n; b = mod(b, m); while (e > 0n) { if (e & 1n) o = o * b % m; b = b * b % m; e >>= 1n; } return o; };
  const inv = (x) => pow(x, P - 2n);
  const D = mod(-121665n * inv(121666n)), I = pow(2n, (P - 1n) / 4n);
  const point = (y, odd) => {
    if (y >= P) return null;
    const x2 = mod((y * y - 1n) * inv(D * y * y + 1n));
    let x = pow(x2, (P + 3n) / 8n);
    if (mod(x * x - x2)) x = mod(x * I);
    if (mod(x * x - x2)) return null;
    if (!x && odd) return null;
    if ((x & 1n) !== (odd ? 1n : 0n)) x = P - x;
    return [x, y, 1n, mod(x * y)];
  };
  const add = (p, q) => {
    const a = mod((p[1] - p[0]) * (q[1] - q[0])), b = mod((p[1] + p[0]) * (q[1] + q[0]));
    const c = mod(2n * p[3] * q[3] * D), d = mod(2n * p[2] * q[2]);
    const e = b - a, f = d - c, g = d + c, h = b + a;
    return [mod(e * f), mod(g * h), mod(f * g), mod(e * h)];
  };
  const mul = (s, p) => { let q = [0n, 1n, 1n, 0n]; while (s > 0n) { if (s & 1n) q = add(q, p); p = add(p, p); s >>= 1n; } return q; };
  const num = (b) => b.reduceRight((n, v) => (n << 8n) | BigInt(v), 0n);
  const decode = (b) => point(num(b.slice(0, 31).concat(b[31] & 127)), b[31] > 127);
  const base64 = (s) => {
    const abc = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/', out = [];
    let v = 0, n = 0;
    for (const ch of s.replace(/-/g, '+').replace(/_/g, '/').replace(/=+$/, '')) {
      const i = abc.indexOf(ch);
      if (i < 0) return [];
      v = (v << 6 | i) & 0xffff; n += 6;
      if (n >= 8) { n -= 8; out.push(v >> n & 255); }
    }
    return out;
  };
  // SHA-512. Its constants are the fractions of the roots of the first primes.
  const sha512 = (msg) => {
    const M = 2n ** 64n - 1n, primes = [];
    for (let i = 2; primes.length < 80; i++) if (primes.every((p) => i % p)) primes.push(i);
    const root = (n, k) => { let lo = 0n, hi = 1n << 80n; while (lo < hi) { const m = (lo + hi + 1n) >> 1n; if (m ** k <= n) lo = m; else hi = m - 1n; } return lo & M; };
    const K = primes.map((p) => root(BigInt(p) << 192n, 3n));
    let H = primes.slice(0, 8).map((p) => root(BigInt(p) << 128n, 2n));
    const b = msg.concat(128);
    while (b.length % 128 !== 120) b.push(0);
    for (let i = 56n; i >= 0n; i -= 8n) b.push(Number(BigInt(msg.length * 8) >> i & 255n));
    const rot = (x, n) => (x >> n | x << (64n - n)) & M;
    for (let o = 0; o < b.length; o += 128) {
      const w = [];
      for (let i = 0; i < 16; i++) w.push(b.slice(o + i * 8, o + i * 8 + 8).reduce((n, v) => n << 8n | BigInt(v), 0n));
      for (let i = 16; i < 80; i++) {
        const x = w[i - 15], y = w[i - 2];
        w.push(w[i - 16] + (rot(x, 1n) ^ rot(x, 8n) ^ x >> 7n) + w[i - 7] + (rot(y, 19n) ^ rot(y, 61n) ^ y >> 6n) & M);
      }
      let [a, B, c, d, e, f, g, h] = H;
      for (let i = 0; i < 80; i++) {
        const t = h + (rot(e, 14n) ^ rot(e, 18n) ^ rot(e, 41n)) + (e & f ^ ~e & M & g) + K[i] + w[i] & M;
        const u = (rot(a, 28n) ^ rot(a, 34n) ^ rot(a, 39n)) + (a & B ^ a & c ^ B & c) & M;
        h = g; g = f; f = e; e = d + t & M; d = c; c = B; B = a; a = t + u & M;
      }
      H = H.map((v, i) => v + [a, B, c, d, e, f, g, h][i] & M);
    }
    const out = [];
    for (const v of H) for (let i = 56n; i >= 0n; i -= 8n) out.push(Number(v >> i & 255n));
    return out;
  };
  const verify = (key, msg, sig) => {
    if (key.length !== 32 || sig.length !== 64) return false;
    const a = decode(key), r = decode(sig.slice(0, 32)), s = num(sig.slice(32));
    if (!a || !r || s >= L) return false;
    const h = mod(num(sha512(sig.slice(0, 32).concat(key, msg))), L);
    const l = mul(s, point(mod(4n * inv(5n)), false)), q = add(r, mul(h, a));
    return !mod(l[0] * q[2] - q[0] * l[2]) && !mod(l[1] * q[2] - q[1] * l[2]);
  };
  try {
    const { version, sha256, bytes, url, signature } = r;
    const ok = /^\d{1,5}(\.\d{1,5}){2}$/.test(version) && /^[0-9a-f]{64}$/.test(sha256) && Number.isInteger(bytes) &&
      bytes > 0 && bytes < 2 ** 33 && url.startsWith(argv[2]) && /^[\w:/.-]+\.zip$/.test(url) &&
      verify(base64(argv[1]), Array.from(`jave-update-v1\0${version}\0${sha256}`, (c) => c.charCodeAt(0)), base64(signature));
    return ok ? [version, sha256, bytes, url].join(' ') : 'bad';
  } catch (e) { return 'bad'; }
}
JS

version_of() { /usr/bin/defaults read "$1/Contents/Info" CFBundleShortVersionString 2>/dev/null; }
size_of() { /usr/bin/stat -f %z "$1" 2>/dev/null || echo 0; }

main() {
  printf '\n  \033[32mJAVE\033[0m\n\n'
  [ "$(uname -s)" = Darwin ] || stop 'This command is for Macs. On Windows, use the command shown on javeai.com.'
  [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || stop 'JAVE needs a Mac with an Apple chip (M1 or newer).'
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 13 ] || stop 'JAVE needs macOS 13 or later.'
  [ "$(id -u)" != 0 ] || stop 'Please run the command without sudo.'

  say 'Finding the latest version...'
  local answer version sha bytes url
  answer=$(curl -fsS --proto '=https' --retry 3 --max-time 60 -H 'Content-Type: application/json' \
    -d '{"data":{"version":"0.0.0","platform":"mac"}}' "$API" 2>/dev/null) ||
    stop 'JAVE could not be reached. Check your internet connection, then run the command again.'
  read -r version sha bytes url <<<"$(/usr/bin/osascript -l JavaScript -e "$CHECK" "$answer" "$KEY" "$FILES" 2>/dev/null)"
  [ "$version" != none ] || stop 'JAVE for Mac is coming soon.'
  [ -n "$url" ] || stop 'The download details did not check out, so nothing was installed. Please try again later.'

  # Applications, or this user's own when the Mac doesn't let them change it.
  [ -w "$APPS" ] || { APPS="$HOME/Applications"; mkdir -p "$APPS"; }
  local app="$APPS/JAVE.app" had=
  [ -d "$app" ] && had=$(version_of "$app")
  if [ "$had" = "$version" ] && /usr/bin/codesign --verify --deep --strict "$app" 2>/dev/null; then
    say "JAVE $version is already installed. Opening it."
    open "$app"
    return
  fi

  # The download plus the unpacked app, with room to spare.
  mkdir -p "$WORK" || stop 'The download folder could not be made. Check that your disk is not full.'
  local free=$(($(df -k "$WORK" | awk 'NR==2 {print $4}') * 1024))
  [ "$free" -ge $((bytes * 4)) ] || stop "Your disk is nearly full. Free up $(((bytes * 4 - free) / 1000000000 + 1)) GB or more, then run the command again."

  local zip="$WORK/JAVE-$version.zip" before size failed=0
  find "$WORK" -mindepth 1 -maxdepth 1 ! -name "JAVE-$version.zip" -exec rm -rf {} +
  [ "$(size_of "$zip")" -le "$bytes" ] || rm -f "$zip"
  if [ "$(size_of "$zip")" -lt "$bytes" ]; then
    say "Downloading JAVE $version ($((bytes / 1000000)) MB). Keep this window open."
    # A dropped connection carries on where it stopped.
    while :; do
      before=$(size_of "$zip")
      curl -fL --proto '=https' --connect-timeout 30 --speed-limit 1000 --speed-time 30 -C - --progress-bar -o "$zip" "$url"
      size=$(size_of "$zip")
      [ "$size" -lt "$bytes" ] || break
      if [ "$size" -gt "$before" ]; then failed=0; else failed=$((failed + 1)); fi
      [ "$failed" -lt 5 ] || stop 'The download stopped. Check your internet connection, then run the command again: it carries on where it stopped.'
      say 'Connecting again...'
      sleep $((failed * 2 + 2))
    done
  fi

  say 'Checking the download...'
  if [ "$(/usr/bin/shasum -a 256 "$zip" | cut -d' ' -f1)" != "$sha" ]; then
    rm -f "$zip"
    stop 'The download did not check out, so it was deleted. Please run the command again.'
  fi

  say 'Installing...'
  # Unpacked next to where it goes, so the last step is one quick move.
  local new
  new=$(mktemp -d "$APPS/.jave-install.XXXXXX") || stop 'JAVE could not be put in Applications.'
  trap 'rm -rf "'"$new"'"' EXIT
  /usr/bin/ditto -x -k "$zip" "$new" || stop 'The app could not be unpacked. Check that your disk is not full.'
  /usr/bin/codesign --verify --deep --strict "$new/JAVE.app" 2>/dev/null && [ "$(version_of "$new/JAVE.app")" = "$version" ] ||
    stop 'The app did not check out, so nothing was installed. Please run the command again.'

  if [ -d "$app" ]; then
    # Replacing JAVE while it is open could lose work.
    if pgrep -f "^$app/Contents/MacOS/JAVE" >/dev/null; then
      say 'JAVE is open. Save your work and quit it: the install then carries on by itself.'
      while pgrep -f "^$app/Contents/MacOS/JAVE" >/dev/null; do sleep 1; done
    fi
    mv "$app" "$new/old.app" || stop 'The JAVE you already have could not be replaced. Drag it from Applications to the Bin, then run the command again.'
  fi
  if ! mv "$new/JAVE.app" "$app"; then
    [ -d "$new/old.app" ] && mv "$new/old.app" "$app"
    stop 'JAVE could not be put in Applications. Please run the command again.'
  fi
  rm -rf "$WORK"
  if [ -z "$had" ]; then
    # A new install: one anonymous number for our daily total, nothing about this Mac.
    curl -fsSL --max-time 20 -o /dev/null "$COUNTER" 2>/dev/null
    curl -fsS --max-time 15 -o /dev/null -H 'Origin: https://javeai.com' -H 'Content-Type: text/plain' -d '{"e":"mac"}' "$TRACK" 2>/dev/null
  fi

  printf '\n  \033[32mDone. JAVE %s is installed and opening now.\033[0m\n' "$version"
  say 'You can close this window. Updates come from inside the app.'
  open "$app"
}

main
