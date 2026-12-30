// The engine of Kadr: the shared Swift code, the decoders and the graphics processor live in this one worker.
import { Core } from './core.js';
import { Easel } from './canvas.js';
import { Files } from './files.js';
import { Eyes, SLOW } from './eyes.js';
import { GPU } from './gpu.js';
import { canEncodeVideo } from 'mediabunny';
import { FilmWriter, FrameReader, Mixer, RATE, Stretcher, disk, forget, open, probe, sound, still } from './media.js';
import { DiskStore } from './store.js';
import { Conversion, Isolation, ToolWriter, ask, decodeHEIC } from './tool.js';
import { Glances, Grays, Trail } from './walks.js';

const send = (message, transfer = []) => self.postMessage(message, transfer);
const epoch = () => performance.timeOrigin + performance.now();
const nextPicture = () => new Promise((done) => (self.requestAnimationFrame ?? ((work) => setTimeout(work, 16)))(done));

let core, gpu, easel, eyes, files, view;
const state = {};
let frameCount = 0;

// MARK: State

let isTelling = false;
/** Tells the page what has changed, once for everything that happens in a row. */
function changed() {
  if (isTelling || !core) return;
  isTelling = true;
  soon(() => {
    isTelling = false;
    const news = core.news();
    if (!Object.keys(news).length) return;
    const before = { ...state };
    Object.assign(state, news);
    send({ event: 'state', news });
    if (news.library) loadFonts();
    if (news.player) preview.follow(before.player, state.player);
    else if (news.film) preview.redraw();
  });
}

const channel = new MessageChannel(), waiting = [];
channel.port1.onmessage = () => waiting.shift()();
const soon = (work) => { waiting.push(work); channel.port2.postMessage(0); };

// MARK: Fonts

const loaded = new Set();
async function loadFonts() {
  const found = [...files.find('/app/Fonts')?.children ?? []].map(([name]) => ['/app/Fonts/' + name, name]).concat([...files.find('/data/Documents/UserFonts')?.children ?? []].map(([name]) => ['/data/Documents/UserFonts/' + name, name]));
  const fresh = found.filter(([path, name]) => /\.(ttf|otf)$/i.test(name) && !loaded.has(path));
  if (!fresh.length) return;
  for (const [path] of fresh) loaded.add(path);
  await Promise.all(fresh.map(async ([path, name]) => {
    try { self.fonts.add(await new FontFace(name, files.bytes(path, files.find(path), 0, Infinity).slice(), { weight: '100 900' }).load()); } catch (error) { console.error(`font ${name}: ${error.message}`); }
  }));
  if (core) { core.call('fontsReady'); preview.redraw(); }
}

// MARK: Pictures of a film

const known = new Set();
/** A recording cannot be read any more: says so once when its file is gone. */
async function missed(file) {
  if (known.has(file) || (await fetch(DiskStore.url(file), { method: 'HEAD' })).status !== 404 || known.has(file)) return;
  known.add(file);
  send({ event: 'error', text: `Pliku „${file.split('/').pop()}” nie ma już na dysku. W zakładce Media dotknij go i wybierz „Wskaż plik ponownie”.` });
}

class Pictures {
  constructor(film, plan) { Object.assign(this, { film, readers: new Map(), shown: new Map(), people: new Map(), numbers: new Map(), masks: new Map(), isHasty: false }); this.plan = plan; }

  set plan(plan) {
    this.tracks = plan ? plan.tracks.filter((track) => !track.isSound) : [];
    const known = new Set(this.tracks.flatMap((track) => track.segments.map((segment) => this.key(track, segment))));
    for (const [key, reader] of this.readers) if (!known.has(key)) { reader.close(); this.readers.delete(key); }
  }
  // A new cut keeps the decoders of the shots that stay where they were in their file.
  key(track, segment) { return `${track.id}|${segment.file}|${Math.round(segment.sourceStart * 1000)}`; }

  reader(track, segment) {
    const key = this.key(track, segment);
    let reader = this.readers.get(key);
    if (!reader) this.readers.set(key, reader = new FrameReader(segment.file));
    reader.used = performance.now();
    return reader;
  }

  static source(segment, time) { return segment.sourceStart + Math.min(Math.max(0, time - segment.start), segment.duration) * (segment.duration ? segment.sourceDuration / segment.duration : 1); }

  /** Hands the frames of this moment to the shared code. */
  async load(time, isPlaying = false) {
    const found = await Promise.all(this.tracks.map(async (track) => {
      const segments = track.segments.filter((segment) => segment.file);
      const segment = segments.find((one) => time >= one.start - 1e-6 && time < one.start + one.duration - 1e-6) ?? (time >= (segments.at(-1)?.start ?? Infinity) ? segments.at(-1) : null);
      // The next shot opens its file before it is needed.
      if (isPlaying) { const next = segments.find((one) => one.start > time && one.start < time + 1.2); if (next) this.reader(track, next).at(next.sourceStart); }
      if (!segment || time > segment.start + segment.duration + 0.05) return [track, null, null];
      const source = Pictures.source(segment, time);
      return [track, segment, await this.reader(track, segment).at(source).catch((error) => { console.error(`${segment.file}: ${error.message}`); missed(segment.file); return null; })];
    }));
    for (const [track, segment, sample] of found) {
      const before = this.shown.get(track.id);
      // A silhouette that was made in a hurry is made well as soon as the film stands still.
      if (before === sample && !(sample && !this.isHasty && this.masks.get(track.id)?.isHasty && this.people.has(track.id))) continue;
      // A closed sample cannot be read any more; its picture is on the graphics processor already.
      this.shown.set(track.id, sample);
      if (!sample) { core.frame(this.film, track.id, null); continue; }
      let frame;
      // The film may have been changed or left while its picture was on the way; the next drawing asks again.
      try { frame = sample.toVideoFrame(); } catch (error) { if (!/closed/i.test(error.message)) throw error; this.shown.delete(track.id); continue; }
      const id = ++frameCount;
      try { gpu.addFrame(id, frame, frame.displayWidth, frame.displayHeight); core.frame(this.film, track.id, { id, width: frame.displayWidth, height: frame.displayHeight, format: 1, colors: 0 });
        this.numbers.set(track.id, id);
        // Where somebody was cut out a moment ago, the next picture gets its silhouette at once.
        if (this.people.has(track.id)) await this.cutOut(id, frame, this.people.get(track.id), track.id, segment.file, sample.timestamp);
      } finally { frame.close(); }
    }
    const old = performance.now() - 4000;
    for (const [key, reader] of this.readers) if (reader.used < old && this.readers.size > this.tracks.length + 2) { reader.close(); this.readers.delete(key); }
  }

  /** Draws one moment into a picture of the graphics processor. -> false when there is nothing to draw */
  draw(time, output, width, height) {
    const tape = core.render(this.film, time, output, width, height);
    if (tape) gpu.play(tape);
    core.clearTape();
    return tape !== null;
  }
  /** The same with everybody cut out who has to be: the first drawing tells whose silhouette is missing. */
  async drawSeen(time, output, width, height) {
    for (let turn = 0; turn < 4; turn++) {
      if (!this.draw(time, output, width, height)) return false;
      for (const track of [...this.people.keys()]) if (!core.exports.kadr_was_asked(this.numbers.get(track) ?? 0)) this.people.delete(track);
      if (!await this.look()) break;
    }
    return true;
  }

  /** While the preview plays on a slow computer the same silhouette serves a few frames, and one look at the person is enough. The finished film and a picture that stands still know nothing of this. */
  async cutOut(id, frame, turn, track, file, time) {
    let mask = null;
    const last = this.masks.get(track), goesOn = this.isHasty && last?.file === file && time > last.time && time - last.time < 0.3;
    if (goesOn && time < last.until) mask = last.mask; else {
      const hint = { near: goesOn && last.turn % 10 ? last.near : null }, from = performance.now();
      try { mask = await eyes.person(frame, frame.displayWidth, frame.displayHeight, turn, this.isHasty ? hint : null); } catch (error) { report(error); }
      // The model may take about half of the time.
      const pause = Math.min(0.2, Math.max(0, 2 * (performance.now() - from) / 1000 - 0.04));
      this.masks.set(track, { mask, file, time, until: time + pause, near: hint.near, turn: goesOn ? last.turn + 1 : 1, isHasty: this.isHasty });
    }
    const number = mask ? ++frameCount : 0;
    if (mask) gpu.addFrame(number, mask, mask.width, mask.height);
    core.exports.kadr_person(id, number, mask?.width ?? 0, mask?.height ?? 0);
  }

  /** Makes the masks that the last drawing has missed. -> whether it is worth drawing again */
  async look() {
    if (!core.exports.kadr_missing()) return false;
    const { people, pictures } = core.call('missingMasks');
    let isNew = false;
    for (const [id, turn] of people) {
      const track = [...this.numbers].find(([, number]) => number === id)?.[0], sample = this.shown.get(track);
      if (track === undefined || !sample) continue;
      this.people.set(track, turn);
      let frame;
      try { frame = sample.toVideoFrame(); } catch { this.shown.delete(track); continue; }
      try { await this.cutOut(id, frame, turn, track, null, sample.timestamp); isNew = true; } finally { frame.close(); }
    }
    for (const path of pictures) { await findObject(path); isNew = true; }
    return isNew;
  }

  /** The same, but no picture may be missing. */
  async drawWhole(time, output, width, height) {
    for (let turn = 0; turn < 12; turn++) {
      if (!await this.drawSeen(time, output, width, height)) return false;
      if (!await easel.settled()) break;
    }
    return true;
  }

  close() {
    for (const reader of this.readers.values()) reader.close();
    core.exports.kadr_forget_frames(this.film);
  }
}

/** Finds the main thing on a photo for the shared code. */
async function findObject(path) {
  let mask = null;
  try {
    const picture = await createImageBitmap(new Blob([files.bytes(path, files.find(path), 0, Infinity)]));
    try { mask = await eyes.object(picture); } finally { picture.close(); }
  } catch (error) { report(error); }
  const number = mask ? ++frameCount : 0;
  if (mask) gpu.addFrame(number, mask, mask.width, mask.height);
  core.lend(new TextEncoder().encode(path), (at, size) => core.exports.kadr_object(at, size, number, mask?.width ?? 0, mask?.height ?? 0));
}

// MARK: Preview

const OUTPUT = -1;
const preview = {
  pictures: null, mixer: null, isWanted: false, isDrawing: false, turn: 0,

  resize(width, height) { this.view = [width, height]; this.redraw(); },

  follow(old, now) {
    if (!old || old.plans !== now.plans) this.renew();
    if (now.isPlaying && (!old?.isPlaying || old.starts !== now.starts || old.plans !== now.plans)) this.play();
    else if (!now.isPlaying && old?.isPlaying) this.stop();
    if (!now.isPlaying && (!old || ['time', 'plans', 'looks', 'isPlaying', 'edge', 'hasFilm'].some((name) => JSON.stringify(old[name]) !== JSON.stringify(now[name])))) this.redraw();
  },

  renew() {
    const plan = core.call('plan');
    this.pictures ??= new Pictures(0, null);
    this.pictures.plan = plan;
    this.mixer = plan ? new Mixer(plan) : null;
  },

  get size() {
    const { width, height } = state.film?.canvas ?? { width: 1080, height: 1920 }, [w, h] = this.view ?? [width, height], scale = Math.min(1, Math.max(w / width, h / height));
    return [Math.max(2, Math.round(width * scale / 2) * 2), Math.max(2, Math.round(height * scale / 2) * 2)];
  },

  redraw() {
    this.isWanted = true;
    if (!this.isDrawing && !state.player?.isPlaying) this.work();
  },

  async work() {
    this.isDrawing = true;
    try {
      while (this.isWanted && !state.player?.isPlaying) {
        this.isWanted = false;
        const { edge, time } = state.player ?? {};
        if (!this.pictures || !state.player?.hasFilm) { this.clear(); continue; }
        if (edge) { await this.showEdge(edge); continue; }
        this.pictures.isHasty = false;
        await this.pictures.load(time);
        await this.show(time);
      }
    } catch (error) { report(error); } finally { this.isDrawing = false; }
    if (this.isWanted && !state.player?.isPlaying) this.work();
  },

  async show(time) {
    const [width, height] = this.size;
    if (!this.output || this.output.width !== width || this.output.height !== height) {
      gpu.dropFrame(OUTPUT);
      this.output = gpu.addOutput(OUTPUT, width, height);
      [view.canvas.width, view.canvas.height] = [width, height];
    }
    if (!await this.pictures.drawSeen(time, OUTPUT, width, height) || !this.output) return;
    gpu.show(this.output, view.context, view.format);
    this.count = (this.count ?? 0) + 1;
    this.shown = time;
  },

  /** The plain picture of a recording, while an edge is being moved */
  async showEdge({ file, time }) {
    const picture = await still(file, time, 1280);
    const texture = gpu.make(picture.width, picture.height, 'rgba8unorm', 4 | 2 | 16);
    gpu.device.queue.copyExternalImageToTexture({ source: picture }, { texture }, [picture.width, picture.height]);
    [view.canvas.width, view.canvas.height] = [picture.width, picture.height];
    gpu.show(texture, view.context, view.format);
    gpu.recycle(texture);
    this.output = null;
    gpu.dropFrame(OUTPUT);
  },

  clear() {
    [view.canvas.width, view.canvas.height] = [2, 2];
    const texture = gpu.make(2, 2, 'rgba8unorm', 4 | 2 | 16);
    gpu.device.queue.writeTexture({ texture }, new Uint8Array(16).fill(20), { bytesPerRow: 8 }, [2, 2]);
    gpu.show(texture, view.context, view.format);
    gpu.recycle(texture);
    gpu.dropFrame(OUTPUT);
    this.output = null;
  },

  // Playing: the page plays the sound and tells at which moment of the day it has begun; the picture follows that clock.
  async play() {
    const turn = ++this.turn, start = state.player.time, { rate, duration } = state.player;
    this.anchor = null;
    if (this.pictures) this.pictures.isHasty = true;
    send({ event: 'play', turn, rate, isRecording: state.player.isRecording });
    this.feed(turn, start, rate, duration).catch(report);
    try {
      while (turn === this.turn && state.player.isPlaying) {
        const time = this.anchor === null ? start : Math.max(start, start + (epoch() - this.anchor) / 1000 * rate);
        await this.pictures.load(Math.min(time, duration - 1e-3), true);
        if (turn !== this.turn || !state.player.isPlaying) break;
        await this.show(Math.min(time, duration - 1e-3));
        if (this.anchor !== null) { core.exports.kadr_tick(time); changed(); }
        await nextPicture();
      }
    } catch (error) { report(error); }
  },

  async feed(turn, start, rate, duration) {
    const { mixer } = this, STEP = 12;
    const reader = Math.abs(rate - 1) > 0.01 ? new Stretcher(mixer, start * RATE, rate) : null;
    let place = Math.round(start * RATE), sent = 0;
    while (turn === this.turn && place < duration * RATE) {
      const count = STEP * Stretcher.HOP, data = reader ? await reader.read(STEP) : await mixer.mix(place, count);
      if (turn !== this.turn) return;
      send({ event: 'sound', turn, at: sent / RATE, data }, data.map((samples) => samples.buffer));
      sent += count;
      place += reader ? count * rate : count;
      // Never more than a second ahead: a cut in the meantime is heard at once.
      while (turn === this.turn && sent / RATE > (this.anchor === null ? 0 : (epoch() - this.anchor) / 1000) + 1) await new Promise((done) => setTimeout(done, 60));
    }
  },

  stop() { this.turn++; send({ event: 'stop' }); },
};

function report(error) { console.error(error?.stack ?? error); send({ event: 'error', text: String(error?.message ?? error) }); }

// MARK: Answers for the shared code

let nextOutput = -2;
let isCancelled = false;
let soundWork = Promise.resolve();
/** The limiter remembers what it has heard, so only one film uses it at a time. */
const alone = (work) => { const result = soundWork.then(work); soundWork = result.catch(() => {}); return result; };
const EMPTY = -999;

async function measure(plan, duration, progress = () => {}) {
  const mixer = new Mixer(plan), all = Math.round(duration * RATE), piece = RATE;
  core.exports.kadr_limiter_start(1);
  for (let at = 0; at < all; at += piece) {
    if (isCancelled) throw new Error('Przerwano.');
    core.limit(interleave(await mixer.mix(at, Math.min(piece, all - at))));
    progress(at / all);
  }
  const loudness = core.exports.kadr_limiter_loudness();
  return { loudness: loudness < EMPTY ? null : loudness, peak: core.exports.kadr_limiter_peak() };
}

function interleave([left, right]) {
  const result = new Float32Array(left.length * 2);
  for (let index = 0; index < left.length; index++) { result[index * 2] = left[index]; result[index * 2 + 1] = right[index]; }
  return result;
}

async function speech(order, options) {
  const answer = await fetch('/speech/' + order, options);
  if (!answer.ok) throw new Error(await answer.text());
  return answer.json();
}

const heard = { count: 0, waiting: new Map() };
const trails = new Map(), grays = new Grays(), glances = new Glances();
let trailCount = 0, followTimes = [], conversion = null;
const isolations = new Map();
/** A commentary is written down while it is spoken: if Kadr is ended in the middle, everything said so far is still there. */
const voice = {
  place: '/data/Support/lektor.pcm', parts: [], length: 0, at: 0, work: Promise.resolve(),
  send(address, body = null) { this.work = this.work.then(() => fetch(`/files?path=${encodeURIComponent(this.place)}&${address}`, { method: 'POST', body })).catch(() => {}); return this.work; },
  begin() { clearTimeout(this.clock); Object.assign(this, { parts: [], length: 0, at: 0 }); },
  add(samples) {
    this.parts.push(samples);
    this.length += samples.byteLength;
    if (this.length < RATE) return;
    this.send(`kind=write&at=${this.at}${this.at ? '' : '&isNew=1'}`, new Blob(this.parts));
    this.at += this.length;
    [this.parts, this.length] = [[], 0];
  },
  /** By then the finished recording lies in the film, and the film on the disk. */
  end() { clearTimeout(this.clock); this.clock = setTimeout(() => this.send('kind=remove'), 15_000); },

  async rescue() {
    const size = files.find(this.place)?.size ?? 0;
    if (size > 2 * RATE) {
      const head = new DataView(new ArrayBuffer(44)), text = (at, word) => [...word].forEach((letter, index) => head.setUint8(at + index, letter.charCodeAt(0)));
      text(0, 'RIFF'); head.setUint32(4, 36 + size, true); text(8, 'WAVEfmt '); head.setUint32(16, 16, true);
      [1, 1].forEach((value, index) => head.setUint16(20 + index * 2, value, true)); head.setUint32(24, RATE, true); head.setUint32(28, RATE * 2, true); head.setUint16(32, 2, true); head.setUint16(34, 16, true); text(36, 'data'); head.setUint32(40, size, true);
      const sound = await (await fetch(DiskStore.url(this.place))).blob(), file = `/tmp/Lektor/${crypto.randomUUID()}/Lektor odzyskany.wav`;
      const answer = await fetch(`/files?path=${encodeURIComponent(file)}&kind=put`, { method: 'POST', body: new Blob([head.buffer, sound]) });
      if (!answer.ok) throw new Error(await answer.text());
      const kept = await fetch('/keep', { method: 'POST', body: JSON.stringify({ file, isPicture: false }) });
      if (!kept.ok) throw new Error(await kept.text());
      send({ event: 'error', text: `Kadr został zamknięty w czasie nagrywania lektora. To, co było już nagrane, czeka w pliku ${(await kept.json()).place}` });
    }
    if (files.find(this.place)) await this.send('kind=remove');
  },
};

const answers = {
  /** Work that will keep this thread busy lets the window show first that it has begun. */
  pause: () => new Promise((done) => setTimeout(() => done({}), 30)),
  probe: ({ file }) => probe(file),
  async splice(order) { await files.splice(order); return {}; },
  /** A recording this computer cannot read becomes one it can. */
  async convert({ file, kind, isLarge, number }) {
    await files.written(file);
    conversion = new Conversion();
    try { files.note(file, await conversion.run({ file, kind, isLarge }, (part) => { core.exports.kadr_progress(number, part); changed(); })); } finally { conversion = null; }
    forget(file);
    return {};
  },
  isolate: ({ file, to, amount }) => { const turn = ++trailCount; isolations.set(turn, new Isolation({ file, to, amount })); return { turn }; },
  async isolated({ turn, isOver }) {
    const work = isolations.get(turn);
    if (!work) return { isDone: true };
    if (isOver) { isolations.delete(turn); await work.end(); return { isDone: true }; }
    const { isDone, size } = await work.next((from, to) => sound(work.file, from, to, RATE, 1));
    if (isDone) { isolations.delete(turn); files.note(work.to, size); }
    return { isDone };
  },
  translate: async ({ texts, to }) => (await ask('/languages/translate', { texts, to })).json(),
  tell: ({ text }) => { send({ event: 'error', text }); return {}; },
  /** Photos of an iPhone (HEIC) and TIFF become JPEG when they come in; the file keeps its name. */
  async pictureSize({ file }) {
    const read = () => createImageBitmap(new Blob([files.bytes(file, files.find(file), 0, Infinity)]));
    let bitmap;
    try { bitmap = await read(); } catch {
      const isPhoto = /\.hei[cf]$/i.test(file);
      try {
        await files.written(file);
        if (isPhoto) {
          const picture = await decodeHEIC(files.bytes(file, files.find(file), 0, Infinity));
          await ask(`${DiskStore.url(file)}&kind=put`, new Uint8Array(await picture.arrayBuffer()));
          files.note(file, picture.size);
        } else if (/\.tiff?$/i.test(file)) files.note(file, await new Conversion().run({ file, kind: 'picture' }, () => {}));
        bitmap = await read();
      } catch (error) {
        console.warn(`${file}: ${error.message}`);
        throw new Error(isPhoto ? 'Tego zdjęcia HEIC nie udało się odczytać. Zapisz je jako JPG i dodaj ponownie.' : 'Tego obrazu nie da się otworzyć. Zapisz go jako JPG albo PNG i dodaj ponownie.');
      }
    }
    const { width, height } = bitmap;
    bitmap.close();
    return { width, height };
  },
  async sound({ file, from, to, rate, channels }) { return new Uint8Array((await sound(file, from, to, rate, channels)).buffer); },

  /** Only the page can hear; it says when the microphone is open or closed. */
  microphone: ({ order }) => new Promise((resolve, reject) => { const number = ++heard.count; heard.waiting.set(number, { resolve, reject }); if (order === 'open') voice.begin(); else voice.end(); send({ event: 'microphone', number, order }); }),

  /** Speech is recognised in a process of its own, see main/speech.js. */
  speech: ({ order }) => speech(order, order === 'state' ? {} : { method: 'POST' }),
  async hear({ file, from, to, turn }) {
    const samples = await sound(file, from, to, 16_000, 1), isLast = samples.length < (to - from) * 16_000 - 1600;
    return { words: await speech(`hear?turn=${turn}${isLast ? '&last=1' : ''}`, { method: 'POST', body: samples }), isLast };
  },

  // Analyses of a recording: where the person is, where a thing goes, how the camera moves
  async subject({ file, time }) { const picture = await glances.at(file, time); return { subject: picture ? await eyes.subject(picture) : null }; },
  async follow(order) { const turn = ++trailCount; trails.set(turn, new Trail(order)); return { turn }; },
  async followed({ turn, isOver }) {
    const trail = trails.get(turn);
    if (!trail) return { part: 1, isDone: true, steps: [] };
    if (isOver) { trails.delete(turn); trail.close(); return { part: 1, isDone: true, steps: [] }; }
    const found = await trail.next();
    if (found.isDone) { trails.delete(turn); followTimes = trail.times; }
    return found;
  },
  grays: (order) => grays.read(order),

  async grab({ file, isImage, time, side }) {
    let canvas;
    if (isImage) {
      const bitmap = await createImageBitmap(new Blob([files.bytes(file, files.find(file), 0, Infinity)])), scale = Math.min(1, side / Math.max(bitmap.width, bitmap.height));
      canvas = new OffscreenCanvas(Math.max(1, Math.round(bitmap.width * scale)), Math.max(1, Math.round(bitmap.height * scale)));
      canvas.getContext('2d', { willReadFrequently: true }).drawImage(bitmap, 0, 0, canvas.width, canvas.height);
      bitmap.close();
    } else canvas = await still(file, time, side);
    const { width, height } = canvas, result = new Uint8Array(8 + width * height * 4);
    new Uint32Array(result.buffer, 0, 2).set([width, height]);
    result.set(Easel.premultiplied(canvas.getContext('2d').getImageData(0, 0, width, height).data), 8);
    return result;
  },

  async sample({ film, time, width, height }) {
    const pictures = new Pictures(film, core.call('filmPlan', { film })), output = nextOutput--;
    try {
      const texture = gpu.addOutput(output, width, height);
      await pictures.load(time);
      await pictures.drawWhole(time, output, width, height);
      const pixels = await gpu.read(texture);
      for (let at = 0; at < pixels.length; at += 4) [pixels[at], pixels[at + 2]] = [pixels[at + 2], pixels[at]];
      return pixels;
    } finally { pictures.close(); core.call('forgetFilm', { film }); gpu.dropFrame(output); }
  },

  loudness: ({ duration, plan }) => alone(() => measure(plan, duration)),

  realPlaces: async ({ text }) => { const answer = await fetch('/places', { method: 'POST', body: text }); if (!answer.ok) throw new Error(await answer.text()); return new Uint8Array(await answer.arrayBuffer()); },

  /** Another sound for a recording; its picture is copied, not made again. */
  remux: ({ from, file, duration, plan }) => alone(async () => {
    isCancelled = false;
    const { video } = await open(from), mixer = new Mixer(plan), all = Math.round(duration * RATE), size = Number((await fetch(DiskStore.url(from), { method: 'HEAD' })).headers.get('content-length')) || 0;
    if (!video) throw new Error('W tym pliku nie ma obrazu.');
    let writer, at = 0;
    try {
      const { free } = await (await fetch('/room')).json();
      if (free < size + 2e7) throw new Error(`Na dysku nie ma już miejsca: potrzeba ${Math.ceil(size / 1e6)} MB.`);
      core.exports.kadr_limiter_start(1);
      writer = await FilmWriter.open(file, { hasSound: true, copied: video });
      const until = async (time, late) => {
        if (isCancelled) throw new Error('Przerwano.');
        while (at < all && at / RATE + late <= time + 0.5) {
          const samples = interleave(await mixer.mix(at, Math.min(RATE / 2, all - at)));
          core.limit(samples);
          await writer.addSound(samples, at + Math.round(late * RATE));
          at += samples.length / 2;
        }
      };
      await until(Infinity, await writer.copyPicture(video, until));
      files.note(file, await writer.finish());
      return {};
    } catch (error) {
      if (gpu.isLost) await new Promise(() => {});
      await writer?.cancel();
      files.note(file, writer?.size ?? 0);
      throw /nie ma już miejsca/.test(error.message) ? new Error('Na dysku nie ma już miejsca, więc plik nie powstał. Zwolnij miejsce i spróbuj jeszcze raz.') : error;
    }
  }),

  // The check of this computer, see core/Check.swift
  notes: async () => new Uint8Array(await (await fetch('/notes')).arrayBuffer()),
  async machine() {
    const { free, system, memory } = await (await fetch('/room')).json();
    const [hevc, hevc10] = await Promise.all(['hvc1.1.6.L153.B0', 'hvc1.2.4.L153.B0'].map((codec) => VideoDecoder.isConfigSupported({ codec, codedWidth: 3840, codedHeight: 2160 }).then(({ supported }) => !!supported, () => false)));
    const [writesHEVC, tool] = await Promise.all([canEncodeVideo('hevc', { width: 1920, height: 1080, bitrate: 1.2e7 }).catch(() => false), fetch('/tool/check').then((answer) => answer.ok && answer.json(), () => null)]);
    return { free, system, memory, graphics: gpu.name, hevc, hevc10, writesHEVC, hasTool: !!tool?.isReady };
  },
  async personShare({ file, time }) {
    const picture = await glances.at(file, time), mask = picture && await eyes.person(picture, picture.width, picture.height);
    if (!mask) return { share: null };
    const { data } = mask.getContext('2d').getImageData(0, 0, mask.width, mask.height);
    let count = 0;
    for (let index = 0; index < data.length; index += 4) if (data[index] > 127) count++;
    return { share: count * 4 / data.length };
  },
  /** A moving disc and a quiet tone */
  async sampleFilm({ file, seconds }) {
    const canvas = new OffscreenCanvas(1280, 720), context = canvas.getContext('2d'), rate = 30, writer = await FilmWriter.open(file, { frameRate: rate, bitrate: 4e6, hasSound: true });
    for (let index = 0; index < seconds * rate; index++) {
      if (index % rate === 0) await writer.addSound(Float32Array.from({ length: RATE * 2 }, (_, at) => Math.sin((at >> 1) / RATE * 440 * 2 * Math.PI) * 0.1), index / rate * RATE);
      context.fillStyle = '#2b3a4a'; context.fillRect(0, 0, 1280, 720);
      context.fillStyle = '#d9a066'; context.beginPath(); context.arc(200 + index * 8, 360 + Math.sin(index / 9) * 120, 90, 0, 7); context.fill();
      await writer.addFrame(canvas, index / rate, 1 / rate);
    }
    files.note(file, await writer.finish());
    return {};
  },

  export: (order) => alone(async () => {
    const { film, file, width, height, frameRate, duration, bitrate, target, plan, codec } = order, isMaster = codec === 'master';
    isCancelled = false;
    const canvas = new OffscreenCanvas(width, height), context = canvas.getContext('webgpu'), format = 'rgba8unorm', output = nextOutput--;
    context.configure({ device: gpu.device, format, alphaMode: 'opaque' });
    const texture = gpu.addOutput(output, width, height), pictures = new Pictures(film, plan), mixer = new Mixer(plan), count = Math.max(1, Math.round(duration * frameRate));
    const progress = (part) => { core.exports.kadr_progress(film, part); changed(); };
    let writer, shownAt = 0;
    const stepBack = (isExporting) => send({ event: 'exporting', isExporting, hasCard: !SLOW.test(gpu.name) });
    stepBack(true);
    try {
      // Better now than after an hour of work
      const { free } = await (await fetch('/room')).json(), wanted = duration * (bitrate + (isMaster ? 2_304_000 : 256_000)) / 8, size = (bytes) => bytes < 95e7 ? `${Math.max(1, Math.round(bytes / 1e6))} MB` : `${(bytes / 1e9).toFixed(1).replace('.', ',')} GB`;
      if (free < wanted * 0.5 + 2e6) throw new Error(`Na dysku nie ma miejsca na ten film. Zajmie do ${size(wanted)}, a wolne jest ${size(free)}. Zwolnij miejsce i eksportuj jeszcze raz.`);
      // The loudness first, because one volume belongs to the whole film
      let gain = 1, loudness = null;
      const hasSound = mixer.tracks.some((track) => track.segments.some((segment) => segment.file));
      if (hasSound && typeof target === 'number') {
        loudness = (await measure(plan, duration, (part) => progress(part * 0.08))).loudness;
        if (loudness !== null) gain = 10 ** (Math.min(15, Math.max(-15, target - loudness)) / 20);
      }
      // Graphics cards write HEVC quickly. Without such a card, or when its driver gives up, a program beside the window does it.
      let hasCard = codec === 'hevc' && await canEncodeVideo('hevc', { width, height, bitrate: Math.round(bitrate) }).catch(() => false);
      const begin = async () => {
        core.exports.kadr_limiter_start(gain);
        writer = codec === 'h264' || hasCard ? await FilmWriter.open(file, { frameRate, bitrate, hasSound, codec: hasCard ? 'hevc' : 'avc' }) : await ToolWriter.open(file, { width, height, frameRate, bitrate, hasSound, codec: isMaster ? 'prores' : 'hevc' });
      };
      await begin();
      let soundAt = 0;
      const all = Math.round(duration * RATE), piece = RATE / 2;
      for (let index = 0; index < count; index++) {
        if (isCancelled) throw new Error('Przerwano.');
        const time = index / frameRate;
        while (hasSound && soundAt < all && soundAt / RATE <= time + 0.5) {
          const samples = interleave(await mixer.mix(soundAt, Math.min(piece, all - soundAt)));
          core.limit(samples);
          await writer.addSound(samples, soundAt);
          soundAt += samples.length / 2;
        }
        await pictures.load(time, true);
        await pictures.drawWhole(time, output, width, height);
        if (writer.takesPixels) await writer.addPixels(await gpu.read(texture)); else {
          gpu.show(texture, context, format);
          try { await writer.addFrame(canvas, time, 1 / frameRate); } catch (error) {
            if (!hasCard || gpu.isLost || isCancelled) throw error;
            console.warn(`HEVC of the graphics card: ${error.message}`);
            await writer.cancel();
            [hasCard, soundAt, index] = [false, 0, -1];
            await begin();
            continue;
          }
        }
        if (performance.now() - shownAt > 120) { shownAt = performance.now(); progress(0.08 + 0.92 * index / count); }
      }
      while (hasSound && soundAt < all) {
        const samples = interleave(await mixer.mix(soundAt, Math.min(piece, all - soundAt)));
        core.limit(samples);
        await writer.addSound(samples, soundAt);
        soundAt += samples.length / 2;
      }
      files.note(file, await writer.finish());
      const result = hasSound ? core.exports.kadr_limiter_loudness() : EMPTY;
      return { loudness: result <= EMPTY ? null : result };
    } catch (error) {
      // The window begins anew in a moment, and the export with it. An answer would tell the shared code that it has failed.
      if (gpu.isLost) await new Promise(() => {});
      await writer?.cancel();
      // The shared code takes away what it finds, so it has to know that there is something.
      files.note(file, writer?.size ?? 0);
      throw /nie ma już miejsca/.test(error.message) ? new Error('Na dysku nie ma już miejsca, więc film nie powstał. Zwolnij miejsce i eksportuj jeszcze raz.') : error;
    } finally {
      stepBack(false);
      pictures.close();
      core.call('forgetFilm', { film });
      gpu.dropFrame(output);
    }
  }),

  async keepFile({ file, isPicture }) {
    const known = file;
    // The shared code writes pictures as they are; packed they are small enough to send.
    if (isPicture) {
      const bitmap = await createImageBitmap(new Blob([files.bytes(file, files.find(file), 0, Infinity)])), canvas = new OffscreenCanvas(bitmap.width, bitmap.height);
      canvas.getContext('2d').drawImage(bitmap, 0, 0);
      file = `/tmp/Klatka/${crypto.randomUUID()}/${file.split('/').pop()}`;
      const answer = await fetch(`/files?path=${encodeURIComponent(file)}&kind=put`, { method: 'POST', body: await canvas.convertToBlob({ type: 'image/png' }) });
      if (!answer.ok) throw new Error(await answer.text());
    }
    await files.idle();
    const answer = await fetch('/keep', { method: 'POST', body: JSON.stringify({ file, isPicture }) });
    if (!answer.ok) throw new Error(await answer.text());
    const { place } = await answer.json();
    send({ event: 'kept', file: known, place });
    return {};
  },
};

// MARK: Wishes of the page

const waves = new Map();
const wishes = {
  call: ({ name, values }) => core.call(name, values),
  view: ({ width, height }) => preview.resize(width, height),
  anchor: ({ turn, time }) => { if (turn === preview.turn) preview.anchor = time; },
  heard: ({ number, problem }) => { const { resolve, reject } = heard.waiting.get(number); heard.waiting.delete(number); if (problem) reject(new Error(problem)); else resolve({}); },
  voice: ({ samples }) => { voice.add(samples); core.lend(new Uint8Array(samples), (at, size) => core.exports.kadr_voice(at, size)); },
  files: ({ list }) => { for (const { path, size } of list) files.note(path, size); },

  /** A small picture for the timeline or a list */
  async thumbnail({ file, isImage, time, side, isHeight }) {
    let canvas;
    if (isImage) {
      const bitmap = await createImageBitmap(new Blob([files.bytes(file, files.find(file), 0, Infinity)])), scale = Math.min(1, side / (isHeight ? bitmap.height : Math.max(bitmap.width, bitmap.height)));
      const picture = await createImageBitmap(bitmap, { resizeWidth: Math.max(1, Math.round(bitmap.width * scale)), resizeHeight: Math.max(1, Math.round(bitmap.height * scale)), resizeQuality: 'high' });
      bitmap.close();
      return picture;
    }
    canvas = await still(file, time, side, isHeight);
    return canvas.transferToImageBitmap();
  },

  /** Loudest values of a sound, fifty a second */
  async wave({ file }) {
    if (!waves.has(file)) {
      waves.set(file, (async () => {
        const { audio } = await open(file);
        if (!audio) return new Float32Array();
        const length = await audio.computeDuration(), rate = 8000, step = rate / 50, result = new Float32Array(Math.ceil(length * 50));
        for (let from = 0; from < length; from += 20) {
          const samples = await sound(file, from, Math.min(length, from + 20), rate, 1);
          for (let index = 0; index < samples.length; index++) { const place = Math.floor(from * 50 + index / step), value = Math.abs(samples[index]); if (value > result[place]) result[place] = value; }
        }
        return result;
      })());
      waves.get(file).catch(() => waves.delete(file));
    }
    return waves.get(file);
  },

  /** A card for the list of looks: one frame of the film with that look */
  look: (order) => (cards = cards.then(() => lookCard(order), () => lookCard(order))),
  title: (order) => (cards = cards.then(() => titleTile(order), () => titleTile(order))),

  /** Picture and state for the tests and for the check in the packaged app */
  async pixels({ width, height }) {
    const time = state.player.time, output = nextOutput--, texture = gpu.addOutput(output, width, height);
    try {
      await preview.pictures.load(time);
      await preview.pictures.drawWhole(time, output, width, height);
      return { width, height, data: await gpu.read(texture) };
    } finally { gpu.dropFrame(output); }
  },
  facts: () => ({ gpu: gpu.name, wasm: core.exports.memory.buffer.byteLength, textures: gpu.textures.size, errors: gpu.errors, shown: preview.shown, count: preview.count, lines, eyes: { provider: eyes.provider, times: eyes.times, count: eyes.count }, follow: followTimes }),

  /** -> whether everything lies on the disk */
  async leave() { core.call('leave'); return files.leave(); },
};

let cards = Promise.resolve();
let base = null;
async function lookCard({ look, file, isImage, time, width, height }) {
  const key = `${file}|${time}`, film = -1;
  if (base?.key !== key) {
    const picture = file ? isImage ? await wishes.thumbnail({ file, isImage, time, side: 480 }) : await still(file, time, 480) : exampleFrame();
    base = { key, picture, width: picture.width, height: picture.height };
    const id = ++frameCount;
    gpu.addFrame(id, picture, picture.width, picture.height);
    core.frame(film, 1, { id, width: picture.width, height: picture.height });
  }
  core.call('lookCard', { look, width: base.width, height: base.height });
  const output = nextOutput--, texture = gpu.addOutput(output, width, height);
  try { return await picture(film, 0.5, output, texture); } finally { gpu.dropFrame(output); }
}

async function picture(film, time, output, texture) {
  const { width, height } = texture;
  for (let turn = 0; turn < 12; turn++) {
    const tape = core.render(film, time, output, width, height);
    if (tape) gpu.play(tape);
    core.clearTape();
    if (!tape) break;
    let isNew = false;
    if (core.exports.kadr_missing()) for (const path of core.call('missingMasks').pictures) { await findObject(path); isNew = true; }
    if (!await easel.settled() && !isNew) break;
  }
  const pixels = await gpu.read(texture);
  return createImageBitmap(new ImageData(new Uint8ClampedArray(pixels.buffer), width, height));
}

async function titleTile({ pack, title, width }) {
  const made = core.call('measureTitle', { pack, title });
  if (!made) return null;
  const height = Math.round(width / made.ratio), output = nextOutput--, texture = gpu.addOutput(output, width, height);
  try { return { bitmap: await picture(made.film, made.time, output, texture), box: made.box }; } finally { core.call('forgetFilm', { film: made.film }); gpu.dropFrame(output); }
}

/** Without a film the looks are shown on a quiet picture of our own: a sky, skin, leaves and grey steps. */
function exampleFrame() {
  const canvas = new OffscreenCanvas(480, 320), context = canvas.getContext('2d'), sky = context.createLinearGradient(0, 0, 0, 200);
  sky.addColorStop(0, '#5b83ad'); sky.addColorStop(1, '#e9cda7');
  context.fillStyle = sky; context.fillRect(0, 0, 480, 200);
  context.fillStyle = '#55703f'; context.beginPath(); context.moveTo(0, 190); context.quadraticCurveTo(120, 130, 260, 200); context.quadraticCurveTo(380, 150, 480, 190); context.lineTo(480, 320); context.lineTo(0, 320); context.fill();
  context.fillStyle = '#c98f6b'; context.beginPath(); context.arc(240, 190, 62, 0, 7); context.fill();
  for (let step = 0; step < 8; step++) { context.fillStyle = `rgb(${step * 36},${step * 36},${step * 36})`; context.fillRect(step * 60, 290, 60, 30); }
  return canvas;
}

// MARK: Start

const lines = [];
async function start({ canvas, zone }) {
  const [store, code, shaders] = await Promise.all([DiskStore.open(), WebAssembly.compileStreaming(fetch('/kadr.wasm')), fetch('/shaders.wgsl').then((answer) => answer.text())]);
  files = new Files(store);
  files.onError = (error, step) => { console.error(`${step?.kind ?? ''} ${step?.path ?? ''}: ${error.message}`); send({ event: 'error', isUnsaved: step?.kind === 'put', text: error.message + (step?.kind === 'put' ? ' Kadr trzyma zmiany w pamięci i zapisze je, gdy tylko będzie można. Do tego czasu nie zamykaj go.' : '') }); };
  files.onSaved = () => send({ event: 'saved' });
  gpu = await GPU.open(shaders, (text) => { gpu.isLost = true; send({ event: 'lost', text }); });
  view = { canvas, context: canvas.getContext('webgpu'), format: navigator.gpu.getPreferredCanvasFormat() };
  view.context.configure({ device: gpu.device, format: view.format, alphaMode: 'opaque' });
  disk.written = (file) => files.written(file);
  easel = new Easel((path) => files.bytes(path, files.find(path), 0, Infinity), () => preview.redraw());
  eyes = new Eyes(gpu);
  await loadFonts();
  core = await Core.start(code, files, {
    zone, soon, changed,
    log: (line) => { if (line === 'cancel-export') { isCancelled = true; return; } if (line === 'cancel-convert') { conversion?.stop(); return; } lines.push(line); if (lines.length > 200) lines.shift(); console.log(line); },
    draw: (...values) => easel.draw(...values),
    measure: (font, text) => easel.measure(font, text),
    picture: (...values) => easel.picture(...values),
    pixels: (key) => easel.pixels(key),
    keep: (...values) => easel.keep(...values),
    ask: async (question) => { const work = answers[question.ask]; if (!work) throw new Error(`Unknown question ${question.ask}`); return work(question); },
  });
  changed();
  voice.rescue().catch(report);
  return { gpu: gpu.name };
}

self.onmessage = async ({ data: { id, wish, values = {} } }) => {
  try {
    const result = await (wish === 'start' ? start(values) : wishes[wish](values));
    if (id) send({ id, result }, result instanceof ImageBitmap ? [result] : result?.bitmap instanceof ImageBitmap ? [result.bitmap] : []);
  } catch (error) {
    if (id) send({ id, error: String(error?.message ?? error) }); else report(error);
  }
};
