// Runs the packaged JAVE and makes a real video with it. Any problem stops the build.
// usage: node smoke.mjs <program> <app folder> <speech audio or ''>
import { spawn, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readdirSync, writeFileSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { join } from 'node:path';

const [program, app, speech] = process.argv.slice(2);
const exe = process.platform === 'win32' ? '.exe' : '';
const vendor = join(app, 'vendor');
const ffmpeg = join(vendor, 'ffmpeg', 'bin', `ffmpeg${exe}`);
const work = mkdtempSync(join(tmpdir(), 'jave-smoke-'));
const ws = join(work, 'ws');
mkdirSync(ws, { recursive: true });
const base = { ...process.env, JAVE_HOME: join(work, 'home') };
const engine = {
  ...base,
  ELECTRON_RUN_AS_NODE: '1',
  JAVE_WORKSPACE: ws,
  JAVE_FFMPEG_PATH: ffmpeg,
  JAVE_WHISPER_PATH: join(vendor, 'whisper', `whisper-cli${exe}`),
  JAVE_WHISPER_MODEL: join(vendor, 'models', 'ggml-large-v3-turbo-q5_0.bin'),
};
const fail = (m) => {
  console.error(`SMOKE TEST FAILED: ${m}`);
  process.exit(1);
};
const run = (file, args, env = base, ms = 300_000) => {
  const t = Date.now();
  const r = spawnSync(file, args, { env, encoding: 'utf8', timeout: ms });
  const out = `${r.stdout ?? ''}${r.stderr ?? ''}`;
  if (r.status !== 0) fail(`${args.slice(0, 4).join(' ')} (code ${r.status ?? r.signal}, ${r.error ?? ''})\n${out.slice(-3000)}`);
  console.log(`ok ${((Date.now() - t) / 1000).toFixed(1)}s  ${args.slice(0, 4).join(' ').slice(0, 90)}`);
  return out;
};
const jave = (...args) => run(program, [join(app, 'dist', 'cli.js'), ...args], engine);
const ff = (...args) => run(ffmpeg, ['-hide_banner', '-y', ...args]);

// 1. Every bundled engine starts.
run(join(vendor, 'yt-dlp', `yt-dlp${exe}`), ['--version']);
const clip = join(ws, 'clip.mp4');
const sound = speech ? ['-i', speech] : ['-f', 'lavfi', '-i', 'sine=f=300:d=5'];
ff('-v', 'error', '-f', 'lavfi', '-i', 'testsrc2=s=1280x720:r=30:d=5', ...sound, '-map', '0:v', '-map', '1:a', '-af', 'apad', '-t', '5', '-c:v', 'libopenh264', '-c:a', 'aac', clip);

// 2. JAVE itself builds a timeline and exports it.
console.log(jave('doctor'));
jave('timeline', 'new', '--width', '1280', '--height', '720', '--fps', '30');
jave('timeline', 'add-media', clip);
jave('timeline', 'add-text', 'JAVE', '3', '--start', '1', '--track', 'titles');
const video = join(work, 'export.mp4');
jave('timeline', 'export', video);
if (!existsSync(video)) fail('the export made no file');
const info = spawnSync(ffmpeg, ['-hide_banner', '-i', video], { encoding: 'utf8' }).stderr;
if (!/Duration: 00:00:0(4\.9|5\.)/.test(info) || !/1280x720/.test(info) || !/Audio:/.test(info)) fail(`the exported video is wrong\n${info}`);
// The picture is right when it matches the clip where there is no title, and differs where there is one.
const ssim = (at) => Number(/All:([\d.]+)/.exec(ff('-ss', at, '-i', clip, '-ss', at, '-i', video, '-frames:v', '1', '-lavfi', '[0:v]format=yuv420p[a];[1:v]format=yuv420p[b];[a][b]ssim', '-f', 'null', '-'))?.[1]);
const [plain, titled] = [ssim('0.5'), ssim('2')];
console.log(`picture match: ${plain} without the title, ${titled} with it`);
if (!(plain > 0.9)) fail('the exported picture does not match the clip');
if (!(titled < plain - 0.002)) fail('the title is not in the picture');
if (process.env.SMOKE_KEEP) ff('-v', 'error', '-ss', '2', '-i', video, '-frames:v', '1', process.env.SMOKE_KEEP);

// A title card alone (text on the main track) with an emoji
// that no Mac font can draw: the words must still be in the picture.
{
  const ws2 = join(work, 'ws2'); mkdirSync(ws2);
  const card = (...args) => run(program, [join(app, 'dist', 'cli.js'), 'timeline', ...args], { ...engine, JAVE_WORKSPACE: ws2 });
  card('new', '--width', '1280', '--height', '720', '--fps', '30');
  card('add-text', 'Nandi Hills \u{1F525}', '2');
  const out = join(work, 'card.mp4');
  card('export', out);
  const max = Number(/YMAX=(\d+)/.exec(ff('-ss', '1', '-i', out, '-frames:v', '1', '-vf', 'signalstats,metadata=print', '-f', 'null', '-'))?.[1]);
  console.log(`title card: brightest point ${max}`);
  if (!(max > 150)) fail('the title card is empty');
}

if (process.env.SMOKE_EXPORT_ONLY) {
  console.log('EXPORT TEST PASSED');
  process.exit(0);
}

// 3. Speech is understood.
if (speech) {
  const text = jave('timeline', 'transcribe', '--sentences', '--language', 'en');
  if (!/video/i.test(text)) fail(`the speech was not recognised\n${text.slice(-1500)}`);
}

// 4. The real app opens its window's server, untouched, and quits cleanly.
const port = '5597';
const { ELECTRON_RUN_AS_NODE: _, ...appEnv } = base;
const child = spawn(program, [], { env: { ...appEnv, JAVE_DESKTOP_PORT: port }, stdio: 'ignore' });
let state = null;
for (let i = 0; i < 90 && !state; i++) {
  await new Promise((r) => setTimeout(r, 1000));
  state = await fetch(`http://127.0.0.1:${port}/api/licence`).then((r) => (r.ok ? r.json() : null), () => null);
}
if (!state) fail('the app did not open');
console.log(`app opened; its own files check: ${state.integrity}`);
if (state.integrity !== 'ok') fail('JAVE does not accept its own files');
const account = await fetch(`http://127.0.0.1:${port}/api/account`).then((r) => r.json(), () => null);
console.log(`accounts: ${account?.mode}`);
if (!account?.mode || account.mode === 'off') fail('nobody can sign in: this copy was built without accounts');
const page = await fetch(`http://127.0.0.1:${port}/`).then((r) => r.text());
if (!/<div id="root"/.test(page)) fail('the app page is empty');
// A deleted project goes to the Bin, never away for good.
{
  const dir = mkdtempSync(join(homedir(), 'jave-delete-test-'));
  mkdirSync(join(dir, '.jave')); writeFileSync(join(dir, '.jave', 'project.json'), '{}'); writeFileSync(join(dir, 'clip.txt'), 'x');
  const r = await fetch(`http://127.0.0.1:${port}/api/studio/projects/delete`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ folder: dir }) }).then((x) => x.json(), (e) => ({ error: String(e) }));
  let bin = 'not readable from here';
  if (process.platform === 'darwin') try { bin = readdirSync(join(homedir(), '.Trash')).some((f) => dir.endsWith(f.split(' ')[0])) ? 'yes' : 'NO'; } catch {}
  console.log(`deleted project: ${JSON.stringify(r)}, folder still there: ${existsSync(dir)}, in the Bin: ${bin}`);
  if (!r.recycled || existsSync(dir) || bin === 'NO') fail('a deleted project did not go to the Bin');
}
if (process.platform === 'darwin') {
  child.kill('SIGTERM');
  await new Promise((r) => setTimeout(r, 6000));
  const left = await fetch(`http://127.0.0.1:${port}/`).then(() => true, () => false);
  if (left) fail('JAVE kept running after it was closed');
} else spawnSync('taskkill', ['/pid', String(child.pid), '/T', '/F']);
console.log('SMOKE TEST PASSED');
process.exit(0);
