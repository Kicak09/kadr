// A small FFmpeg (LGPL, see tools/ffmpeg.sh) does what the window cannot: it turns recordings without a decoder into ones that can be read, and writes HEVC and ProRes.
// It is a program of its own; Kadr only starts it and hands it names of files or finished pictures.
import { spawn } from 'node:child_process';
import * as fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { FULL, patiently } from './files.js';

const BT709 = ['-color_primaries', 'bt709', '-color_trc', 'bt709', '-colorspace', 'bt709', '-color_range', 'tv'];
const sound = ['-c:a', 'aac', '-b:a', '256k'];

/** What is done with a file so that the window can read it */
const WAYS = {
  // AV1 keeps ten bits and HDR, and the window decodes it with or without a graphics card. A key frame every second makes jumping quick.
  film: ({ isLarge }) => ['-map', '0:v:0', '-map', '0:a:0?', '-c:v', 'libsvtav1', '-preset', isLarge ? '10' : '9', '-crf', '20', '-g', '30', '-svtav1-params', 'tune=1:fast-decode=1', '-fps_mode', 'passthrough', ...sound],
  /** The picture is fine, only its sound is not. */
  sound: () => ['-map', '0:v:0', '-map', '0:a:0', '-c:v', 'copy', ...sound],
  picture: () => ['-frames:v', '1', '-q:v', '2'],
};

export class Tool {
  /** @param program place of ffmpeg   @param disk see files.js */
  constructor({ program, disk }) { Object.assign(this, { program, disk, work: null, count: 0 }); }

  /** Runs beside the window and never in front of it. */
  start(options, input = 'ignore') {
    const child = spawn(this.program, ['-hide_banner', '-nostdin', '-y', ...options], { windowsHide: true, stdio: [input, 'pipe', 'pipe'] }), run = { child, said: '', part: 0, length: 0 };
    try { os.setPriority(child.pid, os.constants.priority.PRIORITY_BELOW_NORMAL); } catch { /* It may be over already. */ }
    child.stderr.on('data', (data) => {
      run.said = (run.said + data).slice(-6000);
      const [, hours, minutes, seconds] = /Duration: (\d+):(\d+):([\d.]+)/.exec(run.said) ?? [];
      if (hours && !run.length) run.length = hours * 3600 + minutes * 60 + Number(seconds);
    });
    child.stdout.on('data', (data) => { const at = /out_time_us=(\d+)(?![\s\S]*out_time_us=\d)/.exec(String(data)); if (at && run.length) run.part = Math.min(1, at[1] / 1e6 / run.length); });
    child.stdin?.on('error', () => {});
    run.done = new Promise((done, fail) => {
      child.on('error', fail);
      child.on('close', (code) => {
        if (!code) { done(); return; }
        console.error('ffmpeg:', code, run.said);
        fail(new Error(/No space left|ENOSPC/i.test(run.said) ? FULL : run.isStopped ? 'Przerwano.' : 'Tego pliku nie udało się przygotować. Może być uszkodzony.'));
      });
    });
    run.done.catch(() => {});
    return run;
  }
  stop(run) { if (run) { run.isStopped = true; run.child.stdin?.destroy(); run.child.kill('SIGKILL'); } }

  // MARK: Reading

  /** The new file takes the place and the name of the old one. That one is our own copy or a link: the recording of the user stays as it is. */
  convert(file, kind, facts) {
    const real = this.disk.real(file, true), part = `${real}.part`, turn = ++this.count, work = { turn, run: null, isDone: false, problem: null };
    this.stop(this.work?.run);
    this.work = work;
    work.over = (async () => {
      try {
        const [{ size }, { bavail, bsize }] = await Promise.all([fs.stat(real), fs.statfs(path.dirname(real))]);
        if (bavail * bsize < Math.min(size, 4e9) * 0.6 + 5e7) throw new Error('Na dysku jest za mało miejsca, żeby przygotować to nagranie. Zwolnij miejsce i dodaj je jeszcze raz.');
        work.run = this.start(['-progress', 'pipe:1', '-i', real, ...WAYS[kind](facts), ...(kind === 'picture' ? ['-f', 'image2', '-update', '1'] : ['-movflags', '+faststart', '-f', 'mp4']), part]);
        if (work.isStopped) this.stop(work.run);
        await work.run.done;
        await patiently(() => fs.rename(part, real));
        work.size = (await fs.stat(real)).size;
      } catch (error) {
        work.problem = error.message;
        await fs.rm(part, { force: true, maxRetries: 5, retryDelay: 100 }).catch(() => {});
      }
      work.isDone = true;
    })();
    return { turn };
  }
  state(turn) { const { work } = this; return work?.turn === turn ? { part: work.run?.part ?? 0, isDone: work.isDone, problem: work.problem, size: work.size } : { part: 0, isDone: true, problem: 'Przerwano.' }; }

  // MARK: Writing

  /** Pictures come one after another as RGBA, and the sound lies in a file of its own until the end. */
  async open({ file, width, height, frameRate, bitrate, codec }) {
    await this.drop(this.film?.turn);
    const real = this.disk.real(file, true), picture = `${real}.obraz.part`;
    await fs.mkdir(path.dirname(real), { recursive: true });
    const code = codec === 'prores' ? ['-c:v', 'prores_ks', '-profile:v', '2', '-vendor', 'apl0', '-pix_fmt', 'yuv422p10le']
      : ['-c:v', 'libkvazaar', '-b:v', String(Math.round(bitrate)), '-kvazaar-params', 'preset=ultrafast,period=64', '-pix_fmt', 'yuv420p', '-tag:v', 'hvc1'];
    const run = this.start(['-f', 'rawvideo', '-pix_fmt', 'rgba', '-video_size', `${width}x${height}`, '-framerate', String(frameRate), '-i', 'pipe:0',
      '-vf', 'scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,setparams=color_primaries=bt709:color_trc=bt709:colorspace=bt709:range=tv', ...code, ...BT709, '-f', 'mov', picture], 'pipe');
    this.film = { run, real, picture, codec, turn: ++this.count };
    return { turn: this.film.turn };
  }
  /** @param pixels a stream: a whole picture in 4K takes 33 MB, and many of them would pile up in the memory of this process */
  async frame(turn, pixels) {
    const { film } = this;
    if (film?.turn !== turn) throw new Error('Przerwano.');
    const { child, done } = film.run, { stdin } = child;
    for await (const piece of pixels) {
      if (stdin.destroyed || child.exitCode !== null) break;
      if (!stdin.write(piece)) { let go; await Promise.race([new Promise((ready) => { go = ready; stdin.once('drain', go); }), done]).finally(() => stdin.off('drain', go)); }
    }
    if (stdin.destroyed || child.exitCode !== null) { await done; throw new Error('Przerwano.'); }
    return {};
  }
  /** @param sound a file of numbers (32 bit, stereo, 48 000 a second) or nothing */
  async finish(turn, sound) {
    const { film } = this;
    if (film?.turn !== turn) throw new Error('Przerwano.');
    film.run.child.stdin.end();
    await film.run.done;
    const isMaster = film.codec === 'prores', heard = sound ? ['-f', 'f32le', '-ar', '48000', '-ac', '2', '-i', this.disk.real(sound)] : [], part = `${film.real}.part`;
    const run = film.run = this.start(['-i', film.picture, ...heard, '-map', '0:v', ...(sound ? ['-map', '1:a'] : []), '-c:v', 'copy', '-c:a', ...(isMaster ? ['pcm_s24le'] : ['aac', '-b:a', '256k']),
      ...(isMaster ? [] : ['-tag:v', 'hvc1', '-movflags', '+faststart']), '-f', isMaster ? 'mov' : 'mp4', part]);
    await run.done;
    await patiently(() => fs.rename(part, film.real));
    await this.clean(film);
    this.film = null;
    return { size: (await fs.stat(film.real)).size };
  }
  async clean({ real, picture }) { for (const file of [picture, `${real}.part`]) await fs.rm(file, { force: true, maxRetries: 10, retryDelay: 100 }).catch(() => {}); }
  async drop(turn) {
    const { film } = this;
    if (!film || film.turn !== turn) return {};
    this.film = null;
    this.stop(film.run);
    await film.run.done.catch(() => {});
    await this.clean(film);
    return {};
  }

  /** The window begins anew or the program ends. */
  rest() { if (this.work) this.work.isStopped = true; this.stop(this.work?.run); if (this.film) this.drop(this.film.turn); }

  async answer(url, request) {
    const order = url.pathname.slice('/tool/'.length), turn = Number(url.searchParams.get('turn'));
    if (request.method === 'GET') return order === 'state' ? this.state(turn) : order === 'check' ? { isReady: await this.start(['-version']).done.then(() => true, () => false) } : null;
    if (request.method !== 'POST') return null;
    switch (order) {
      case 'convert': { const { file, kind, isLarge } = await request.json(); if (!Object.hasOwn(WAYS, kind)) return null; return this.convert(file, kind, { isLarge }); }
      case 'cancel': if (this.work?.turn === turn) { this.work.isStopped = true; this.stop(this.work.run); await this.work.over; } return {};
      case 'open': return this.open(await request.json());
      case 'frame': return this.frame(turn, request.body);
      case 'finish': return this.finish(turn, url.searchParams.get('sound'));
      case 'drop': return this.drop(turn);
      default: return null;
    }
  }
}
