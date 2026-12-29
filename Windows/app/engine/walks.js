// Long walks through a recording for the analyses: small frames one after another, forwards or backwards.
import { Follower, SIDE, isLost } from './follow.js';
import { FrameReader, frames } from './media.js';

/** Frames a second at which a thing is followed, however rarely its place is written down */
const PACE = 15;

/** A small upright picture of a sample, always on the same board */
class Small {
  constructor(side) { this.side = side; }
  draw(sample) {
    const { displayWidth: w, displayHeight: h } = sample, scale = Math.min(1, this.side / Math.max(w, h)), width = Math.max(2, Math.round(w * scale)), height = Math.max(2, Math.round(h * scale));
    if (this.board?.canvas.width !== width || this.board.canvas.height !== height) this.board = new OffscreenCanvas(width, height).getContext('2d', { willReadFrequently: true });
    sample.draw(this.board, 0, 0, width, height);
    return this.board;
  }
  data(sample) { const { canvas } = this.draw(sample); return this.board.getImageData(0, 0, canvas.width, canvas.height); }
}

/** Follows the thing in a box from one moment to both ends of a stretch. */
export class Trail {
  constructor({ file, from, to, time, interval, box }) {
    Object.assign(this, { file, from, to, time: Math.min(Math.max(time, from), to), interval, box, small: new Small(SIDE), reader: new FrameReader(file), found: [], done: 0, times: [] });
    this.work = this.walk();
  }

  async *walk() {
    const first = await this.frame(this.time), [x, y, w, h] = this.box, { width, height } = first, start = [x * width, y * height, w * width, h * height];
    this.keep(this.time, start, first);
    yield;
    yield* this.go(first, start, 1);
    yield* this.go(first, start, -1);
  }
  async frame(time) {
    const sample = await this.reader.at(time);
    if (!sample) throw new Error('W tym miejscu nie ma obrazu.');
    return this.small.data(sample);
  }
  keep(time, [x, y, w, h], { width, height }) { this.found.push([time, x / width, y / height, w / width, h / height]); }

  async *go(first, start, way) {
    const follower = new Follower(first, start), end = way > 0 ? this.to : this.from, count = Math.floor(Math.abs(end - this.time) * PACE + 1e-6), every = Math.max(1, Math.round(this.interval * PACE));
    let missed = 0, held = [];
    for (let done = 0; done < count;) {
      // Backwards the frames are read in pieces of a second and looked at from the end.
      const piece = Math.min(way > 0 ? 6 : PACE, count - done), places = Array.from({ length: piece }, (_, index) => done + index + 1), pictures = new Map();
      for (const place of way > 0 ? places : places.toReversed()) pictures.set(place, await this.frame(this.time + way * place / PACE));
      for (const place of places) {
        const from = performance.now(), picture = pictures.get(place), likeness = follower.step(picture);
        this.times.push(performance.now() - from);
        const isGone = isLost(likeness) || follower.isOutside(picture);
        missed = isGone ? missed + 1 : 0;
        // Hidden for a moment is not lost; what was guessed in between counts once the thing is seen again.
        if (place % every === 0 || place === count) held.push([this.time + way * place / PACE, follower.box, picture]);
        if (!isGone) { for (const step of held) this.keep(...step); held = []; }
        if (missed > PACE * 0.6) { this.done += count - done; return; }
      }
      done += piece;
      this.done += piece;
      yield;
    }
  }

  /** Works for a moment -> how far it is, and the whole way when it is done */
  async next() {
    const until = performance.now() + 150;
    for (;;) {
      const { done } = await this.work.next();
      if (done) { this.close(); return { part: 1, isDone: true, steps: this.found.sort((a, b) => a[0] - b[0]) }; }
      if (performance.now() > until) return { part: Math.min(1, this.done / Math.max(1, (this.to - this.from) * PACE)), isDone: false, steps: [] };
    }
  }
  close() { this.reader.close(); }
}

/** The brightness of every frame of a stretch, some at a time */
export class Grays {
  constructor() { this.small = null; }

  async read({ file, from, to, side, count }) {
    if (this.file !== file || this.place !== from) {
      await this.stop();
      Object.assign(this, { file, small: new Small(side), steps: await frames(file, from, to) });
    }
    const times = [], pictures = [];
    let size = [0, 0];
    while (times.length < count) {
      const { value: sample, done } = await this.steps.next();
      if (done) break;
      try {
        if (sample.timestamp < from - 1e-4) continue;
        const { data, width, height } = this.small.data(sample), gray = new Uint8Array(width * height);
        for (let index = 0; index < gray.length; index++) gray[index] = (data[index * 4] * 77 + data[index * 4 + 1] * 150 + data[index * 4 + 2] * 29) >> 8;
        size = [width, height];
        times.push(sample.timestamp);
        pictures.push(gray);
      } finally { sample.close(); }
    }
    const [width, height] = size, result = new Uint8Array(16 + times.length * (8 + width * height));
    new Int32Array(result.buffer, 0, 3).set([times.length, width, height]);
    new Float64Array(result.buffer, 16, times.length).set(times);
    pictures.forEach((gray, index) => result.set(gray, 16 + times.length * 8 + index * width * height));
    this.place = (times.at(-1) ?? to) + 0.001;
    if (times.length < count) await this.stop();
    return result;
  }
  async stop() { const { steps } = this; Object.assign(this, { file: null, steps: null }); await steps?.return?.(); }
}

/** One recording that is looked at every half a second */
export class Glances {
  async at(file, time) {
    if (this.file !== file) { this.close(); Object.assign(this, { file, reader: new FrameReader(file), small: new Small(960) }); }
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.close(), 5000);
    const sample = await this.reader.at(time);
    return sample ? this.small.draw(sample).canvas : null;
  }
  close() { clearTimeout(this.timer); this.reader?.close(); Object.assign(this, { file: null, reader: null }); }
}
