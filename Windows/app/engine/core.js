// The shared Swift code as WebAssembly, with plain functions around its pointers.
const encoder = new TextEncoder(), decoder = new TextDecoder();

export class Core {
  /**
   * @param code the compiled module
   * @param files where it reads and writes
   * @param window draw, measure, picture, pixels, keep, ask, changed, log
   */
  static async start(code, files, window) {
    const core = new Core();
    Object.assign(core, { files, window, budget: 12, isAwake: false, isBusy: false });
    const memory = () => core.exports.memory;
    const text = (at, length) => decoder.decode(core.bytes(at, length));
    const kadr = {
      ask: (number, at, length) => {
        const question = JSON.parse(text(at, length));
        // Never before the code that asks has come to its end
        Promise.resolve().then(() => window.ask(question)).then((answer) => core.resume(number, answer), (error) => core.resume(number, String(error?.message ?? error), true));
      },
      wake: (delay) => core.wake(delay),
      log: (at, length) => window.log(text(at, length)),
      measure: (font, fontLength, at, length) => window.measure(text(font, fontLength), text(at, length)),
      draw: (words, count, texts, length, width, height, target) =>
        window.draw(new Float64Array(memory().buffer, words, count).slice(), core.bytes(texts, length).slice(), width, height, (bytes) => core.bytes(target, bytes.length).set(bytes)),
      picture: (key, keyLength, data, length, limit, isAhead, size) => {
        const result = window.picture(text(key, keyLength), data ? core.bytes(data, length) : null, limit, isAhead === 1);
        if (typeof result === 'number') return result;
        new Int32Array(memory().buffer, size, 2).set([result.width, result.height]);
        return 1;
      },
      pixels: (key, length, target) => { const bytes = window.pixels(text(key, length)); core.bytes(target, bytes.length).set(bytes); },
      keep: (key, length, pixels, width, height) => window.keep(text(key, length), pixels ? core.bytes(pixels, width * height * 4).slice() : null, width, height),
    };
    const environment = { HOME: '/data', TMPDIR: '/tmp', LANG: 'pl_PL.UTF-8', TZ: window.zone ?? 'Europe/Warsaw', XDG_DATA_HOME: '/data/Support', XDG_CACHE_HOME: '/data/Caches' };
    const system = files.system({ memory, environment, log: window.log });
    const { instance } = code instanceof WebAssembly.Module ? { instance: await WebAssembly.instantiate(code, { kadr, wasi_snapshot_preview1: system }) } : await WebAssembly.instantiate(code, { kadr, wasi_snapshot_preview1: system });
    core.exports = instance.exports;
    core.exports._initialize();
    core.exports.kadr_start();
    return core;
  }

  bytes(at, length) { return new Uint8Array(this.exports.memory.buffer, at, length); }

  /** Lends bytes to the shared code for one call. */
  lend(data, work) {
    const at = this.exports.kadr_alloc(data.length);
    this.bytes(at, data.length).set(data);
    try { return work(at, data.length); } finally { this.exports.kadr_free(at); }
  }

  answer(length) { return length > 0 ? decoder.decode(this.bytes(this.exports.kadr_answer(), length)) : ''; }

  call(name, values = {}) {
    const length = this.lend(encoder.encode(JSON.stringify({ ...values, name })), (at, size) => this.exports.kadr_call(at, size));
    if (length < 0) throw new Error(this.answer(-length));
    const result = JSON.parse(this.answer(length));
    this.window.changed?.();
    return result;
  }

  /** The parts of the state that have changed since the last time */
  news() { return JSON.parse(this.answer(this.exports.kadr_state())); }

  resume(number, answer, isError = false) {
    const data = answer instanceof Uint8Array ? answer : encoder.encode(typeof answer === 'string' ? answer : JSON.stringify(answer ?? null));
    this.lend(data.length ? data : new Uint8Array(1), (at) => this.exports.kadr_resume(number, at, data.length, isError ? 1 : 0));
    this.wake(0);
  }

  // MARK: Tasks of the shared code

  wake(delay) {
    if (delay > 0) { setTimeout(() => this.wake(0), delay); return; }
    if (this.isAwake) return;
    this.isAwake = true;
    // A message comes sooner than a timer, and the window still gets its turn.
    (this.window.soon ?? setImmediate)(() => {
      this.isAwake = false;
      const wait = this.exports.kadr_run(this.budget);
      this.window.changed?.();
      if (wait === 0) this.wake(0); else if (wait > 0) { clearTimeout(this.timer); this.timer = setTimeout(() => this.wake(0), wait); }
    });
  }

  // MARK: Pictures

  frame(film, track, frame) { this.exports.kadr_frame(film, track, frame?.id ?? 0, frame?.width ?? 0, frame?.height ?? 0, frame?.format ?? 1, frame?.colors ?? 0); }

  /** @returns the work for the graphics processor, valid until the next call */
  render(film, time, output, width, height) {
    if (!this.exports.kadr_render(film, time, output, width, height)) return null;
    return this.tape();
  }

  tape() {
    const { exports } = this, { buffer } = exports.memory;
    return { words: new Int32Array(buffer, exports.kadr_tape_words(), exports.kadr_tape_word_count()), bytes: new Uint8Array(buffer, exports.kadr_tape_bytes(), exports.kadr_tape_byte_count()) };
  }
  clearTape() { this.exports.kadr_tape_clear(); }

  // MARK: Sound

  /** Levels and limits interleaved stereo samples in place. */
  limit(samples) {
    const at = this.exports.kadr_alloc(samples.byteLength);
    new Float32Array(this.exports.memory.buffer, at, samples.length).set(samples);
    this.exports.kadr_limiter_process(at, samples.length);
    samples.set(new Float32Array(this.exports.memory.buffer, at, samples.length));
    this.exports.kadr_free(at);
  }
}
