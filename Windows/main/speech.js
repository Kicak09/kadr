// Speech becomes text on this computer. The model comes from the internet once, when somebody asks for it; the sound never leaves.
// The engine is sherpa-onnx 2 (Apache 2.0). Version 1 must not come back: it held espeak-ng, which is under the GPL.
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { createReadStream } from 'node:fs';
import * as fs from 'node:fs/promises';
import path from 'node:path';

/** NVIDIA Parakeet TDT 0.6B v3 (CC BY 4.0), small numbers made by the sherpa-onnx project */
export const MODEL = {
  name: 'sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8',
  address: 'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8.tar.bz2',
  bytes: 488_140_948,
  sha256: '45894326b0394a80b928be7f80dad937e94275acd0ebbd8de356c95f4d539f9d',
  files: ['encoder.int8.onnx', 'encoder.int8.weights', 'decoder.int8.onnx', 'joiner.int8.onnx', 'tokens.txt'],
  /** Packed and unpacked at the same time, with some room left */
  room: 1_300_000_000,
};
/** The memory of the model is given back after this time without work. */
const REST = 60_000;
const SILENT = 45_000;

export class Speech {
  /**
   * @param folder place for the model
   * @param fetch the way into the internet
   * @param fork () → a process that runs ear.js: { post(message), onMessage(work), onExit(work), kill() }
   */
  constructor({ folder, fetch, fork, model = MODEL }) { Object.assign(this, { folder, fetch, fork, model, work: null, ear: null, turn: 0 }); }

  get place() { return path.join(this.folder, this.model.name); }
  get marker() { return path.join(this.folder, 'gotowy.txt'); }

  async isReady() {
    if ((await fs.readFile(this.marker, 'utf8').catch(() => '')) !== this.model.sha256) return false;
    // A cleaning program may have taken a file away. Then the model has to be fetched again.
    const sizes = await Promise.all(this.model.files.map((file) => fs.stat(path.join(this.place, file)).then(({ size }) => size, () => 0)));
    return sizes.every((size) => size > 0);
  }
  /** What the window asks for a few times a second */
  async state() { return { isReady: await this.isReady(), bytes: this.model.bytes, step: this.work?.step ?? null, part: this.work?.part ?? 0, problem: this.problem ?? null }; }

  // MARK: The model

  /** Begins at once and goes on by itself; `state` tells how far it is. */
  async download() {
    if (this.work || await this.isReady()) return;
    const stop = new AbortController(), work = { step: 'download', part: 0, stop };
    this.work = work;
    this.problem = null;
    work.done = this.bring(work, stop.signal).catch((error) => {
      if (!stop.signal.aborted) this.problem = error?.code === 'ENOSPC' ? FULL : error?.isForPeople ? error.message : 'Nie udało się pobrać modelu mowy. Sprawdź internet i spróbuj ponownie. Pobieranie ruszy od miejsca, w którym stanęło.';
      if (!stop.signal.aborted) console.error('speech model:', error);
    }).finally(() => { if (this.work === work) this.work = null; });
  }

  async cancel() {
    const { work } = this;
    work?.stop.abort();
    this.rest();
    await work?.done;
  }

  async delete() {
    await this.cancel();
    await this.ear?.gone;
    await fs.rm(this.folder, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
  }

  async bring(work, signal) {
    const { model } = this, packed = path.join(this.folder, model.name + '.part');
    await fs.mkdir(this.folder, { recursive: true });
    const has = async () => (await fs.stat(packed).catch(() => null))?.size ?? 0;
    const disk = await fs.statfs(this.folder), free = disk.bavail * disk.bsize;
    if (free + await has() < model.room) throw forPeople(FULL);
    if (await has() > model.bytes) await fs.rm(packed);
    if (await has() < model.bytes) await this.load(packed, await has(), work, signal);
    work.step = 'check';
    const sum = createHash('sha256');
    for await (const piece of createReadStream(packed, { highWaterMark: 1 << 20, signal })) sum.update(piece);
    if (sum.digest('hex') !== model.sha256) {
      await fs.rm(packed, { force: true });
      throw forPeople('Pobrany model mowy jest uszkodzony, więc Kadr go usunął. Spróbuj ponownie.');
    }
    work.step = 'unpack';
    // A tar of a Kadr that was ended may still be at work for a moment.
    await fs.rm(this.place, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 });
    await unpack(packed, this.folder, model.files.map((file) => `${model.name}/${file}`), signal);
    // The marker says that everything is there, so everything has to be on the disk before it, also when the power goes.
    for (const file of model.files) {
      const handle = await fs.open(path.join(this.place, file), 'r+');
      try { if (!(await handle.stat()).size) throw new Error(`${file} is empty`); await handle.sync(); } finally { await handle.close(); }
    }
    signal.throwIfAborted();
    await fs.rm(this.marker, { force: true });
    await fs.writeFile(`${this.marker}.part`, model.sha256, { flush: true });
    await fs.rename(`${this.marker}.part`, this.marker);
    await fs.rm(packed, { force: true });
  }

  async load(packed, from, work, signal) {
    const { model } = this, stop = new AbortController(), end = () => stop.abort();
    signal.addEventListener('abort', end, { once: true });
    // A connection that says nothing for a while is a lost one.
    let clock;
    const wait = () => { clearTimeout(clock); clock = setTimeout(end, SILENT); };
    let file;
    try {
      wait();
      const answer = await this.fetch(model.address, { signal: stop.signal, headers: from ? { range: `bytes=${from}-` } : {} });
      if (!answer.ok || !answer.body) throw new Error(`answer ${answer.status}`);
      const goesOn = from > 0 && answer.status === 206;
      let at = goesOn ? from : 0;
      file = await fs.open(packed, goesOn ? 'a' : 'w');
      for await (const piece of answer.body) {
        wait();
        at += piece.length;
        if (at > model.bytes) throw new Error('longer than expected');
        // Not `write`: on a full disk that writes a part of the piece and says nothing.
        await file.appendFile(piece);
        work.part = at / model.bytes;
      }
      if (at !== model.bytes) throw new Error(`ended after ${at} bytes`);
    } finally {
      clearTimeout(clock);
      signal.removeEventListener('abort', end);
      await file?.close();
    }
    signal.throwIfAborted();
  }

  // MARK: Listening

  /** A new sound begins. The model is read into memory unless it is still there. */
  async begin() {
    if (!await this.isReady()) throw new Error('Najpierw pobierz model mowy.');
    this.turn++;
    if (!this.ear) this.wake();
    await this.ask({ kind: 'begin', turn: this.turn });
    return { turn: this.turn };
  }

  /** @param samples 32 bit numbers, one channel, 16 000 a second → the words that are certain by now */
  hear(turn, samples, isLast) {
    if (turn !== this.turn || !this.ear) throw new Error('Przerwano.');
    return this.ask({ kind: 'hear', turn, samples, isLast });
  }

  wake() {
    const ear = Object.assign(this.fork(), { waiting: new Map(), number: 0 });
    this.ear = ear;
    ear.gone = new Promise((done) => ear.onExit(() => {
      if (this.ear === ear) this.ear = null;
      for (const { reject } of ear.waiting.values()) reject(new Error('Rozpoznawanie mowy przestało działać. Zamknij inne programy i spróbuj ponownie.'));
      done();
    }));
    ear.onMessage(({ number, result, error }) => {
      const { resolve, reject } = ear.waiting.get(number) ?? {};
      ear.waiting.delete(number);
      if (error) reject?.(new Error(error)); else resolve?.(result);
    });
    ear.post({ kind: 'open', folder: this.place, number: 0 });
  }

  ask(message) {
    const { ear } = this;
    clearTimeout(this.clock);
    return new Promise((resolve, reject) => {
      ear.number++;
      ear.waiting.set(ear.number, { resolve, reject });
      ear.post({ ...message, number: ear.number });
    }).finally(() => { if (!ear.waiting.size && this.ear === ear) { clearTimeout(this.clock); this.clock = setTimeout(() => this.rest(), REST); this.clock.unref?.(); } });
  }

  /** Ends the process, with its memory. */
  rest() { clearTimeout(this.clock); this.turn++; this.ear?.kill(); }

  // MARK: Requests of the window

  async answer(url, request) {
    const order = url.pathname.slice('/speech/'.length);
    if (request.method === 'GET' && order === 'state') return this.state();
    if (request.method !== 'POST') return null;
    switch (order) {
      case 'download': await this.download(); return this.state();
      case 'cancel': await this.cancel(); return {};
      case 'delete': await this.delete(); return {};
      case 'begin': return this.begin();
      case 'hear': return this.hear(Number(url.searchParams.get('turn')), new Uint8Array(await request.arrayBuffer()), url.searchParams.has('last'));
      default: return null;
    }
  }
}

const FULL = 'Na dysku jest za mało miejsca na model mowy. Zwolnij około 1,3 GB i spróbuj ponownie.';
const forPeople = (text) => Object.assign(new Error(text), { isForPeople: true });

/** Windows has had its own tar since 2018. */
function unpack(packed, folder, names, signal) {
  const tool = process.platform === 'win32' ? path.join(process.env.SystemRoot ?? 'C:\\Windows', 'System32', 'tar.exe') : 'tar';
  return new Promise((done, fail) => {
    const work = spawn(tool, ['-xjf', packed, '-C', folder, ...names], { signal, windowsHide: true, stdio: ['ignore', 'ignore', 'pipe'] });
    let said = '';
    work.stderr.on('data', (text) => { said = (said + text).slice(-500); });
    work.on('error', fail);
    work.on('close', (code) => { if (code) fail(new Error(`tar: ${code} ${said}`)); else done(); });
  });
}
