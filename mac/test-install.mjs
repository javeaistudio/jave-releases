// Runs the website's Mac command (mac/install.sh is a copy of javeai.com/install.sh)
// against a local server with a tiny stand-in app: nothing real is installed.
import { execFileSync as x, spawn } from 'node:child_process';
import { createHash, generateKeyPairSync, sign } from 'node:crypto';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import http from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const top = mkdtempSync(join(tmpdir(), 'jave-inst-'));
const app = (dir, version) => {
  const c = join(dir, 'JAVE.app/Contents');
  mkdirSync(join(c, 'MacOS'), { recursive: true }); mkdirSync(join(c, 'Resources'));
  writeFileSync(join(c, 'Info.plist'), `<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>ai.jave.test</string><key>CFBundleExecutable</key><string>JAVE</string><key>CFBundleShortVersionString</key><string>${version}</string></dict></plist>`);
  cpSync('/bin/sleep', join(c, 'MacOS/JAVE'));
  writeFileSync(join(c, 'Resources/pad.bin'), Buffer.from(Array.from({ length: 3e6 }, () => Math.random() * 256)));
  x('codesign', ['--force', '--deep', '-s', '-', join(dir, 'JAVE.app')], { stdio: 'pipe' });
};
app(join(top, 'new'), '2.0.0'); app(join(top, 'old'), '1.0.0');
x('ditto', ['-c', '-k', '--sequesterRsrc', '--keepParent', join(top, 'new/JAVE.app'), join(top, 'a.zip')]);
const zip = readFileSync(join(top, 'a.zip')), sha = createHash('sha256').update(zip).digest('hex');
const { publicKey, privateKey } = generateKeyPairSync('ed25519');
const key = publicKey.export({ type: 'spki', format: 'der' }).subarray(-32).toString('base64');
const src = readFileSync('mac/install.sh', 'utf8');
const version = (a) => existsSync(a) ? x('defaults', ['read', `${a}/Contents/Info`, 'CFBundleShortVersionString']).toString().trim() : 'none';
let bad = 0;

async function one(name, want, o = {}) {
  const home = join(top, name), apps = join(home, 'Apps'); mkdirSync(apps, { recursive: true });
  if (o.have) cpSync(join(top, o.have, 'JAVE.app'), join(apps, 'JAVE.app'), { recursive: true });
  let drops = o.drops ?? 0, counted = 0; const ranges = [];
  const srv = http.createServer((q, r) => {
    const base = `http://127.0.0.1:${srv.address().port}/`;
    if (q.url === '/install.sh') return r.end(src.replace(/^API=.*/m, `API='${base}api'`).replace(/^KEY=.*/m, `KEY='${key}'`).replace(/^TRACK=.*/m, "TRACK='http://127.0.0.1:9/'").replace(/^FILES=.*/m, `FILES='${base}dl/'`)
      .replace(/^APPS=.*/m, `APPS='${apps}'`).replaceAll("'=https'", "'=http'").replace(/^ {2}\[ "\$\(sysctl.*$/m, '').replace(/\bopen "\$app"/g, 'echo "OPENED $app"'));
    if (q.url === '/api') {
      if (o.offline) return q.socket.destroy();
      if (o.none) return r.end('{"result":{"release":null}}');
      const sig = sign(null, Buffer.from(`jave-update-v1\x002.0.0\0${sha}`), privateKey); if (o.badsig) sig[3] ^= 1;
      return r.end(JSON.stringify({ result: { release: { version: '2.0.0', sha256: sha, bytes: zip.length, url: `${base}dl/v2.0.0/JAVE-Mac.zip`, signature: sig.toString('base64url') } } }));
    }
    if (q.url.includes('Installer')) { counted++; return r.end('x'); }
    const from = +(/bytes=(\d+)/.exec(q.headers.range ?? '')?.[1] ?? 0); ranges.push(from);
    const body = Buffer.from(zip.subarray(from)); if (o.corrupt) body[100] ^= 1;
    r.writeHead(from ? 206 : 200, { 'content-length': body.length, ...(from ? { 'content-range': `bytes ${from}-${zip.length - 1}/${zip.length}` } : {}) });
    if (drops-- > 0) r.write(body.subarray(0, 900000), () => setTimeout(() => q.socket.destroy(), 200)); else r.end(body);
  });
  await new Promise((k) => srv.listen(0, '127.0.0.1', k));
  let open; if (o.open) { open = spawn(join(apps, 'JAVE.app/Contents/MacOS/JAVE'), ['9']); }
  const t = Date.now();
  const p = spawn('/bin/bash', ['-c', `curl -fsSL http://127.0.0.1:${srv.address().port}/install.sh | bash`], { env: { ...process.env, HOME: home } });
  let out = ''; p.stdout.on('data', (d) => { out += d; }); p.stderr.on('data', (d) => { out += d; });
  const code = await new Promise((k) => p.on('close', k)); srv.close();
  const got = `exit ${code}, app ${version(join(apps, 'JAVE.app'))}, counted ${counted}`;
  const left = readdirSync(apps).filter((f) => f !== 'JAVE.app');
  const fine = got === want && !left.length && (!o.open || Date.now() - t > 7000) && (!o.drops || ranges.length === o.drops + 1) && (!want.startsWith('exit 0') || out.includes('OPENED'));
  if (!fine) bad++;
  console.log(`${fine ? 'ok ' : 'BAD'} ${name}: ${got}${left.length ? ` LEFT ${left}` : ''} [${ranges}] ${Date.now() - t} ms`);
  console.log(out.split('\n').filter((l) => /^ {2}\S/.test(l) || (!fine && l.trim())).map((l) => `      ${l.trim()}`).join('\n'));
}
await Promise.all([
  one('good', 'exit 0, app 2.0.0, counted 1'), one('drops', 'exit 0, app 2.0.0, counted 1', { drops: 2 }),
  one('replaces', 'exit 0, app 2.0.0, counted 0', { have: 'old' }), one('open', 'exit 0, app 2.0.0, counted 0', { have: 'old', open: 1 }),
  one('same', 'exit 0, app 2.0.0, counted 0', { have: 'new' }), one('corrupt', 'exit 1, app none, counted 0', { corrupt: 1 }),
  one('badsig', 'exit 1, app 1.0.0, counted 0', { badsig: 1, have: 'old' }), one('none', 'exit 1, app none, counted 0', { none: 1 }),
  one('offline', 'exit 1, app none, counted 0', { offline: 1 }),
]);
rmSync(top, { recursive: true, force: true });
console.log(bad ? `${bad} FAILED` : 'INSTALL COMMAND PASSED'); process.exit(bad ? 1 : 0);
