// Are videos made right with Apple's encoder, and with the processor when there
// is none? usage: node try-encoders.mjs <ffmpeg>
// Fails on Apple silicon when Apple's encoder is wrong. GitHub's Intel machine
// has no real graphics chip, so there it is only reported.
import { spawnSync } from 'node:child_process';
import { mkdtempSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const ffmpeg = process.argv[2];
const dir = mkdtempSync(join(tmpdir(), 'jave-enc-'));
const arm = process.arch === 'arm64';
const ff = (args) => spawnSync(ffmpeg, ['-hide_banner', '-y', ...args], { encoding: 'utf8', timeout: 240_000 });
let bad = 0;

const vt = 'h264_videotoolbox';
const ways = [
  // name, encoder settings as JAVE gives them, needed on this machine
  ['preview, Apple', ['-c:v', vt, '-realtime', '1', '-b:v', '3M'], arm],
  ['export, Apple', ['-c:v', vt, '-q:v', '72'], arm],
  ['draft, Apple', ['-c:v', vt, '-q:v', '54'], arm],
  ['export, processor', ['-c:v', 'libopenh264', '-profile:v', 'high', '-rc_mode', 'quality', '-b:v', '80M'], true],
];
const sizes = [['640x360', 1], ['1920x1080', 1], ['2160x3840', 1]];
for (const [name, enc, needed] of ways)
  for (const [size, sec] of sizes) {
    if (name.startsWith('preview') && size === '2160x3840') continue; // previews are small
    const file = join(dir, `${name.replace(/\W+/g, '-')}-${size}.mkv`);
    const src = ['-f', 'lavfi', '-i', `testsrc2=s=${size}:r=30:d=${sec}`];
    const t = Date.now();
    const made = ff(['-v', 'error', ...src, '-pix_fmt', 'yuv420p', ...enc, file]);
    const took = ((Date.now() - t) / 1000).toFixed(1);
    let ok = false;
    let why = (made.stderr ?? '').trim().split('\n')[0] || `code ${made.status ?? made.signal}`;
    if (made.status === 0) {
      const r = ff(['-i', file, ...src, '-lavfi', '[0:v]format=yuv420p,setpts=N/30/TB[a];[1:v]format=yuv420p,setpts=N/30/TB[b];[a][b]ssim=shortest=1', '-f', 'null', '-']);
      const m = /SSIM Y:([\d.]+).*?U:([\d.]+).*?V:([\d.]+)/.exec(r.stderr);
      const n = /frame=\s*(\d+)(?![\s\S]*frame=)/.exec(r.stderr)?.[1];
      ok = !!m && m.slice(1).every((x) => Number(x) > 0.8) && Number(n) >= 30 * sec - 1;
      why = m ? `Y ${m[1]} U ${m[2]} V ${m[3]}, ${n} frames, ${(statSync(file).size * 8 / 1e6 / sec).toFixed(1)} Mbit/s` : 'could not compare';
    }
    console.log(`${ok ? 'ok ' : needed ? 'BAD' : 'n/a'} ${name} ${size} ${took}s: ${why}`);
    if (!ok && needed) bad++;
  }
process.exit(bad ? 1 : 0);
